import Foundation

enum BackupDiagnosticEvent {
    static let saved = "backup_saved"
    static let cancelled = "backup_cancelled"
    static let failed = "backup_failed"
    static let restored = "restore_saved"
    static let restoreCancelled = "restore_cancelled"
    static let restoreFailed = "restore_failed"
}

struct BackupFile: Codable, Equatable, Sendable {
    static let currentFormatVersion = 1

    let formatVersion: Int
    let exportedAt: Date
    let snapshot: AppStateSnapshot

    init(
        formatVersion: Int = currentFormatVersion,
        exportedAt: Date = Date(),
        snapshot: AppStateSnapshot
    ) {
        self.formatVersion = formatVersion
        self.exportedAt = exportedAt
        self.snapshot = snapshot
    }
}

enum BackupFileNameFormatter {
    static func fileName(exportedAt: Date) -> String {
        "financepoc-backup-\(timestampFormatter.string(from: exportedAt)).json"
    }

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter
    }()
}

enum BackupExportOutcome: Equatable {
    case saved(URL)
    case cancelled
    case failed(any Error)

    static func == (lhs: BackupExportOutcome, rhs: BackupExportOutcome) -> Bool {
        switch (lhs, rhs) {
        case (.saved(let lhsURL), .saved(let rhsURL)):
            return lhsURL == rhsURL
        case (.cancelled, .cancelled):
            return true
        case (.failed, .failed):
            return true
        default:
            return false
        }
    }
}

enum BackupExportError: Error {
    case accessDenied
    case noFolderPicked
}

protocol BackupWriting: Sendable {
    func write(_ file: BackupFile, to folderURL: URL) throws -> URL
}

final class BackupFolderWriter: BackupWriting {
    func write(_ file: BackupFile, to folderURL: URL) throws -> URL {
        guard folderURL.startAccessingSecurityScopedResource() else {
            throw BackupExportError.accessDenied
        }
        defer {
            folderURL.stopAccessingSecurityScopedResource()
        }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folderURL.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw CocoaError(.fileNoSuchFile)
        }
        let data = try Self.encoder.encode(file)
        let fileName = BackupFileNameFormatter.fileName(exportedAt: file.exportedAt)
        let fileURL = folderURL.appendingPathComponent(fileName)
        let temporaryURL = folderURL.appendingPathComponent("\(fileName).tmp-\(UUID().uuidString)")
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
        return fileURL
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()
}

final class BackupExportFlow {
    private let writing: any BackupWriting
    private let onFinish: (BackupExportOutcome) -> Void

    init(
        writing: any BackupWriting = BackupFolderWriter(),
        onFinish: @escaping (BackupExportOutcome) -> Void
    ) {
        self.writing = writing
        self.onFinish = onFinish
    }

    func folderPicked(_ urls: [URL], snapshot: AppStateSnapshot) {
        guard let folderURL = urls.first else {
            onFinish(.failed(BackupExportError.noFolderPicked))
            return
        }
        do {
            let fileURL = try writing.write(BackupFile(snapshot: snapshot), to: folderURL)
            onFinish(.saved(fileURL))
        } catch {
            onFinish(.failed(error))
        }
    }

    func pickerCancelled() {
        onFinish(.cancelled)
    }
}