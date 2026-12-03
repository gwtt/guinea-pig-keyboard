import AppKit
import CoreServices
import CryptoKit
import Darwin

enum MacUpdateInstaller {
    private static let maxBytes = PetUpdateChecker.maxDownloadSize
    private static let bundleID = "io.github.gwtt.WheekKeys"
    struct Failure: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }

    static func install(_ release: PetUpdateChecker.Update, beforeRelaunch: @escaping () -> Void, completion: @escaping (Error?) -> Void) {
        let target = Bundle.main.bundleURL
        let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        let download = Download(release: release, target: target, current: current) { result in
            DispatchQueue.main.async {
                switch result {
                case .failure(let error): completion(error)
                case .success(let replacement):
                    beforeRelaunch()
                    let config = NSWorkspace.OpenConfiguration()
                    config.createsNewApplicationInstance = true
                    config.promptsUserIfNeeded = true
                    config.allowsRunningApplicationSubstitution = false
                    NSWorkspace.shared.openApplication(at: target, configuration: config) { app, error in
                        DispatchQueue.main.async {
                            do {
                                let launched = app != nil && error == nil
                                try replacement.finish(launched: launched)
                                completion(launched ? nil : Failure("新版未能启动，已恢复原版。"))
                            } catch { completion(error) }
                        }
                    }
                }
            }
        }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForResource = 600
        let session = URLSession(configuration: config, delegate: download, delegateQueue: nil)
        session.downloadTask(with: release.url).resume()
        session.finishTasksAndInvalidate()
    }

    private final class Download: NSObject, URLSessionDownloadDelegate {
        let release: PetUpdateChecker.Update
        let target: URL
        let current: String
        let completion: (Result<Replacement, Error>) -> Void
        var result: Result<Replacement, Error>?
        init(release: PetUpdateChecker.Update, target: URL, current: String, completion: @escaping (Result<Replacement, Error>) -> Void) {
            self.release = release; self.target = target; self.current = current; self.completion = completion
        }
        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                        totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
            if max(totalBytesWritten, totalBytesExpectedToWrite) > Int64(release.size ?? maxBytes) {
                result = .failure(Failure("安装包大小异常。"))
                downloadTask.cancel()
            }
        }
        func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
            guard let http = downloadTask.response as? HTTPURLResponse, http.statusCode == 200,
                  let url = http.url, url.scheme == "https", let host = url.host,
                  ["github.com", "release-assets.githubusercontent.com", "objects.githubusercontent.com", "github-releases.githubusercontent.com"].contains(host)
            else { result = .failure(Failure("未能从官方发布页下载安装包。")); return }
            result = Result { try stageAndSwap(archive: location, release: release, installed: target, current: current) }
        }
        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            completion(result ?? .failure(error ?? URLError(.badServerResponse)))
        }
    }

    final class Replacement {
        fileprivate let old: URL, installed: URL, work: URL
        private let lock: Int32
        fileprivate init(old: URL, installed: URL, work: URL, lock: Int32) {
            self.old = old; self.installed = installed; self.work = work; self.lock = lock
        }
        deinit { close(lock) }
        func finish(launched: Bool) throws {
            if !launched {
                do { try swap(old, installed) }
                catch { throw Failure("无法还原应用。旧版保存在 \(old.path)。") }
            }
            try? FileManager.default.removeItem(at: work)
        }
    }

    private static func swap(_ first: URL, _ second: URL) throws {
        guard renamex_np(first.path, second.path, UInt32(RENAME_SWAP)) == 0 else {
            throw Failure("无法替换应用，请将桌宠移到可写的「应用程序」目录后重试。")
        }
    }

    private static func bundleVersion(at app: URL) throws -> String {
        let info = try Data(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        guard let plist = try PropertyListSerialization.propertyList(from: info, format: nil) as? [String: Any],
              plist["CFBundleIdentifier"] as? String == bundleID, plist["CFBundleExecutable"] as? String == "WheekKeys",
              plist["CFBundlePackageType"] as? String == "APPL", let version = plist["CFBundleShortVersionString"] as? String
        else { throw Failure("应用标识或版本信息不符。") }
        return version
    }

    // Inspect the same ZIP with libarchive before extraction; this app ships only files and folders.
    private static func validateArchive(_ data: Data) throws {
        let invalid = Failure("安装包目录或文件异常。")
        try data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in
            guard let reader = archive_read_new() else { throw invalid }
            defer { archive_read_free(reader) }
            guard archive_read_support_format_zip(reader) == ARCHIVE_OK,
                  archive_read_open_memory(reader, buffer.baseAddress, buffer.count) == ARCHIVE_OK else { throw invalid }
            var entry: OpaquePointer?, total: Int64 = 0, count = 0
            while true {
                let status = archive_read_next_header(reader, &entry)
                if status == ARCHIVE_EOF { break }
                guard status == ARCHIVE_OK, let item = entry, let name = archive_entry_pathname(item),
                      let path = String(validatingUTF8: name) else { throw invalid }
                let parts = path.split(separator: "/", omittingEmptySubsequences: true)
                let size = archive_entry_size(item), type = archive_entry_filetype(item)
                guard !path.hasPrefix("/"), !path.contains("\\"), !parts.contains(".."), !parts.contains("."),
                      parts.first == "WheekKeys.app" || parts.first == "__MACOSX",
                      type == 0o100000 || type == 0o040000, archive_entry_symlink(item) == nil, archive_entry_hardlink(item) == nil,
                      size >= 0, size <= Int64(maxBytes) * 3 - total, count < 4096 else { throw invalid }
                total += size
                count += 1
            }
        }
    }

    private static func run(_ path: String, _ args: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = args
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure("安装包解压或签名校验失败。") }
    }

    static func stageAndSwap(archive: URL, release: PetUpdateChecker.Update, installed: URL, current: String) throws -> Replacement {
        let fm = FileManager.default
        let size = try archive.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard (1...maxBytes).contains(size), release.size.map({ $0 == size }) ?? true,
              let digest = release.sha256 else { throw Failure("无法校验安装包大小或来源。") }
        let data = try Data(contentsOf: archive, options: .mappedIfSafe)
        guard SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == digest else { throw Failure("安装包校验和不符。") }
        try validateArchive(data)

        let parent = installed.deletingLastPathComponent()
        guard installed.pathExtension == "app", !installed.pathComponents.contains("AppTranslocation"),
              fm.isWritableFile(atPath: parent.path) else { throw Failure("请把桌宠移到可写的「应用程序」目录后重试。") }
        let lock = open(installed.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard lock >= 0 else { throw Failure("无法打开已安装的桌宠。") }
        let work = parent.appendingPathComponent(".wheek-update-\(UUID().uuidString)", isDirectory: true)
        var created = false
        do {
            guard flock(lock, LOCK_EX | LOCK_NB) == 0 else { throw Failure("另一个桌宠正在更新。") }
            let onDisk = try bundleVersion(at: installed)
            guard let local = PetUpdateChecker.version(current), PetUpdateChecker.version(onDisk) == local,
                  let next = PetUpdateChecker.version(release.version), local.lexicographicallyPrecedes(next)
            else { throw Failure("安装位置的版本已经改变，请重新打开桌宠。") }
            try fm.createDirectory(at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            created = true
            try run("/usr/bin/ditto", ["-x", "-k", archive.path, work.path])
            let candidate = work.appendingPathComponent("WheekKeys.app")
            guard PetUpdateChecker.version(try bundleVersion(at: candidate)) == next,
                  fm.isExecutableFile(atPath: candidate.appendingPathComponent("Contents/MacOS/WheekKeys").path)
            else { throw Failure("安装包版本或启动文件不符。") }
            try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", candidate.path])
            let quarantine: [String: Any] = [kLSQuarantineTypeKey as String: kLSQuarantineTypeWebDownload,
                                              kLSQuarantineDataURLKey as String: release.url]
            try (candidate as NSURL).setResourceValue(quarantine, forKey: .quarantinePropertiesKey)
            try swap(candidate, installed)
            return Replacement(old: candidate, installed: installed, work: work, lock: lock)
        } catch {
            close(lock)
            if created { try? fm.removeItem(at: work) }
            throw error
        }
    }
}
