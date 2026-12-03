import Foundation
import Darwin

struct DeskTodo {
    let id: UUID
    let text: String
    let created: String
    var completed: String?

    var signCaption: String {
        let marker = "☐ "
        var prefix = marker
        var count = marker.unicodeScalars.count
        for character in text {
            count += character.unicodeScalars.count
            if count > LocalPeers.signLimit { return prefix + "…" }
            if count < LocalPeers.signLimit { prefix.append(character) }
        }
        return marker + text
    }
}

final class DeskTodos {
    enum Problem: LocalizedError {
        case text, format, busy
        var errorDescription: String? {
            switch self {
            case .text: return "请输入一行待办。"
            case .format: return "无法读取待办记录。"
            case .busy: return "未能保存待办，请稍后重试。"
            }
        }
    }

    private let file: URL
    private let stamp = DateFormatter()
    private(set) var items: [DeskTodo] = []
    private(set) var loadError: String?
    var current: DeskTodo? { items.first { $0.completed == nil } }
    func displaySign(fallback: String) -> String { current?.signCaption ?? fallback }

    init(directory: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("WheekKeys", isDirectory: true)) {
        file = directory.appendingPathComponent("todos.tsv")
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.calendar = Calendar(identifier: .gregorian)
        stamp.timeZone = .autoupdatingCurrent
        stamp.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSxxx"
        stamp.isLenient = false
        do { items = try read() } catch { loadError = "无法读取待办记录。" }
    }

    private func read() throws -> [DeskTodo] {
        let content: String
        do { content = try String(contentsOf: file, encoding: .utf8) }
        catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError { return [] }
        var lines = content.components(separatedBy: "\n")
        guard lines.first == "WheekKeysTodos1" else { throw Problem.format }
        if lines.last == "" { lines.removeLast() }
        var ids = Set<UUID>()
        return try lines.dropFirst().map { line in
            let parts = line.components(separatedBy: "\t")
            guard parts.count == 4, let id = UUID(uuidString: parts[0]), ids.insert(id).inserted,
                  stamp.date(from: parts[1]) != nil, parts[2].isEmpty || stamp.date(from: parts[2]) != nil,
                  !parts[3].isEmpty, LocalPeers.normalizedText(parts[3], limit: .max) == parts[3] else { throw Problem.format }
            return DeskTodo(id: id, text: parts[3], created: parts[1], completed: parts[2].isEmpty ? nil : parts[2])
        }
    }

    func add(_ input: String, at date: Date = Date()) throws {
        guard let text = LocalPeers.normalizedText(input, limit: .max), !text.isEmpty else { throw Problem.text }
        try save { $0.append(DeskTodo(id: UUID(), text: text, created: self.stamp.string(from: date))) }
    }

    func complete(_ id: UUID, at date: Date = Date()) throws {
        try save { updated in
            guard let index = updated.firstIndex(where: { $0.id == id }) else { throw Problem.format }
            if updated[index].completed == nil { updated[index].completed = self.stamp.string(from: date) }
        }
    }

    private func save(_ change: (inout [DeskTodo]) throws -> Void) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let descriptor = Darwin.open(file.path + ".lock", O_RDWR | O_CREAT, mode_t(0o600))
        guard descriptor >= 0 else { throw Problem.busy }
        defer { Darwin.close(descriptor) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { throw Problem.busy }
        var updated = try read()
        try change(&updated)
        let lines = updated.map { [$0.id.uuidString.lowercased(), $0.created, $0.completed ?? "", $0.text].joined(separator: "\t") }
        let content = (["WheekKeysTodos1"] + lines).joined(separator: "\n") + "\n"
        try Data(content.utf8).write(to: file, options: .atomic)
        items = updated
        loadError = nil
    }
}
