import Foundation
import Testing

@testable import FinancePOC

@MainActor
struct AppStateStoreLockTests {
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

    private func stateFileURL(in directoryURL: URL) -> URL {
        directoryURL.appendingPathComponent("app-state.json")
    }

    @Test func busyLockBlocksSecondInstanceWithoutWriting() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let first = FileAppStateStore(directoryURL: directoryURL)
        let second = FileAppStateStore(directoryURL: directoryURL)
        let diagnostics = FakeDiagnosticLogStore()

        _ = try first.withLock {
            do {
                _ = try second.withLock {}
                Issue.record("Expected busy error while lock is held")
            } catch let error as AppStateStoreError {
                guard case .busy = error else {
                    Issue.record("Expected busy, got \(error)")
                    return
                }
            }
            #expect(throws: AppStateStoreError.self) {
                _ = try SaveQuickExpenseIntent.saveExpense(
                    title: "конкуренция",
                    amountMinor: 10_000,
                    persisting: second,
                    diagnostics: diagnostics
                )
            }
            #expect(!FileManager.default.fileExists(atPath: stateFileURL(in: directoryURL).path))
        }

        let expense = try SaveQuickExpenseIntent.saveExpense(
            title: "после освобождения",
            amountMinor: 10_000,
            persisting: second,
            diagnostics: diagnostics
        )
        guard case .snapshot(let snapshot) = first.loadSnapshot() else {
            Issue.record("Expected snapshot after lock release")
            return
        }
        #expect(snapshot.expenses.count == 1)
        #expect(snapshot.expenses.first?.id == expense.id)
    }

    @Test func sequentialSavesFromTwoInstancesKeepBothExpenses() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let first = FileAppStateStore(directoryURL: directoryURL)
        let second = FileAppStateStore(directoryURL: directoryURL)
        let diagnostics = FakeDiagnosticLogStore()

        let a = try SaveQuickExpenseIntent.saveExpense(
            title: "кофе", amountMinor: 85_000, persisting: first, diagnostics: diagnostics
        )
        let b = try SaveQuickExpenseIntent.saveExpense(
            title: "такси", amountMinor: 30_000, persisting: second, diagnostics: diagnostics
        )

        guard case .snapshot(let snapshot) = first.loadSnapshot() else {
            Issue.record("Expected snapshot after sequential saves")
            return
        }
        #expect(snapshot.expenses.count == 2)
        #expect(Set(snapshot.expenses.map(\.id)) == Set([a.id, b.id]))
        #expect(ExpenseStore(snapshot: snapshot).balanceMinor == 1_000_000 - 115_000)
    }

    @Test func duplicateSaveWithSameIdCreatesSingleExpense() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let first = FileAppStateStore(directoryURL: directoryURL)
        let second = FileAppStateStore(directoryURL: directoryURL)
        let diagnostics = FakeDiagnosticLogStore()
        let id = UUID()
        try first.saveSnapshot(makeSnapshot(controlLabel: "seed-label"))

        let a = try SaveQuickExpenseIntent.saveExpense(
            id: id, title: "одинаковый ID", amountMinor: 85_000,
            persisting: first, diagnostics: diagnostics
        )
        let b = try SaveQuickExpenseIntent.saveExpense(
            id: id, title: "одинаковый ID", amountMinor: 85_000,
            persisting: second, diagnostics: diagnostics
        )

        #expect(a.id == b.id)
        guard case .snapshot(let snapshot) = first.loadSnapshot() else {
            Issue.record("Expected snapshot after duplicate save")
            return
        }
        #expect(snapshot.expenses.count == 1)
        #expect(snapshot.expenses.first?.id == id)

        #expect(throws: SaveQuickExpenseIntentError.self) {
            _ = try SaveQuickExpenseIntent.saveExpense(
                id: id, title: "конфликт суммы", amountMinor: 99_900,
                persisting: second, diagnostics: diagnostics
            )
        }
        guard case .snapshot(let afterConflict) = first.loadSnapshot() else {
            Issue.record("Expected snapshot after conflict")
            return
        }
        #expect(afterConflict.expenses.count == 1)
    }

    @Test func formSaveAppliesExpenseToDiskStateNotStaleMemory() throws {
        let directoryURL = try makeTemporaryDirectory()
        let emptyDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: directoryURL)
            try? FileManager.default.removeItem(at: emptyDirectory)
        }
        let diskStore = FileAppStateStore(directoryURL: directoryURL)
        let backgroundExpense = Expense(amountMinor: 50_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000))
        try diskStore.saveSnapshot(
            makeSnapshot(controlLabel: "disk-label", expenses: [backgroundExpense])
        )
        let expenseB = Expense(amountMinor: 1_250, createdAt: Date(timeIntervalSince1970: 1_700_000_060))

        let persisted = try AddExpensePersistence.persistNewExpense(
            expense: expenseB,
            persisting: diskStore
        )

        #expect(persisted.controlLabel == "disk-label")
        #expect(persisted.expenses.count == 2)
        #expect(persisted.balanceMinor == 1_000_000 - 50_000 - 1_250)
        guard case .snapshot(let onDisk) = diskStore.loadSnapshot() else {
            Issue.record("Expected snapshot after form save")
            return
        }
        #expect(onDisk.expenses.contains(backgroundExpense))
        #expect(onDisk.expenses.contains(expenseB))
        #expect(onDisk.expenses.count == 2)

        _ = try diskStore.withLock {
            #expect(throws: AppStateStoreError.self) {
                _ = try AddExpensePersistence.persistNewExpense(
                    expense: Expense(amountMinor: 1_000),
                    persisting: diskStore
                )
            }
        }
        guard case .snapshot(let afterBusy) = diskStore.loadSnapshot() else {
            Issue.record("Expected snapshot after busy attempt")
            return
        }
        #expect(afterBusy == onDisk)

        do {
            _ = try AddExpensePersistence.persistNewExpense(
                expense: Expense(amountMinor: 1_000),
                persisting: FileAppStateStore(directoryURL: emptyDirectory)
            )
            Issue.record("Expected unavailableState for empty disk store")
        } catch let error as AppStateStoreError {
            guard case .unavailableState = error else {
                Issue.record("Expected unavailableState, got \(error)")
                return
            }
        }
    }

    @Test func restoreConfirmedRespectsStateLock() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let holder = FileAppStateStore(directoryURL: directoryURL)
        let target = FileAppStateStore(directoryURL: directoryURL)
        let oldSnapshot = makeSnapshot(
            controlLabel: "old-label",
            expenses: [Expense(amountMinor: 10_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000))]
        )
        try holder.saveSnapshot(oldSnapshot)
        let incomingSnapshot = makeSnapshot(
            controlLabel: "incoming-label",
            expenses: [Expense(amountMinor: 20_000, createdAt: Date(timeIntervalSince1970: 1_700_000_060))]
        )
        let fileURL = directoryURL.appendingPathComponent("financepoc-backup-test.json")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(
            BackupFile(exportedAt: Date(timeIntervalSince1970: 1_700_100_000), snapshot: incomingSnapshot)
        ).write(to: fileURL)

        var outcome: BackupImportOutcome?
        let flow = BackupImportFlow(onFinish: { outcome = $0 })
        flow.filePicked([fileURL])
        guard case .previewed? = outcome else {
            Issue.record("Expected previewed outcome")
            return
        }

        _ = try holder.withLock {
            flow.restoreConfirmed(persisting: target)
            guard case .failed = outcome else {
                Issue.record("Expected failed outcome while lock is held")
                return
            }
            guard case .snapshot(let duringLock) = target.loadSnapshot() else {
                Issue.record("Expected snapshot during locked restore")
                return
            }
            #expect(duringLock == oldSnapshot)
        }

        flow.restoreConfirmed(persisting: target)
        guard case .restored(let restored)? = outcome else {
            Issue.record("Expected restored outcome after lock release")
            return
        }
        #expect(restored == incomingSnapshot)
        guard case .snapshot(let afterRestore) = target.loadSnapshot() else {
            Issue.record("Expected restored snapshot on disk")
            return
        }
        #expect(afterRestore == incomingSnapshot)
    }

    @Test func initializeMissingStateSeedsOnlyWhenEmptyUnderLock() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let stateStore = FileAppStateStore(directoryURL: directoryURL)
        let handler = KeypadHandler(
            drafts: KeypadDraftStore(containerURL: directoryURL),
            state: stateStore,
            diagnostics: FakeDiagnosticLogStore(),
            publisher: WidgetSnapshotPublisher(
                snapshotStore: WidgetSnapshotStore(containerURL: directoryURL),
                timelineReloading: FakeTimelineReloader()
            )
        )

        let fresh = try handler.initializeMissingState()
        #expect(!fresh.controlLabel.isEmpty)
        #expect(fresh.initialBalanceMinor == 1_000_000)
        #expect(fresh.expenses.isEmpty)

        #expect(throws: AppStateStoreError.self) {
            _ = try handler.initializeMissingState()
        }

        let holder = FileAppStateStore(directoryURL: directoryURL)
        _ = try holder.withLock {
            #expect(throws: AppStateStoreError.self) {
                _ = try handler.initializeMissingState()
            }
        }

        guard case .snapshot(let after) = stateStore.loadSnapshot() else {
            Issue.record("Expected seeded snapshot after lock tests")
            return
        }
        #expect(after == fresh.appStateSnapshot())
    }

    @Test func lockFileIsReusedAndNilDirectoryFails() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = FileAppStateStore(directoryURL: directoryURL)
        let lockURL = directoryURL.appendingPathComponent("app-state.lock")

        _ = try store.withLock {}
        #expect(FileManager.default.fileExists(atPath: lockURL.path))
        _ = try store.withLock {}
        #expect(FileManager.default.fileExists(atPath: lockURL.path))

        let nilStore = FileAppStateStore(directoryURL: nil)
        do {
            _ = try nilStore.withLock {}
            Issue.record("Expected missingDirectory for nil directory")
        } catch let error as AppStateStoreError {
            guard case .missingDirectory = error else {
                Issue.record("Expected missingDirectory, got \(error)")
                return
            }
        }
    }

    @Test func backupRoundTripWorksAfterMigration() throws {
        let sharedDirectory = try makeTemporaryDirectory()
        let legacyDirectory = try makeTemporaryDirectory()
        let exportDirectory = try makeTemporaryDirectory()
        let importDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: sharedDirectory)
            try? FileManager.default.removeItem(at: legacyDirectory)
            try? FileManager.default.removeItem(at: exportDirectory)
            try? FileManager.default.removeItem(at: importDirectory)
        }
        let expenses = [
            Expense(amountMinor: 85_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000)),
            Expense(amountMinor: 1_250, createdAt: Date(timeIntervalSince1970: 1_700_000_060)),
        ]
        let legacySnapshot = makeSnapshot(controlLabel: "round-trip-label", expenses: expenses)
        let legacyStore = FileAppStateStore(directoryURL: legacyDirectory)
        try legacyStore.saveSnapshot(legacySnapshot)

        let migration = AppStateMigration.migrateIfNeeded(
            shared: FileAppStateStore(directoryURL: sharedDirectory),
            legacy: legacyStore,
            markerURL: AppStateMigration.markerURL(containerURL: sharedDirectory),
            diagnostics: nil
        )
        #expect(migration == .migrated)

        let sharedStore = FileAppStateStore(directoryURL: sharedDirectory)
        let snapshot = try sharedStore.withLock {
            guard case .snapshot(let current) = sharedStore.loadSnapshot() else {
                throw AppStateStoreError.unavailableState
            }
            return current
        }
        let fileURL = try BackupFolderWriter().write(BackupFile(snapshot: snapshot), to: exportDirectory)
        #expect(fileURL.lastPathComponent.hasPrefix("financepoc-backup-"))
        let read = try BackupFileReader().readAndValidate(at: fileURL)
        #expect(read.formatVersion == BackupFile.currentFormatVersion)
        #expect(read.snapshot == snapshot)

        var outcome: BackupImportOutcome?
        let flow = BackupImportFlow(onFinish: { outcome = $0 })
        flow.filePicked([fileURL])
        flow.restoreConfirmed(persisting: FileAppStateStore(directoryURL: importDirectory))
        guard case .restored(let restored)? = outcome else {
            Issue.record("Expected restored outcome for migrated backup")
            return
        }
        #expect(restored == snapshot)
        guard case .snapshot(let imported) = FileAppStateStore(directoryURL: importDirectory).loadSnapshot() else {
            Issue.record("Expected imported snapshot on disk")
            return
        }
        #expect(imported == snapshot)
        #expect(imported.expenses.map(\.id) == expenses.map(\.id))
        #expect(ExpenseStore(snapshot: imported).balanceMinor == 1_000_000 - 85_000 - 1_250)
    }

    @Test func widgetSnapshotPublishesAfterSaveThroughMigratedStore() throws {
        let sharedDirectory = try makeTemporaryDirectory()
        let legacyDirectory = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: sharedDirectory)
            try? FileManager.default.removeItem(at: legacyDirectory)
        }
        let legacyStore = FileAppStateStore(directoryURL: legacyDirectory)
        try legacyStore.saveSnapshot(makeSnapshot(controlLabel: "widget-label"))

        let migration = AppStateMigration.migrateIfNeeded(
            shared: FileAppStateStore(directoryURL: sharedDirectory),
            legacy: legacyStore,
            markerURL: AppStateMigration.markerURL(containerURL: sharedDirectory),
            diagnostics: nil
        )
        #expect(migration == .migrated)

        let sharedStore = FileAppStateStore(directoryURL: sharedDirectory)
        let diagnostics = FakeDiagnosticLogStore()
        _ = try SaveQuickExpenseIntent.saveExpense(
            title: "виджет", amountMinor: 85_000, persisting: sharedStore, diagnostics: diagnostics
        )
        guard case .snapshot(let snapshot) = sharedStore.loadSnapshot() else {
            Issue.record("Expected snapshot after save through migrated store")
            return
        }
        let balance = ExpenseStore(snapshot: snapshot).balanceMinor
        #expect(balance == 1_000_000 - 85_000)

        let reloader = FakeTimelineReloader()
        let publisher = WidgetSnapshotPublisher(
            snapshotStore: WidgetSnapshotStore(containerURL: sharedDirectory),
            timelineReloading: reloader
        )
        let widgetSnapshot = try publisher.publish(balanceMinor: balance, sourceText: "тест") { _, _, _ in }

        #expect(widgetSnapshot.balanceMinor == balance)
        #expect(reloader.requestedKinds == [WidgetKind.test, WidgetKind.keypad])
        guard case .snapshot(let loaded) = WidgetSnapshotStore(containerURL: sharedDirectory).loadSnapshot() else {
            Issue.record("Expected widget snapshot on disk")
            return
        }
        #expect(loaded.balanceMinor == balance)
    }
}
