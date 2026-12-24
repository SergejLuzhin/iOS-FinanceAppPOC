import Darwin
import Foundation

struct AppStateSnapshot: Codable, Equatable, Sendable {
    static let currentVersion = 1

    var version: Int
    var controlLabel: String
    var initialBalanceMinor: Int
    var expenses: [Expense]
    var testEvent: TestExpenseEvent? = nil

    init(
        version: Int = currentVersion,
        controlLabel: String,
        initialBalanceMinor: Int,
        expenses: [Expense] = []
    ) {
        self.version = version
        self.controlLabel = controlLabel
        self.initialBalanceMinor = initialBalanceMinor
        self.expenses = expenses
    }

    var hasConsistentTestEvent: Bool {
        guard let event = testEvent else { return true }
        guard event.amountMinor > 0 else { return false }
        let matching = expenses.filter { $0.id == event.id }
        guard let processedAt = event.processedAt else {
            return matching.isEmpty
        }
        guard processedAt >= event.dueAt else { return false }
        guard matching.count == 1,
              let expense = matching.first,
              expense.amountMinor == event.amountMinor,
              expense.createdAt == event.dueAt else { return false }
        return true
    }
}

struct TestExpenseEvent: Codable, Equatable, Sendable {
    let id: UUID
    let dueAt: Date
    let amountMinor: Int
    var processedAt: Date?

    init(id: UUID, dueAt: Date, amountMinor: Int, processedAt: Date?) {
        self.id = id
        self.dueAt = dueAt
        self.amountMinor = amountMinor
        self.processedAt = processedAt
    }
}

enum AppStateLoadResult {
    case empty
    case snapshot(AppStateSnapshot)
    case failedRead(any Error)
}

enum AppStateStoreError: Error {
    case missingDirectory
    case invalidData
    case unknownVersion(Int)
    case busy
    case unavailableState
}

protocol AppStatePersisting {
    func loadSnapshot() -> AppStateLoadResult
    func saveSnapshot(_ snapshot: AppStateSnapshot) throws
    func withLock<T>(_ body: () throws -> T) throws -> T
}

final class FileAppStateStore: AppStatePersisting {
    private let directoryURL: URL?
    private let fileName: String

    init(directoryURL: URL?, fileName: String = "app-state.json") {
        self.directoryURL = directoryURL
        self.fileName = fileName
    }

    func loadSnapshot() -> AppStateLoadResult {
        guard let directoryURL else {
            return .failedRead(AppStateStoreError.missingDirectory)
        }
        guard FileManager.default.fileExists(atPath: directoryURL.path) else {
            return .failedRead(AppStateStoreError.missingDirectory)
        }
        let fileURL = directoryURL.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return .empty
        }
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch {
            return .failedRead(error)
        }
        guard !data.isEmpty else {
            return .failedRead(AppStateStoreError.invalidData)
        }
        do {
            let snapshot = try Self.decoder.decode(AppStateSnapshot.self, from: data)
            guard snapshot.version == AppStateSnapshot.currentVersion else {
                return .failedRead(AppStateStoreError.unknownVersion(snapshot.version))
            }
            guard snapshot.hasConsistentTestEvent else {
                return .failedRead(AppStateStoreError.invalidData)
            }
            return .snapshot(snapshot)
        } catch {
            return .failedRead(error)
        }
    }

    func saveSnapshot(_ snapshot: AppStateSnapshot) throws {
        guard snapshot.hasConsistentTestEvent else {
            throw AppStateStoreError.invalidData
        }
        guard let directoryURL else {
            throw AppStateStoreError.missingDirectory
        }
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let data = try Self.encoder.encode(snapshot)
        let fileURL = directoryURL.appendingPathComponent(fileName)
        let temporaryURL = directoryURL.appendingPathComponent("\(fileName).tmp-\(UUID().uuidString)")
        try data.write(to: temporaryURL, options: .atomic)
        do {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                _ = try FileManager.default.replaceItemAt(fileURL, withItemAt: temporaryURL)
            } else {
                try FileManager.default.moveItem(at: temporaryURL, to: fileURL)
            }
        } catch {
            try? FileManager.default.removeItem(at: temporaryURL)
            throw error
        }
    }

    func withLock<T>(_ body: () throws -> T) throws -> T {
        guard let directoryURL else {
            throw AppStateStoreError.missingDirectory
        }
        let lockName = URL(fileURLWithPath: fileName).deletingPathExtension().lastPathComponent + ".lock"
        let path = directoryURL.appendingPathComponent(lockName).path
        let descriptor = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else {
            throw AppStateStoreError.missingDirectory
        }
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else {
            if errno == EWOULDBLOCK {
                throw AppStateStoreError.busy
            }
            throw AppStateStoreError.missingDirectory
        }
        defer { flock(descriptor, LOCK_UN) }
        return try body()
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
