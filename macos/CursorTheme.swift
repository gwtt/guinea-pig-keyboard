import AppKit
import CoreGraphics
import Darwin

struct CursorTheme {
    struct RoleSpec {
        let role: String
        let systemCursorName: String
        let hotspotX64: CGFloat
        let hotspotY64: CGFloat
    }

    let id: String
    let name: String
    let summary: String
    let roles: [RoleSpec]

    var isSystem: Bool { id == "system" }

    static let systemDefault = CursorTheme(id: "system", name: "系统默认", summary: "恢复系统原生指针", roles: [])

    private static let pixelRoles: [RoleSpec] = {
        guard let url = Bundle.main.url(forResource: "cursor-roles", withExtension: "txt"),
              let table = try? String(contentsOf: url, encoding: .utf8) else { fatalError("缺少指针角色表") }
        var roles: [RoleSpec] = []
        for line in table.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard fields.count == 5, let x = Int(fields[1]), let y = Int(fields[2]),
                  (0..<64).contains(x), (0..<64).contains(y) else { fatalError("无效的指针角色：\(line)") }
            if fields[4] == "-" { continue }
            for entry in fields[4].split(separator: ",") {
                let parts = entry.split(separator: "@")
                if parts.count == 2 {
                    guard let firstVersion = Int(parts[1]) else { fatalError("无效的指针系统版本：\(entry)") }
                    if ProcessInfo.processInfo.operatingSystemVersion.majorVersion < firstVersion { continue }
                }
                roles.append(RoleSpec(role: String(fields[0]), systemCursorName: String(parts[0]),
                                      hotspotX64: CGFloat(x), hotspotY64: CGFloat(y)))
            }
        }
        return roles
    }()

    static let all: [CursorTheme] = [
        systemDefault,
        CursorTheme(
            id: "piggy-pixel",
            name: "三花猪猪",
            summary: "像素三花 · 手绘指针",
            roles: pixelRoles
        ),
        CursorTheme(
            id: "californian",
            name: "白加州",
            summary: "奶白毛色 · 深棕耳鼻",
            roles: pixelRoles
        ),
    ]

    static func named(_ id: String?) -> CursorTheme {
        guard let id else { return systemDefault }
        return all.first { $0.id == id } ?? systemDefault
    }

    static func previewImage(for themeID: String) -> NSImage? {
        guard themeID != "system",
              let url = Bundle.main.url(forResource: "cursor-\(themeID)-arrow", withExtension: "png") else {
            return nil
        }
        let image = NSImage(contentsOf: url)
        image?.size = NSSize(width: 16, height: 16)
        return image
    }
}

enum CursorThemeApplier {
    private typealias CGSMainConnectionIDFn = @convention(c) () -> Int32
    private typealias CGSRegisterCursorWithImagesFn = @convention(c) (
        Int32,
        UnsafePointer<CChar>,
        Bool,
        Bool,
        CGSize,
        CGPoint,
        UInt,
        Double,
        CFArray,
        UnsafeMutablePointer<UInt32>?
    ) -> CGError
    private typealias CGSRemoveRegisteredCursorFn = @convention(c) (
        Int32,
        UnsafePointer<CChar>,
        Bool
    ) -> CGError

    private static let managedCursorNames = Set(CursorTheme.all.flatMap { $0.roles.map { $0.systemCursorName } })

    private static let cgHandle: UnsafeMutableRawPointer? = {
        dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY)
    }()

    private static func loadSymbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let handle = cgHandle, let sym = dlsym(handle, name) else { return nil }
        return unsafeBitCast(sym, to: type)
    }

    static func animationStrip(_ animation: CursorAnimation) -> CGImage? {
        let frames = animation.images.compactMap { NSBitmapImageRep(data: $0)?.cgImage }
        guard frames.count == animation.images.count, frames.allSatisfy({ $0.width == 64 && $0.height == 64 }),
              let ctx = CGContext(data: nil, width: 64, height: 64 * animation.sequence.count,
                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        for (index, frame) in animation.sequence.enumerated() {
            ctx.draw(frames[frame], in: CGRect(x: 0, y: 64 * (animation.sequence.count - 1 - index), width: 64, height: 64))
        }
        return ctx.makeImage()
    }

    @discardableResult
    static func apply(_ theme: CursorTheme) -> (ok: Bool, message: String) {
        guard let mainConnFn = loadSymbol("CGSMainConnectionID", as: CGSMainConnectionIDFn.self) else {
            return (false, "当前 macOS 版本暂不支持直接替换系统指针")
        }
        let cid = mainConnFn()

        if theme.isSystem {
            guard let removeFn = loadSymbol("CGSRemoveRegisteredCursor", as: CGSRemoveRegisteredCursorFn.self) else {
                return (false, "无法调用系统指针恢复接口，注销或重启后将自动还原")
            }
            for name in managedCursorNames {
                name.withCString { _ = removeFn(cid, $0, true) }
            }
            return (true, "已恢复系统默认指针")
        }

        guard let registerFn = loadSymbol("CGSRegisterCursorWithImages", as: CGSRegisterCursorWithImagesFn.self) else {
            return (false, "当前 macOS 版本暂不支持直接替换系统指针")
        }

        var appliedCount = 0
        var artwork: [String: (CGImage, CGImage?, Int, Double)] = [:]
        let remove = loadSymbol("CGSRemoveRegisteredCursor", as: CGSRemoveRegisteredCursorFn.self)
        for spec in theme.roles {
            if artwork[spec.role] == nil {
                let name = "cursor-\(theme.id)-\(spec.role)"
                guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
                      let bitmap = NSBitmapImageRep(contentsOf: url)?.cgImage else { continue }
                let animation = Bundle.main.url(forResource: name, withExtension: "ani")
                    .flatMap { try? Data(contentsOf: $0) }.flatMap { CursorAnimation(data: $0) }
                artwork[spec.role] = (bitmap, animation.flatMap(animationStrip), animation?.sequence.count ?? 1, animation?.frameDuration ?? 0)
            }
            guard let (bitmap, strip, count, duration) = artwork[spec.role] else { continue }
            let hotspot = CGPoint(x: spec.hotspotX64 / 2, y: spec.hotspotY64 / 2)
            let ok = spec.systemCursorName.withCString { name -> Bool in
                func register(_ image: CGImage, frames: UInt, duration: Double) -> Bool {
                    var seed: UInt32 = 0
                    return registerFn(cid, name, true, true, CGSize(width: 32, height: 32),
                                      hotspot, frames, duration, [image] as CFArray, &seed) == .success
                }
                if let strip, register(strip, frames: UInt(count), duration: duration) { return true }
                if register(bitmap, frames: 1, duration: 0) { return true }
                _ = remove?(cid, name, true)
                return false
            }
            if ok { appliedCount += 1 }
        }

        if appliedCount == 0 {
            return (false, "应用「\(theme.name)」失败，当前系统限制了指针替换")
        }
        if appliedCount < theme.roles.count {
            return (true, "已应用「\(theme.name)」· 系统接受了 \(appliedCount)/\(theme.roles.count) 项指针映射")
        }
        return (true, "已应用「\(theme.name)」· 可随时切回系统默认")
    }
}
