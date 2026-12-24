import Foundation

enum BackupImportError: Error {
    case accessDenied
    case invalidData
    case unknownFormatVersion(Int)
    case unknownSnapshotVersion(Int)
    case duplicateExpenseID(UUID)
    case noFilePicked
}

struct BackupImportSummary: Equatable, Sendable {
    let exportedAt: Date
    let expenseCount: Int
}

enum BackupImportOutcome: Equatable {
    case previewed(BackupImportSummary)
    case cancelled
    case restored(AppStateSnapshot)
    case failed(any Error)

    static func == (lhs: BackupImportOutcome, rhs: BackupImportOutcome) -> Bool {
        switch (lhs, rhs) {
        case (.previewed(let lhsSummary), .previewed(let rhsSummary)):
            return lhsSummary == rhsSummary
        case (.cancelled, .cancelled):
            return true
        case (.restored(let lhsSnapshot), .restored(let rhsSnapshot)):
            return lhsSnapshot == rhsSnapshot
        case (.failed, .failed):
            return true
        default:
            return false
        }
    }
}

protocol BackupReading: Sendable {
    func readAndValidate(at url: URL) throws -> BackupFile
}

final class BackupFileReader: BackupReading {
    func readAndValidate(at url: URL) throws -> BackupFile {
        guard url.startAccessingSecurityScopedResource() else {
            throw BackupImportError.accessDenied
        }
        defer {
            url.stopAccessingSecurityScopedResource()
        }
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw BackupImportError.invalidData
        }
        guard !data.isEmpty else {
            throw BackupImportError.invalidData
        }
        let file: BackupFile
        do {
            file = try Self.decoder.decode(BackupFile.self, from: data)
        } catch {
            throw BackupImportError.invalidData
        }
        guard file.formatVersion == BackupFile.currentFormatVersion else {
            throw BackupImportError.unknownFormatVersion(file.formatVersion)
        }
        guard file.snapshot.version == AppStateSnapshot.currentVersion else {
            throw BackupImportError.unknownSnapshotVersion(file.snapshot.version)
        }
        var seenIDs = Set<UUID>()
        for expense in file.snapshot.expenses {
            guard seenIDs.insert(expense.id).inserted else {
                throw BackupImportError.duplicateExpenseID(expense.id)
            }
        }
        guard file.snapshot.hasConsistentTestEvent else {
            throw BackupImportError.invalidData
        }
        return file
    }

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

enum BackupImportSummaryFormatter {
    static func detailsText(exportedAt: Date, expenseCount: Int) -> String {
        "Дата экспорта: \(dateFormatter.string(from: exportedAt)), записей: \(expenseCount)"
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "dd.MM.yyyy HH:mm"
        return formatter
    }()
}

final class BackupImportFlow {
    private let reading: any BackupReading
    private let onFinish: (BackupImportOutcome) -> Void
    private var pendingFile: BackupFile?

    init(
        reading: any BackupReading = BackupFileReader(),
        onFinish: @escaping (BackupImportOutcome) -> Void
    ) {
        self.reading = reading
        self.onFinish = onFinish
    }

    func filePicked(_ urls: [URL]) {
        guard let url = urls.first else {
            onFinish(.failed(BackupImportError.noFilePicked))
            return
        }
        do {
            let file = try reading.readAndValidate(at: url)
            pendingFile = file
            let summary = BackupImportSummary(
                exportedAt: file.exportedAt,
                expenseCount: file.snapshot.expenses.count
            )
            onFinish(.previewed(summary))
        } catch {
            onFinish(.failed(error))
        }
    }

    func pickerCancelled() {
        onFinish(.cancelled)
    }

    func confirmationCancelled() {
        pendingFile = nil
        onFinish(.cancelled)
    }

    func restoreConfirmed(persisting: any AppStatePersisting) {
        guard let file = pendingFile else {
            onFinish(.failed(BackupImportError.invalidData))
            return
        }
        do {
            try persisting.withLock {
                try persisting.saveSnapshot(file.snapshot)
            }
            pendingFile = nil
            onFinish(.restored(file.snapshot))
        } catch {
            onFinish(.failed(error))
        }
    }
}
