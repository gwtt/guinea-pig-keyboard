import CryptoKit
import Foundation

// Install only into a disposable copy. The launch result selects commit or rollback.
func runUpdatePackageSmokeTest(archive: URL) throws {
    let fm = FileManager.default
    let work = fm.temporaryDirectory.appendingPathComponent("wheek-updater-test-\(UUID().uuidString)")
    let installed = work.appendingPathComponent("桌宠 测试.app")
    let contents = installed.appendingPathComponent("Contents")
    try fm.createDirectory(at: contents, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: work) }
    let source = Bundle.main.bundleURL.appendingPathComponent("Contents/Info.plist")
    var old = try PropertyListSerialization.propertyList(from: Data(contentsOf: source), format: nil) as! [String: Any]
    let version = old["CFBundleShortVersionString"] as! String
    old["CFBundleShortVersionString"] = "0.0.0"
    let oldInfo = try PropertyListSerialization.data(fromPropertyList: old, format: .xml, options: 0)
    let plist = contents.appendingPathComponent("Info.plist")
    try oldInfo.write(to: plist)
    let marker = contents.appendingPathComponent("original")
    try Data().write(to: marker)
    let zip = try Data(contentsOf: archive)
    let hash = SHA256.hash(data: zip).map { String(format: "%02x", $0) }.joined()
    func release(_ tag: String, _ checksum: String) throws -> PetUpdateChecker.Update {
        let url = "https://github.com/gwtt/guinea-pig-keyboard/releases/download/v\(tag)/WheekKeys-macOS.zip"
        let manifest: [String: Any] = ["tag_name": "v\(tag)", "draft": false, "prerelease": false,
            "assets": [["name": "WheekKeys-macOS.zip", "browser_download_url": url, "size": zip.count, "digest": "sha256:\(checksum)"]]]
        let data = try JSONSerialization.data(withJSONObject: manifest)
        return try PetUpdateChecker.release(data: data, currentVersion: "0.0.0")!
    }
    let update = try release(version, hash)
    let badDigest = try release(version, String(repeating: "0", count: 64))
    let wrongVersion = try release(version == "9.9.9" ? "9.9.8" : "9.9.9", hash)
    for invalid in [badDigest, wrongVersion] {
        do {
            _ = try MacUpdateInstaller.stageAndSwap(archive: archive, release: invalid, installed: installed, current: "0.0.0")
            fatalError("无效安装包替换了旧版")
        } catch {
            let saved = try Data(contentsOf: plist)
            precondition(saved == oldInfo && fm.fileExists(atPath: marker.path))
        }
    }
    do {
        let swap = try MacUpdateInstaller.stageAndSwap(archive: archive, release: update, installed: installed, current: "0.0.0")
        precondition(!fm.fileExists(atPath: marker.path))
        try swap.finish(launched: false)
    }
    let restored = try Data(contentsOf: plist)
    precondition(restored == oldInfo && fm.fileExists(atPath: marker.path))
    let swap = try MacUpdateInstaller.stageAndSwap(archive: archive, release: update, installed: installed, current: "0.0.0")
    try swap.finish(launched: true)
    precondition(!fm.fileExists(atPath: marker.path) && fm.isExecutableFile(atPath: contents.appendingPathComponent("MacOS/WheekKeys").path))
    let remaining = try fm.contentsOfDirectory(atPath: work.path)
    precondition(remaining == [installed.lastPathComponent])
}
