import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

final class PetUpdateChecker {
    static let maxDownloadSize = 100 * 1024 * 1024
    private struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let browser_download_url: String
            let digest: String?
            let size: Int?
        }
        let tag_name: String
        let draft: Bool
        let prerelease: Bool
        let assets: [Asset]
    }
    struct Update {
        let url: URL
        let version: String
        let sha256: String?
        let size: Int?
    }
    private enum InvalidRelease: Error { case version, digest, size }
    private let endpoint = URL(string: "https://api.github.com/repos/gwtt/guinea-pig-keyboard/releases/latest")!
    private static let releasePage = URL(string: "https://github.com/gwtt/guinea-pig-keyboard/releases/latest")!
    private var checking = false
    private var lastSuccess: TimeInterval?
    private(set) var available: Update?

    static func version(_ value: String) -> [Int]? {
        let value = value.hasPrefix("v") ? String(value.dropFirst()) : value
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count), parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              parts.allSatisfy({ Int($0) != nil }) else { return nil }
        return parts.map { Int($0)! } + Array(repeating: 0, count: 3 - parts.count)
    }

    static func release(data: Data, currentVersion: String) throws -> Update? {
        let release = try JSONDecoder().decode(Release.self, from: data)
        guard let current = version(currentVersion), let latest = version(release.tag_name) else { throw InvalidRelease.version }
        guard !release.draft, !release.prerelease, current.lexicographicallyPrecedes(latest), let asset = release.assets.first(where: { $0.name == "WheekKeys-macOS.zip" }),
              let url = URL(string: asset.browser_download_url), url.scheme == "https", url.host == "github.com",
              url.user == nil, url.password == nil, url.port == nil, url.query == nil, url.fragment == nil,
              url.path == "/gwtt/guinea-pig-keyboard/releases/download/\(release.tag_name)/WheekKeys-macOS.zip" else { return nil }
        var sha256: String?
        if let digest = asset.digest {
            let hex = digest.dropFirst(7)
            guard digest.hasPrefix("sha256:"), hex.count == 64, hex.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { throw InvalidRelease.digest }
            sha256 = hex.lowercased()
        }
        if let size = asset.size, !(1...maxDownloadSize).contains(size) { throw InvalidRelease.size }
        return Update(url: url, version: release.tag_name, sha256: sha256, size: asset.size)
    }

    static func release(releasePage page: URL, currentVersion: String) throws -> Update? {
        let tag = page.lastPathComponent
        guard page.scheme == "https", page.host == releasePage.host, page.user == nil, page.password == nil,
              page.port == nil, page.query == nil, page.fragment == nil, tag.hasPrefix("v"),
              page.path == "/gwtt/guinea-pig-keyboard/releases/tag/\(tag)",
              let latest = version(tag), let current = version(currentVersion) else { throw InvalidRelease.version }
        guard current.lexicographicallyPrecedes(latest) else { return nil }
        let url = URL(string: "https://github.com/gwtt/guinea-pig-keyboard/releases/download/\(tag)/WheekKeys-macOS.zip")!
        return Update(url: url, version: tag, sha256: nil, size: nil)
    }

    func check(completion: @escaping () -> Void) {
        if checking || lastSuccess.map({ ProcessInfo.processInfo.systemUptime - $0 < 300 }) == true { return }
        checking = true
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("WheekKeys-macOS", forHTTPHeaderField: "User-Agent")
        let current = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            guard let self = self else { return }
            if let status = (response as? HTTPURLResponse)?.statusCode, status == 403 || status == 429 {
                self.checkReleasePage(current: current, completion: completion)
                return
            }
            let result: Result<Update?, Error>
            if error == nil, (response as? HTTPURLResponse)?.statusCode == 200, let data = data {
                result = Result { try Self.release(data: data, currentVersion: current) }
            } else {
                result = .failure(error ?? URLError(.badServerResponse))
            }
            self.finish(result, completion: completion)
        }.resume()
    }

    private func checkReleasePage(current: String, completion: @escaping () -> Void) {
        var request = URLRequest(url: Self.releasePage, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.httpMethod = "HEAD"
        URLSession.shared.dataTask(with: request) { [weak self] _, response, error in
            guard let self = self else { return }
            guard let response = response as? HTTPURLResponse, response.statusCode == 200, let page = response.url else {
                self.finish(.failure(error ?? URLError(.badServerResponse)), completion: completion)
                return
            }
            self.finish(Result { try Self.release(releasePage: page, currentVersion: current) }, completion: completion)
        }.resume()
    }

    private func finish(_ result: Result<Update?, Error>, completion: @escaping () -> Void) {
        DispatchQueue.main.async {
            self.checking = false
            if case .success(let update) = result {
                self.available = update
                self.lastSuccess = ProcessInfo.processInfo.systemUptime
            }
            completion()
        }
    }
}
