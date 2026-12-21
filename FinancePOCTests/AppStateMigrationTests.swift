import Foundation
import Testing

@testable import FinancePOC

struct AppStateMigrationTests {
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeSnapshot(
        controlLabel: String = UUID().uuidString,
        initialBalanceMinor: Int = 1_000_000,
        expenses: [Expense] = []
    ) -> AppStateSnapshot {
        AppStateSnapshot(
            controlLabel: controlLabel,
            initialBalanceMinor: initialBalanceMinor,
            expenses: expenses
        )
    }

    private func markerURL(in directoryURL: URL) -> URL {
        directoryURL.appendingPathComponent(AppStateMigration.markerFileName)
    }

    private func readMarker(in directoryURL: URL) throws -> AppStateMigrationMarker {
        let data = try Data(contentsOf: markerURL(in: directoryURL))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(AppStateMigrationMarker.self, from: data)
    }

    private func legacyExpenses() -> [Expense] {
        [
            Expense(amountMinor: 85_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000)),
            Expense(amountMinor: 1_250, createdAt: Date(timeIntervalSince1970: 1_700_000_060)),
        ]
    }

    @Test func migrationCopiesLegacySnapshotAndWritesMarker() throws {
        let sharedDirectory = try makeTemporaryDirectory()
        let legacyDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: sharedDirectory)
            try? FileManager.default.removeItem(at: legacyDirectory)
        }
        let expenses = legacyExpenses()
        let legacySnapshot = makeSnapshot(controlLabel: "legacy-label", expenses: expenses)
        let legacyStore = FileAppStateStore(directoryURL: legacyDirectory)
        try legacyStore.saveSnapshot(legacySnapshot)
        let sharedStore = FileAppStateStore(directoryURL: sharedDirectory)
        let diagnostics = FakeDiagnosticLogStore()

        let result = AppStateMigration.migrateIfNeeded(
            shared: sharedStore,
            legacy: legacyStore,
            markerURL: AppStateMigration.markerURL(containerURL: sharedDirectory),
            diagnostics: diagnostics
        )

        #expect(result == .migrated)
        guard case .snapshot(let sharedSnapshot) = sharedStore.loadSnapshot() else {
            Issue.record("Expected migrated snapshot in shared store")
            return
        }
        #expect(sharedSnapshot == legacySnapshot)
        #expect(sharedSnapshot.expenses.map(\.id) == expenses.map(\.id))
        guard case .snapshot(let legacyAfter) = legacyStore.loadSnapshot() else {
            Issue.record("Expected legacy snapshot to remain")
            return
        }
        #expect(legacyAfter == legacySnapshot)
        let marker = try readMarker(in: sharedDirectory)
        #expect(marker.version == AppStateMigrationMarker.currentVersion)
        #expect(marker.expenseCount == 2)
        #expect(marker.controlLabel == "legacy-label")
        #expect(diagnostics.entries.contains { $0.event == DiagnosticEvent.appStateMigrated })
    }

    @Test func repeatedMigrationStaysUpToDateWithoutDuplicates() throws {
        let sharedDirectory = try makeTemporaryDirectory()
        let legacyDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: sharedDirectory)
            try? FileManager.default.removeItem(at: legacyDirectory)
        }
        let expenses = legacyExpenses()
        let legacySnapshot = makeSnapshot(controlLabel: "legacy-label", expenses: expenses)
        let legacyStore = FileAppStateStore(directoryURL: legacyDirectory)
        try legacyStore.saveSnapshot(legacySnapshot)
        let sharedStore = FileAppStateStore(directoryURL: sharedDirectory)

        let first = AppStateMigration.migrateIfNeeded(
            shared: sharedStore,
            legacy: legacyStore,
            markerURL: AppStateMigration.markerURL(containerURL: sharedDirectory),
            diagnostics: nil
        )
        let second = AppStateMigration.migrateIfNeeded(
            shared: sharedStore,
            legacy: legacyStore,
            markerURL: AppStateMigration.markerURL(containerURL: sharedDirectory),
            diagnostics: nil
        )

        #expect(first == .migrated)
        #expect(second == .alreadyUpToDate)
        guard case .snapshot(let sharedSnapshot) = sharedStore.loadSnapshot() else {
            Issue.record("Expected shared snapshot after repeat")
            return
        }
        #expect(sharedSnapshot == legacySnapshot)
        #expect(sharedSnapshot.expenses.count == 2)
        #expect(Set(sharedSnapshot.expenses.map(\.id)).count == 2)
        guard case .snapshot(let legacyAfter) = legacyStore.loadSnapshot() else {
            Issue.record("Expected legacy snapshot to remain")
            return
        }
        #expect(legacyAfter == legacySnapshot)
    }

    @Test func interruptedMigrationRepairsMarkerOnRerun() throws {
        let sharedDirectory = try makeTemporaryDirectory()
        let legacyDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: sharedDirectory)
            try? FileManager.default.removeItem(at: legacyDirectory)
        }
        let snapshot = makeSnapshot(controlLabel: "interrupted-label", expenses: legacyExpenses())
        let legacyStore = FileAppStateStore(directoryURL: legacyDirectory)
        try legacyStore.saveSnapshot(snapshot)
        let sharedStore = FileAppStateStore(directoryURL: sharedDirectory)
        try sharedStore.saveSnapshot(snapshot)

        let result = AppStateMigration.migrateIfNeeded(
            shared: sharedStore,
            legacy: legacyStore,
            markerURL: AppStateMigration.markerURL(containerURL: sharedDirectory),
            diagnostics: nil
        )

        #expect(result == .alreadyUpToDate)
        #expect(FileManager.default.fileExists(atPath: markerURL(in: sharedDirectory).path))
        guard case .snapshot(let sharedAfter) = sharedStore.loadSnapshot() else {
            Issue.record("Expected shared snapshot after repair")
            return
        }
        #expect(sharedAfter == snapshot)
    }

    @Test func failedSharedWriteFailsMigrationAndKeepsLegacy() throws {
        let sharedDirectory = try makeTemporaryDirectory()
        let legacyDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: sharedDirectory)
            try? FileManager.default.removeItem(at: legacyDirectory)
        }
        let legacySnapshot = makeSnapshot(controlLabel: "legacy-label", expenses: legacyExpenses())
        let legacyStore = FileAppStateStore(directoryURL: legacyDirectory)
        try legacyStore.saveSnapshot(legacySnapshot)
        let diagnostics = FakeDiagnosticLogStore()

        let result = AppStateMigration.migrateIfNeeded(
            shared: FailingSharedPersisting(),
            legacy: legacyStore,
            markerURL: AppStateMigration.markerURL(containerURL: sharedDirectory),
            diagnostics: diagnostics
        )

        guard case .failed = result else {
            Issue.record("Expected .failed, got \(result)")
            return
        }
        guard case .snapshot(let legacyAfter) = legacyStore.loadSnapshot() else {
            Issue.record("Expected legacy snapshot to remain")
            return
        }
        #expect(legacyAfter == legacySnapshot)
        #expect(!FileManager.default.fileExists(atPath: markerURL(in: sharedDirectory).path))
        #expect(diagnostics.entries.contains { $0.event == DiagnosticEvent.saveFailed })
    }

    @Test func readBackMismatchFailsWithoutMarker() throws {
        let sharedDirectory = try makeTemporaryDirectory()
        let legacyDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: sharedDirectory)
            try? FileManager.default.removeItem(at: legacyDirectory)
        }
        let legacySnapshot = makeSnapshot(controlLabel: "legacy-label", expenses: legacyExpenses())
        let legacyStore = FileAppStateStore(directoryURL: legacyDirectory)
        try legacyStore.saveSnapshot(legacySnapshot)
        let diagnostics = FakeDiagnosticLogStore()

        let result = AppStateMigration.migrateIfNeeded(
            shared: MismatchedReadBackPersisting(),
            legacy: legacyStore,
            markerURL: AppStateMigration.markerURL(containerURL: sharedDirectory),
            diagnostics: diagnostics
        )

        guard case .failed = result else {
            Issue.record("Expected .failed, got \(result)")
            return
        }
        #expect(!FileManager.default.fileExists(atPath: markerURL(in: sharedDirectory).path))
        #expect(diagnostics.entries.contains { $0.event == DiagnosticEvent.saveFailed })
    }

    @MainActor
    @Test func firstLaunchWritesNoStateAndSeedingCreatesFreshState() throws {
        let sharedDirectory = try makeTemporaryDirectory()
        let legacyDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: sharedDirectory)
            try? FileManager.default.removeItem(at: legacyDirectory)
        }
        let diagnostics = FakeDiagnosticLogStore()

        let result = AppStateMigration.migrateIfNeeded(
            shared: FileAppStateStore(directoryURL: sharedDirectory),
            legacy: FileAppStateStore(directoryURL: legacyDirectory),
            markerURL: AppStateMigration.markerURL(containerURL: sharedDirectory),
            diagnostics: diagnostics
        )

        #expect(result == .firstLaunch)
        #expect(!FileManager.default.fileExists(
            atPath: sharedDirectory.appendingPathComponent("app-state.json").path
        ))
        #expect(!FileManager.default.fileExists(atPath: markerURL(in: sharedDirectory).path))
        #expect(diagnostics.entries.isEmpty)

        let handler = KeypadHandler(
            drafts: KeypadDraftStore(containerURL: sharedDirectory),
            state: FileAppStateStore(directoryURL: sharedDirectory),
            diagnostics: FakeDiagnosticLogStore(),
            publisher: WidgetSnapshotPublisher(
                snapshotStore: WidgetSnapshotStore(containerURL: sharedDirectory),
                timelineReloading: FakeTimelineReloader()
            )
        )
        let fresh = try handler.initializeMissingState()
        #expect(!fresh.controlLabel.isEmpty)
        #expect(fresh.initialBalanceMinor == 1_000_000)
        #expect(fresh.expenses.isEmpty)
        guard case .snapshot(let saved) = FileAppStateStore(directoryURL: sharedDirectory).loadSnapshot() else {
            Issue.record("Expected seeded snapshot on disk")
            return
        }
        #expect(saved == fresh.appStateSnapshot())
    }

    @Test func corruptedLegacyFailsWithoutCreatingShared() throws {
        let sharedDirectory = try makeTemporaryDirectory()
        let legacyDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: sharedDirectory)
            try? FileManager.default.removeItem(at: legacyDirectory)
        }
        let garbage = Data("not json".utf8)
        try garbage.write(to: legacyDirectory.appendingPathComponent("app-state.json"))
        let diagnostics = FakeDiagnosticLogStore()

        let result = AppStateMigration.migrateIfNeeded(
            shared: FileAppStateStore(directoryURL: sharedDirectory),
            legacy: FileAppStateStore(directoryURL: legacyDirectory),
            markerURL: AppStateMigration.markerURL(containerURL: sharedDirectory),
            diagnostics: diagnostics
        )

        guard case .failed = result else {
            Issue.record("Expected .failed, got \(result)")
            return
        }
        #expect(!FileManager.default.fileExists(
            atPath: sharedDirectory.appendingPathComponent("app-state.json").path
        ))
        #expect(!FileManager.default.fileExists(atPath: markerURL(in: sharedDirectory).path))
        #expect(try Data(contentsOf: legacyDirectory.appendingPathComponent("app-state.json")) == garbage)
        #expect(diagnostics.entries.contains { $0.event == DiagnosticEvent.loadFailed })
    }

    @Test func legacyUnknownVersionFails() throws {
        let sharedDirectory = try makeTemporaryDirectory()
        let legacyDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: sharedDirectory)
            try? FileManager.default.removeItem(at: legacyDirectory)
        }
        let legacyStore = FileAppStateStore(directoryURL: legacyDirectory)
        try legacyStore.saveSnapshot(
            AppStateSnapshot(version: 999, controlLabel: "old", initialBalanceMinor: 1_000_000)
        )

        let result = AppStateMigration.migrateIfNeeded(
            shared: FileAppStateStore(directoryURL: sharedDirectory),
            legacy: legacyStore,
            markerURL: AppStateMigration.markerURL(containerURL: sharedDirectory),
            diagnostics: nil
        )

        guard case .failed = result else {
            Issue.record("Expected .failed, got \(result)")
            return
        }
        #expect(!FileManager.default.fileExists(
            atPath: sharedDirectory.appendingPathComponent("app-state.json").path
        ))
    }

    @Test func validSharedWinsOverDifferentLegacy() throws {
        let sharedDirectory = try makeTemporaryDirectory()
        let legacyDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: sharedDirectory)
            try? FileManager.default.removeItem(at: legacyDirectory)
        }
        let sharedSnapshot = makeSnapshot(
            controlLabel: "shared-label",
            expenses: [Expense(amountMinor: 10_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000))]
        )
        let legacySnapshot = makeSnapshot(
            controlLabel: "legacy-label",
            expenses: [Expense(amountMinor: 20_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000))]
        )
        let sharedStore = FileAppStateStore(directoryURL: sharedDirectory)
        try sharedStore.saveSnapshot(sharedSnapshot)
        let legacyStore = FileAppStateStore(directoryURL: legacyDirectory)
        try legacyStore.saveSnapshot(legacySnapshot)

        let result = AppStateMigration.migrateIfNeeded(
            shared: sharedStore,
            legacy: legacyStore,
            markerURL: AppStateMigration.markerURL(containerURL: sharedDirectory),
            diagnostics: nil
        )

        #expect(result == .alreadyUpToDate)
        guard case .snapshot(let sharedAfter) = sharedStore.loadSnapshot() else {
            Issue.record("Expected shared snapshot after migration")
            return
        }
        #expect(sharedAfter == sharedSnapshot)
        #expect(sharedAfter.controlLabel == "shared-label")
        guard case .snapshot(let legacyAfter) = legacyStore.loadSnapshot() else {
            Issue.record("Expected legacy snapshot to remain")
            return
        }
        #expect(legacyAfter == legacySnapshot)
        #expect(FileManager.default.fileExists(atPath: markerURL(in: sharedDirectory).path))
    }

    @Test func corruptedSharedFailsWithoutOverwrite() throws {
        let sharedDirectory = try makeTemporaryDirectory()
        let legacyDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: sharedDirectory)
            try? FileManager.default.removeItem(at: legacyDirectory)
        }
        let garbage = Data("broken".utf8)
        try garbage.write(to: sharedDirectory.appendingPathComponent("app-state.json"))
        let legacyStore = FileAppStateStore(directoryURL: legacyDirectory)
        try legacyStore.saveSnapshot(makeSnapshot(controlLabel: "legacy-label"))
        let diagnostics = FakeDiagnosticLogStore()

        let result = AppStateMigration.migrateIfNeeded(
            shared: FileAppStateStore(directoryURL: sharedDirectory),
            legacy: legacyStore,
            markerURL: AppStateMigration.markerURL(containerURL: sharedDirectory),
            diagnostics: diagnostics
        )

        guard case .failed = result else {
            Issue.record("Expected .failed, got \(result)")
            return
        }
        #expect(try Data(contentsOf: sharedDirectory.appendingPathComponent("app-state.json")) == garbage)
        #expect(!FileManager.default.fileExists(atPath: markerURL(in: sharedDirectory).path))
        #expect(diagnostics.entries.contains { $0.event == DiagnosticEvent.loadFailed })
    }

    @Test func markerWithoutSharedStateFailsWithoutResurrectingLegacy() throws {
        let sharedDirectory = try makeTemporaryDirectory()
        let legacyDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: sharedDirectory)
            try? FileManager.default.removeItem(at: legacyDirectory)
        }
        let legacySnapshot = makeSnapshot(controlLabel: "legacy-label", expenses: legacyExpenses())
        let legacyStore = FileAppStateStore(directoryURL: legacyDirectory)
        try legacyStore.saveSnapshot(legacySnapshot)
        try Data("marker".utf8).write(to: markerURL(in: sharedDirectory))

        let result = AppStateMigration.migrateIfNeeded(
            shared: FileAppStateStore(directoryURL: sharedDirectory),
            legacy: legacyStore,
            markerURL: AppStateMigration.markerURL(containerURL: sharedDirectory),
            diagnostics: nil
        )

        guard case .failed = result else {
            Issue.record("Expected .failed, got \(result)")
            return
        }
        #expect(!FileManager.default.fileExists(
            atPath: sharedDirectory.appendingPathComponent("app-state.json").path
        ))
        guard case .snapshot(let legacyAfter) = legacyStore.loadSnapshot() else {
            Issue.record("Expected legacy snapshot to remain")
            return
        }
        #expect(legacyAfter == legacySnapshot)
    }

    @Test func unavailableSharedDirectoryFails() throws {
        let legacyDirectory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: legacyDirectory) }
        let legacySnapshot = makeSnapshot(controlLabel: "legacy-label", expenses: legacyExpenses())
        let legacyStore = FileAppStateStore(directoryURL: legacyDirectory)
        try legacyStore.saveSnapshot(legacySnapshot)
        let diagnostics = FakeDiagnosticLogStore()

        let result = AppStateMigration.migrateIfNeeded(
            shared: FileAppStateStore(directoryURL: nil),
            legacy: legacyStore,
            markerURL: nil,
            diagnostics: diagnostics
        )

        guard case .failed(let error) = result,
              let storeError = error as? AppStateStoreError,
              case .missingDirectory = storeError else {
            Issue.record("Expected .failed(.missingDirectory) for unavailable shared directory")
            return
        }
        guard case .snapshot(let legacyAfter) = legacyStore.loadSnapshot() else {
            Issue.record("Expected legacy snapshot to remain")
            return
        }
        #expect(legacyAfter == legacySnapshot)
        #expect(diagnostics.entries.contains { $0.event == DiagnosticEvent.saveFailed })
    }

    @Test func migrationLogsSuccessAndFailureEvents() throws {
        let successDirectory = try makeTemporaryDirectory()
        let legacyDirectory = try makeTemporaryDirectory()
        let failureDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: successDirectory)
            try? FileManager.default.removeItem(at: legacyDirectory)
            try? FileManager.default.removeItem(at: failureDirectory)
        }
        let legacySnapshot = makeSnapshot(controlLabel: "log-label", expenses: legacyExpenses())
        let legacyStore = FileAppStateStore(directoryURL: legacyDirectory)
        try legacyStore.saveSnapshot(legacySnapshot)
        try Data("broken".utf8).write(to: failureDirectory.appendingPathComponent("app-state.json"))
        let diagnostics = FakeDiagnosticLogStore()

        let success = AppStateMigration.migrateIfNeeded(
            shared: FileAppStateStore(directoryURL: successDirectory),
            legacy: legacyStore,
            markerURL: AppStateMigration.markerURL(containerURL: successDirectory),
            diagnostics: diagnostics
        )
        #expect(success == .migrated)
        let migratedEntries = diagnostics.entries.filter { $0.event == DiagnosticEvent.appStateMigrated }
        #expect(migratedEntries.count == 1)
        #expect(migratedEntries.first?.resultText?.contains("log-label") == true)
        #expect(migratedEntries.first?.resultText?.contains("расходов: 2") == true)

        let failure = AppStateMigration.migrateIfNeeded(
            shared: FileAppStateStore(directoryURL: failureDirectory),
            legacy: legacyStore,
            markerURL: AppStateMigration.markerURL(containerURL: failureDirectory),
            diagnostics: diagnostics
        )
        guard case .failed = failure else {
            Issue.record("Expected .failed, got \(failure)")
            return
        }
        #expect(diagnostics.entries.contains { $0.event == DiagnosticEvent.loadFailed })
    }

    @Test func corruptedMarkerDoesNotBlockStateReads() throws {
        let sharedDirectory = try makeTemporaryDirectory()
        let legacyDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: sharedDirectory)
            try? FileManager.default.removeItem(at: legacyDirectory)
        }
        let sharedSnapshot = makeSnapshot(controlLabel: "shared-label")
        let sharedStore = FileAppStateStore(directoryURL: sharedDirectory)
        try sharedStore.saveSnapshot(sharedSnapshot)
        try Data("not json".utf8).write(to: markerURL(in: sharedDirectory))

        let withValidShared = AppStateMigration.migrateIfNeeded(
            shared: sharedStore,
            legacy: FileAppStateStore(directoryURL: legacyDirectory),
            markerURL: AppStateMigration.markerURL(containerURL: sharedDirectory),
            diagnostics: nil
        )
        #expect(withValidShared == .alreadyUpToDate)
        guard case .snapshot(let sharedAfter) = sharedStore.loadSnapshot() else {
            Issue.record("Expected shared snapshot to stay readable")
            return
        }
        #expect(sharedAfter == sharedSnapshot)

        let emptyDirectory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: emptyDirectory) }
        let legacyStore = FileAppStateStore(directoryURL: legacyDirectory)
        try legacyStore.saveSnapshot(makeSnapshot(controlLabel: "legacy-label"))
        try Data("not json".utf8).write(to: markerURL(in: emptyDirectory))

        let withEmptyShared = AppStateMigration.migrateIfNeeded(
            shared: FileAppStateStore(directoryURL: emptyDirectory),
            legacy: legacyStore,
            markerURL: AppStateMigration.markerURL(containerURL: emptyDirectory),
            diagnostics: nil
        )
        guard case .failed = withEmptyShared else {
            Issue.record("Expected .failed, got \(withEmptyShared)")
            return
        }
        #expect(!FileManager.default.fileExists(
            atPath: emptyDirectory.appendingPathComponent("app-state.json").path
        ))
    }

    @Test func migrationEventSurvivesSubsequentScreenAppend() throws {
        let sharedDirectory = try makeTemporaryDirectory()
        let legacyDirectory = try makeTemporaryDirectory()
        let logDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: sharedDirectory)
            try? FileManager.default.removeItem(at: legacyDirectory)
            try? FileManager.default.removeItem(at: logDirectory)
        }
        let legacyStore = FileAppStateStore(directoryURL: legacyDirectory)
        try legacyStore.saveSnapshot(
            makeSnapshot(controlLabel: "survivor-label", expenses: legacyExpenses())
        )
        let diagnostics = FileDiagnosticLogStore(directoryURL: logDirectory)
        let existing = DiagnosticEntry(
            timestamp: Date(timeIntervalSince1970: 1_700_000_000),
            source: .icon,
            event: DiagnosticEvent.appLaunch,
            resultText: "предшествующая запись"
        )
        try diagnostics.saveEntries([existing])

        let migration = AppStateMigration.migrateIfNeeded(
            shared: FileAppStateStore(directoryURL: sharedDirectory),
            legacy: legacyStore,
            markerURL: AppStateMigration.markerURL(containerURL: sharedDirectory),
            diagnostics: diagnostics
        )
        #expect(migration == .migrated)

        let screenEntries = DiagnosticEntryAppender.append(
            event: DiagnosticEvent.appLaunch,
            experimentId: nil,
            source: .icon,
            availability: "состояние загружено",
            resultText: "метка survivor-label",
            persisting: diagnostics
        )

        #expect(screenEntries.count == 3)
        #expect(screenEntries.contains { $0 == existing })
        #expect(screenEntries.contains { $0.event == DiagnosticEvent.appStateMigrated })
        #expect(screenEntries.last?.event == DiagnosticEvent.appLaunch)
        guard case .entries(let stored) = diagnostics.loadEntries() else {
            Issue.record("Expected stored entries after screen append")
            return
        }
        #expect(stored.count == 3)
        #expect(stored.contains { $0 == existing })
        #expect(stored.contains { $0.event == DiagnosticEvent.appStateMigrated })
        #expect(stored.last?.event == DiagnosticEvent.appLaunch)
    }
}

private final class FailingSharedPersisting: AppStatePersisting {
    func loadSnapshot() -> AppStateLoadResult {
        .empty
    }

    func saveSnapshot(_ snapshot: AppStateSnapshot) throws {
        throw AppStateStoreError.missingDirectory
    }

    func withLock<T>(_ body: () throws -> T) throws -> T { try body() }
}

private final class MismatchedReadBackPersisting: AppStatePersisting {
    private var didWrite = false
    private let replacement = AppStateSnapshot(controlLabel: "replacement", initialBalanceMinor: 1)

    func loadSnapshot() -> AppStateLoadResult {
        didWrite ? .snapshot(replacement) : .empty
    }

    func saveSnapshot(_ snapshot: AppStateSnapshot) throws {
        didWrite = true
    }

    func withLock<T>(_ body: () throws -> T) throws -> T { try body() }
}
