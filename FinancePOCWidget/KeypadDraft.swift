import Darwin
import Foundation

struct KeypadDraft: Codable, Equatable {
    enum Phase: String, Codable {
        case editing, pending
    }

    var session = UUID()
    var revision = 0
    var text = ""
    var message = ""
    var phase: Phase? = .editing

    var marker: String {
        "\(session.uuidString.prefix(8)) r\(revision) \(phase?.rawValue ?? "16")"
    }

    var isValid: Bool {
        revision >= 0 && revision < Int.max && (text.isEmpty ||
            text.wholeMatch(of: #/[0-9]{1,9}(,[0-9]{0,2})?/#) != nil)
    }

    mutating func edit(_ key: String) {
        let previous = text
        switch key {
        case "delete":
            if !text.isEmpty { text.removeLast() }
        case ",":
            if !text.contains(",") { text = text.isEmpty ? "0," : text + "," }
        case "0", "1", "2", "3", "4", "5", "6", "7", "8", "9":
            text = text == "0" ? key : text + key
        default:
            return
        }
        guard isValid else {
            text = previous
            message = "До 9 цифр и 2 знаков копеек"
            return
        }
        guard previous != text else { return }
        revision += 1
        message = ""
    }
}

enum KeypadError: Error {
    case busy
    case unavailable
    case invalidDraft
    case conflictingExpense
    case unresolvedSave
}

protocol KeypadDraftPersisting {
    func withLock<T>(_ body: () throws -> T) throws -> T
    func read() throws -> KeypadDraft
    func write(_ draft: KeypadDraft) throws
}

extension KeypadDraftPersisting {
    func edit(key: String, session: String, trace: KeypadTrace? = nil) throws {
        trace?.detail = "\(key) экран \(session.prefix(8))"
        let result = try withLock {
            trace?.detail += " чтение"
            var draft = try read()
            trace?.detail += " \(draft.marker)"
            guard draft.session.uuidString == session else { return "старый сеанс" }
            guard draft.phase == .editing else { return "нужна сверка" }
            let before = draft
            if key == "cancel" {
                draft = KeypadDraft(message: "Ввод отменён")
            } else {
                draft.edit(key)
            }
            guard draft != before else { return "без изменений" }
            trace?.detail += " запись"
            try write(draft)
            return "готово \(draft.marker)"
        }
        trace?.finish(result)
    }
}

struct KeypadDraftStore: KeypadDraftPersisting {
    let containerURL: URL?

    private func fileURL() throws -> URL {
        guard let containerURL else { throw KeypadError.unavailable }
        return containerURL.appendingPathComponent("keypad-draft.json")
    }

    func withLock<T>(_ body: () throws -> T) throws -> T {
        guard let containerURL else { throw KeypadError.unavailable }
        let path = containerURL.appendingPathComponent("keypad-draft.lock").path
        let descriptor = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw KeypadError.unavailable }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            if errno == EWOULDBLOCK { throw KeypadError.busy }
            throw KeypadError.unavailable
        }
        defer { flock(descriptor, LOCK_UN) }
        return try body()
    }

    func read() throws -> KeypadDraft {
        let draft = try JSONDecoder().decode(KeypadDraft.self, from: Data(contentsOf: fileURL()))
        guard draft.isValid else { throw KeypadError.invalidDraft }
        return draft
    }

    func write(_ draft: KeypadDraft) throws {
        guard draft.isValid else { throw KeypadError.invalidDraft }
        try JSONEncoder().encode(draft).write(to: fileURL(), options: .atomic)
    }
}
