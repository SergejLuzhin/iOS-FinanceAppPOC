import AppIntents
import Foundation
import Testing

@testable import FinancePOC

struct SaveQuickExpenseIntentContractTests {
    @Test func openAppWhenRunIsFalse() {
        #expect(SaveQuickExpenseIntent.openAppWhenRun == false)
    }

    @Test func titleIsExpected() {
        #expect(SaveQuickExpenseIntent.title == LocalizedStringResource("Сохранить быстрый расход"))
    }

    @Test func stateUnavailableErrorDescribesReason() {
        let error = SaveQuickExpenseIntentError.stateUnavailable("missingDirectory")
        #expect(error.errorDescription?.contains("missingDirectory") == true)
    }

    @Test func invalidAmountErrorDescribesReason() {
        let error = SaveQuickExpenseIntentError.invalidAmount("код RUB, значение 0")
        #expect(error.errorDescription?.contains("код RUB, значение 0") == true)
    }
}

struct SaveQuickExpenseAmountConversionTests {
    @Test func wholeRubleAmountConvertsToMinor() {
        let amount = IntentCurrencyAmount(amount: Decimal(string: "850")!, currencyCode: "RUB")
        #expect(SaveQuickExpenseIntent.minorUnits(from: amount) == 85_000)
    }

    @Test func decimalAmountConvertsToMinor() {
        let half = IntentCurrencyAmount(amount: Decimal(string: "850.50")!, currencyCode: "RUB")
        #expect(SaveQuickExpenseIntent.minorUnits(from: half) == 85_050)
        let kopecks = IntentCurrencyAmount(amount: Decimal(string: "12.5")!, currencyCode: "RUB")
        #expect(SaveQuickExpenseIntent.minorUnits(from: kopecks) == 1_250)
        let single = IntentCurrencyAmount(amount: Decimal(string: "0.01")!, currencyCode: "RUB")
        #expect(SaveQuickExpenseIntent.minorUnits(from: single) == 1)
    }

    @Test func invalidAmountsAreRejected() {
        let zero = IntentCurrencyAmount(amount: Decimal(string: "0")!, currencyCode: "RUB")
        #expect(SaveQuickExpenseIntent.minorUnits(from: zero) == nil)
        let negative = IntentCurrencyAmount(amount: Decimal(string: "-100")!, currencyCode: "RUB")
        #expect(SaveQuickExpenseIntent.minorUnits(from: negative) == nil)
        let tooPrecise = IntentCurrencyAmount(amount: Decimal(string: "8.555")!, currencyCode: "RUB")
        #expect(SaveQuickExpenseIntent.minorUnits(from: tooPrecise) == nil)
    }
}

struct SaveQuickExpenseIntentSaveTests {
    private func makeStores() -> (persisting: any AppStatePersisting, diagnostics: any DiagnosticLogPersisting, directoryURL: URL) {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        return (
            FileAppStateStore(directoryURL: directoryURL),
            FileDiagnosticLogStore(directoryURL: directoryURL),
            directoryURL
        )
    }

    @Test func saveCreatesSingleExpenseAndDiagnosticEntry() throws {
        let stores = makeStores()
        defer { try? FileManager.default.removeItem(at: stores.directoryURL) }
        let expense = try SaveQuickExpenseIntent.saveExpense(
            title: "кофе",
            amountMinor: 85_000,
            persisting: stores.persisting,
            diagnostics: stores.diagnostics
        )
        #expect(expense.amountMinor == 85_000)
        guard case .snapshot(let snapshot) = stores.persisting.loadSnapshot() else {
            Issue.record("ожидался сохранённый снимок")
            return
        }
        #expect(snapshot.expenses.count == 1)
        #expect(snapshot.expenses.first?.id == expense.id)
        #expect(ExpenseStore(snapshot: snapshot).balanceMinor == 1_000_000 - 85_000)
        guard case .entries(let entries) = stores.diagnostics.loadEntries() else {
            Issue.record("ожидался журнал с записями")
            return
        }
        #expect(entries.count == 1)
        #expect(entries.first?.event == DiagnosticEvent.expenseSaved)
        #expect(entries.first?.source == .unknown)
        #expect(entries.first?.resultText?.contains("кофе") == true)
    }

    @Test func repeatedSavesCreateDistinctExpenses() throws {
        let stores = makeStores()
        defer { try? FileManager.default.removeItem(at: stores.directoryURL) }
        let first = try SaveQuickExpenseIntent.saveExpense(
            title: "кофе",
            amountMinor: 85_000,
            persisting: stores.persisting,
            diagnostics: stores.diagnostics
        )
        let second = try SaveQuickExpenseIntent.saveExpense(
            title: "такси",
            amountMinor: 30_000,
            persisting: stores.persisting,
            diagnostics: stores.diagnostics
        )
        #expect(first.id != second.id)
        guard case .snapshot(let snapshot) = stores.persisting.loadSnapshot() else {
            Issue.record("ожидался сохранённый снимок")
            return
        }
        #expect(snapshot.expenses.count == 2)
        #expect(ExpenseStore(snapshot: snapshot).balanceMinor == 1_000_000 - 115_000)
        guard case .entries(let entries) = stores.diagnostics.loadEntries() else {
            Issue.record("ожидался журнал с записями")
            return
        }
        #expect(entries.count == 2)
        #expect(entries.allSatisfy { $0.event == DiagnosticEvent.expenseSaved })
    }

    @Test func missingSnapshotCreatesInitialStore() throws {
        let stores = makeStores()
        defer { try? FileManager.default.removeItem(at: stores.directoryURL) }
        _ = try SaveQuickExpenseIntent.saveExpense(
            title: "кофе",
            amountMinor: 85_000,
            persisting: stores.persisting,
            diagnostics: stores.diagnostics
        )
        guard case .snapshot(let snapshot) = stores.persisting.loadSnapshot() else {
            Issue.record("ожидался созданный снимок")
            return
        }
        #expect(!snapshot.controlLabel.isEmpty)
        #expect(snapshot.initialBalanceMinor == 1_000_000)
    }

    @Test func existingStoreKeepsControlLabelAndBalance() throws {
        let stores = makeStores()
        defer { try? FileManager.default.removeItem(at: stores.directoryURL) }
        try stores.persisting.saveSnapshot(
            AppStateSnapshot(controlLabel: "existing-label", initialBalanceMinor: 100_000)
        )
        _ = try SaveQuickExpenseIntent.saveExpense(
            title: "кофе",
            amountMinor: 85_000,
            persisting: stores.persisting,
            diagnostics: stores.diagnostics
        )
        guard case .snapshot(let snapshot) = stores.persisting.loadSnapshot() else {
            Issue.record("ожидался сохранённый снимок")
            return
        }
        #expect(snapshot.controlLabel == "existing-label")
        #expect(snapshot.initialBalanceMinor == 100_000)
        #expect(ExpenseStore(snapshot: snapshot).balanceMinor == 15_000)
    }

    @Test func corruptedSnapshotThrowsWithoutOverwriting() throws {
        let stores = makeStores()
        defer { try? FileManager.default.removeItem(at: stores.directoryURL) }
        try FileManager.default.createDirectory(at: stores.directoryURL, withIntermediateDirectories: true)
        let fileURL = stores.directoryURL.appendingPathComponent("app-state.json")
        try Data("broken".utf8).write(to: fileURL)
        #expect(throws: SaveQuickExpenseIntentError.self) {
            _ = try SaveQuickExpenseIntent.saveExpense(
                title: "кофе",
                amountMinor: 85_000,
                persisting: stores.persisting,
                diagnostics: stores.diagnostics
            )
        }
        let after = try Data(contentsOf: fileURL)
        #expect(after == Data("broken".utf8))
        guard case .entries(let entries) = stores.diagnostics.loadEntries() else {
            Issue.record("ожидался журнал с записями")
            return
        }
        #expect(entries.count == 1)
        #expect(entries.first?.event == DiagnosticEvent.saveFailed)
    }

    @Test func invalidAmountThrowsWithoutWritingAnything() {
        let stores = makeStores()
        defer { try? FileManager.default.removeItem(at: stores.directoryURL) }
        #expect(throws: SaveQuickExpenseIntentError.self) {
            _ = try SaveQuickExpenseIntent.saveExpense(
                title: "кофе",
                amountMinor: 0,
                persisting: stores.persisting,
                diagnostics: stores.diagnostics
            )
        }
        let stateFileURL = stores.directoryURL.appendingPathComponent("app-state.json")
        #expect(!FileManager.default.fileExists(atPath: stateFileURL.path))
        #expect(!FileManager.default.fileExists(atPath: stores.directoryURL.appendingPathComponent("diagnostics-log.json").path))
    }

    @Test func existingDiagnosticsArePreserved() throws {
        let stores = makeStores()
        defer { try? FileManager.default.removeItem(at: stores.directoryURL) }
        let existing = DiagnosticEntry(
            timestamp: Date(timeIntervalSince1970: 1_700_000_000),
            source: .icon,
            event: DiagnosticEvent.appLaunch,
            availability: "первый запуск"
        )
        try stores.diagnostics.saveEntries([existing])
        _ = try SaveQuickExpenseIntent.saveExpense(
            title: "кофе",
            amountMinor: 85_000,
            persisting: stores.persisting,
            diagnostics: stores.diagnostics
        )
        guard case .entries(let entries) = stores.diagnostics.loadEntries() else {
            Issue.record("ожидался журнал с записями")
            return
        }
        #expect(entries.count == 2)
        #expect(entries.first == existing)
        #expect(entries.last?.event == DiagnosticEvent.expenseSaved)
    }

    @Test func diagnosticsRespectRetentionLimit() throws {
        let stores = makeStores()
        defer { try? FileManager.default.removeItem(at: stores.directoryURL) }
        let seeded = (0..<FileDiagnosticLogStore.retentionLimit).map { index in
            DiagnosticEntry(
                timestamp: Date(timeIntervalSince1970: 1_700_000_000),
                source: .icon,
                event: "seed_\(index)"
            )
        }
        try stores.diagnostics.saveEntries(seeded)
        _ = try SaveQuickExpenseIntent.saveExpense(
            title: "кофе",
            amountMinor: 85_000,
            persisting: stores.persisting,
            diagnostics: stores.diagnostics
        )
        guard case .entries(let entries) = stores.diagnostics.loadEntries() else {
            Issue.record("ожидался журнал с записями")
            return
        }
        #expect(entries.count == FileDiagnosticLogStore.retentionLimit)
        #expect(entries.first == seeded[1])
        #expect(entries.last?.event == DiagnosticEvent.expenseSaved)
    }
}