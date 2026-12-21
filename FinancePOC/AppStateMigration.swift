import Foundation

enum AppStateMigrationResult: Equatable {
    case migrated
    case alreadyUpToDate
    case firstLaunch
    case failed(any Error)

    static func == (lhs: AppStateMigrationResult, rhs: AppStateMigrationResult) -> Bool {
        switch (lhs, rhs) {
        case (.migrated, .migrated),
             (.alreadyUpToDate, .alreadyUpToDate),
             (.firstLaunch, .firstLaunch),
             (.failed, .failed):
            return true
        default:
            return false
        }
    }
}

enum AppStateMigrationError: Error {
    case markerWithoutState
    case readBackMismatch
}

struct AppStateMigrationMarker: Codable, Equatable {
    static let currentVersion = 1

    var version: Int
    var migratedAt: Date
    var expenseCount: Int
    var controlLabel: String

    init(
        version: Int = currentVersion,
        migratedAt: Date = Date(),
        expenseCount: Int,
        controlLabel: String
    ) {
        self.version = version
        self.migratedAt = migratedAt
        self.expenseCount = expenseCount
        self.controlLabel = controlLabel
    }
}

enum AppStateMigration {
    static let markerFileName = "app-state-migration.json"

    static func markerURL(containerURL: URL?) -> URL? {
        containerURL?.appendingPathComponent(markerFileName)
    }

    static func migrateIfNeeded(
        shared: any AppStatePersisting,
        legacy: any AppStatePersisting,
        markerURL: URL?,
        diagnostics: (any DiagnosticLogPersisting)?
    ) -> AppStateMigrationResult {
        do {
            return try shared.withLock {
                runMigration(
                    shared: shared,
                    legacy: legacy,
                    markerURL: markerURL,
                    diagnostics: diagnostics
                )
            }
        } catch {
            log(
                diagnostics,
                event: DiagnosticEvent.saveFailed,
                availability: "миграция не выполнена",
                resultText: String(describing: error)
            )
            return .failed(error)
        }
    }

    private static func runMigration(
        shared: any AppStatePersisting,
        legacy: any AppStatePersisting,
        markerURL: URL?,
        diagnostics: (any DiagnosticLogPersisting)?
    ) -> AppStateMigrationResult {
        switch shared.loadSnapshot() {
        case .snapshot:
            repairMarkerIfAbsent(
                legacy: legacy,
                markerURL: markerURL,
                diagnostics: diagnostics
            )
            return .alreadyUpToDate
        case .failedRead(let error):
            log(
                diagnostics,
                event: DiagnosticEvent.loadFailed,
                availability: "состояние недоступно",
                resultText: String(describing: error)
            )
            return .failed(error)
        case .empty:
            break
        }
        if markerExists(markerURL) {
            let error = AppStateMigrationError.markerWithoutState
            log(
                diagnostics,
                event: DiagnosticEvent.saveFailed,
                availability: "миграция не выполнена",
                resultText: String(describing: error)
            )
            return .failed(error)
        }
        switch legacy.loadSnapshot() {
        case .snapshot(let old):
            do {
                try shared.saveSnapshot(old)
            } catch {
                log(
                    diagnostics,
                    event: DiagnosticEvent.saveFailed,
                    availability: "копия не записана",
                    resultText: String(describing: error)
                )
                return .failed(error)
            }
            guard case .snapshot(let verified) = shared.loadSnapshot(), verified == old else {
                let error = AppStateMigrationError.readBackMismatch
                log(
                    diagnostics,
                    event: DiagnosticEvent.saveFailed,
                    availability: "копия не подтверждена",
                    resultText: String(describing: error)
                )
                return .failed(error)
            }
            do {
                try writeMarker(
                    AppStateMigrationMarker(
                        expenseCount: old.expenses.count,
                        controlLabel: old.controlLabel
                    ),
                    to: markerURL
                )
            } catch {
                log(
                    diagnostics,
                    event: DiagnosticEvent.saveFailed,
                    availability: "маркер миграции не записан",
                    resultText: String(describing: error)
                )
            }
            log(
                diagnostics,
                event: DiagnosticEvent.appStateMigrated,
                availability: "данные перенесены",
                resultText: "метка \(old.controlLabel), расходов: \(old.expenses.count)"
            )
            return .migrated
        case .empty:
            return .firstLaunch
        case .failedRead(let error):
            log(
                diagnostics,
                event: DiagnosticEvent.loadFailed,
                availability: "старое состояние недоступно",
                resultText: String(describing: error)
            )
            return .failed(error)
        }
    }

    private static func repairMarkerIfAbsent(
        legacy: any AppStatePersisting,
        markerURL: URL?,
        diagnostics: (any DiagnosticLogPersisting)?
    ) {
        guard !markerExists(markerURL),
              case .snapshot(let old) = legacy.loadSnapshot() else { return }
        do {
            try writeMarker(
                AppStateMigrationMarker(
                    expenseCount: old.expenses.count,
                    controlLabel: old.controlLabel
                ),
                to: markerURL
            )
        } catch {
            log(
                diagnostics,
                event: DiagnosticEvent.saveFailed,
                availability: "маркер миграции не записан",
                resultText: String(describing: error)
            )
        }
    }

    private static func markerExists(_ markerURL: URL?) -> Bool {
        guard let markerURL else { return false }
        return FileManager.default.fileExists(atPath: markerURL.path)
    }

    private static func writeMarker(
        _ marker: AppStateMigrationMarker,
        to url: URL?
    ) throws {
        guard let url else {
            throw AppStateStoreError.missingDirectory
        }
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(marker)
        try data.write(to: url, options: .atomic)
    }

    private static func log(
        _ diagnostics: (any DiagnosticLogPersisting)?,
        event: String,
        availability: String?,
        resultText: String?
    ) {
        guard let diagnostics else { return }
        SaveQuickExpenseIntent.appendDiagnostic(
            entry: DiagnosticEntry(
                source: .unknown,
                event: event,
                availability: availability,
                resultText: resultText
            ),
            diagnostics: diagnostics
        )
    }
}
