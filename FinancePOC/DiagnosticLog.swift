import Foundation

enum DiagnosticLaunchSource: String, Codable, Sendable {
    case xcode
    case icon
    case unknown
}

enum DiagnosticLaunchSourceDetector {
    static func detect(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> DiagnosticLaunchSource {
        if environment.keys.contains("__XCODE_BUILT_PRODUCTS_DIR_PATHS") {
            return .xcode
        }
        return .icon
    }
}

enum DiagnosticEvent {
    static let appLaunch = "app_launch"
    static let appStateMigrated = "app_state_migrated"
    static let expenseSaved = "expense_saved"
    static let saveFailed = "save_failed"
    static let loadFailed = "load_failed"
    static let notificationScheduled = "notification_scheduled"
    static let notificationTapped = "notification_tapped"
    static let notificationPermissionDenied = "notification_permission_denied"
    static let notificationScheduleFailed = "notification_schedule_failed"
    static let widgetSnapshotSaved = "widget_snapshot_saved"
    static let widgetSnapshotCorrupted = "widget_snapshot_corrupted"
    static let widgetSnapshotDeleted = "widget_snapshot_deleted"
    static let widgetTimelineReloadRequested = "widget_timeline_reload_requested"
    static let widgetLaunchRequested = "widget_launch_requested"
}

struct DiagnosticEntry: Identifiable, Equatable, Codable, Sendable {
    let id: UUID
    let timestamp: Date
    let experimentId: String?
    let source: DiagnosticLaunchSource
    let event: String
    let availability: String?
    let resultText: String?

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        experimentId: String? = nil,
        source: DiagnosticLaunchSource,
        event: String,
        availability: String? = nil,
        resultText: String? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.experimentId = experimentId
        self.source = source
        self.event = event
        self.availability = availability
        self.resultText = resultText
    }
}

enum DiagnosticLogLoadResult {
    case empty
    case entries([DiagnosticEntry])
    case failedRead(any Error)
}

enum DiagnosticLogStoreError: Error {
    case missingDirectory
    case invalidData
}

protocol DiagnosticLogPersisting: Sendable {
    func loadEntries() -> DiagnosticLogLoadResult
    func saveEntries(_ entries: [DiagnosticEntry]) throws
}

final class FileDiagnosticLogStore: DiagnosticLogPersisting {
    static let retentionLimit = 200

    private let directoryURL: URL?
    private let fileName: String

    init(directoryURL: URL?, fileName: String = "diagnostics-log.json") {
        self.directoryURL = directoryURL
        self.fileName = fileName
    }

    func loadEntries() -> DiagnosticLogLoadResult {
        guard let directoryURL else {
            return .failedRead(DiagnosticLogStoreError.missingDirectory)
        }
        guard FileManager.default.fileExists(atPath: directoryURL.path) else {
            return .empty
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
            return .failedRead(DiagnosticLogStoreError.invalidData)
        }
        do {
            let entries = try Self.decoder.decode([DiagnosticEntry].self, from: data)
            return .entries(entries)
        } catch {
            return .failedRead(error)
        }
    }

    func saveEntries(_ entries: [DiagnosticEntry]) throws {
        guard let directoryURL else {
            throw DiagnosticLogStoreError.missingDirectory
        }
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let retained = Array(entries.suffix(Self.retentionLimit))
        let data = try Self.encoder.encode(retained)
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

enum DiagnosticTextFormatter {
    static let fieldSeparator = " | "

    static func entryLine(from entry: DiagnosticEntry) -> String {
        let timestamp = Self.timestampFormatter.string(from: entry.timestamp)
        return [
            timestamp,
            entry.source.rawValue,
            entry.event,
            entry.experimentId ?? "",
            entry.availability ?? "",
            entry.resultText ?? ""
        ].joined(separator: fieldSeparator)
    }

    static func copiedText(for entries: [DiagnosticEntry]) -> String {
        entries.map { entryLine(from: $0) }.joined(separator: "\n")
    }

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()
}