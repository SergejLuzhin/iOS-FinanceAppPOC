import Foundation
import Testing
@testable import FinancePOC

struct ExpenseStoreTests {
    @Test func startsWithInitialBalance() {
        let store = ExpenseStore()
        #expect(store.balanceMinor == 1_000_000)
        #expect(store.expenses.isEmpty)
    }

    @Test func subtractsExpenseFromBalance() {
        var store = ExpenseStore()
        store.add(Expense(amountMinor: 85_000))
        #expect(store.balanceMinor == 915_000)
        #expect(store.expenses.count == 1)
    }

    @Test func accumulatesMultipleExpenses() {
        var store = ExpenseStore()
        store.add(Expense(amountMinor: 85_000))
        store.add(Expense(amountMinor: 1_250))
        #expect(store.balanceMinor == 913_750)
        #expect(store.expenses.count == 2)
    }

    @Test func assignsUniqueIDs() {
        var store = ExpenseStore()
        store.add(Expense(amountMinor: 10_000))
        store.add(Expense(amountMinor: 20_000))
        #expect(store.expenses[0].id != store.expenses[1].id)
    }

    @Test func recordsCreationTime() {
        let fixed = Date(timeIntervalSince1970: 1_700_000_000)
        let expense = Expense(amountMinor: 85_000, createdAt: fixed)
        #expect(expense.createdAt == fixed)
        #expect(expense.createdAt != Date.distantPast)
    }

    @Test func freshStoreHasUniqueControlLabel() {
        let store = ExpenseStore()
        #expect(UUID(uuidString: store.controlLabel) != nil)
        #expect(store.balanceMinor == 1_000_000)
    }

    @Test func restoresStoreFromSnapshot() {
        let label = UUID().uuidString
        let expenses = [
            Expense(id: UUID(), amountMinor: 85_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000)),
            Expense(id: UUID(), amountMinor: 1_250, createdAt: Date(timeIntervalSince1970: 1_700_000_060))
        ]
        let snapshot = AppStateSnapshot(
            controlLabel: label,
            initialBalanceMinor: 1_000_000,
            expenses: expenses
        )
        let store = ExpenseStore(snapshot: snapshot)
        #expect(store.controlLabel == label)
        #expect(store.expenses == expenses)
        #expect(store.balanceMinor == 913_750)
    }

    @Test func buildsSnapshotFromStore() {
        var store = ExpenseStore()
        store.add(Expense(amountMinor: 85_000))
        store.add(Expense(amountMinor: 1_250))
        let snapshot = store.appStateSnapshot()
        #expect(snapshot.version == AppStateSnapshot.currentVersion)
        #expect(snapshot.controlLabel == store.controlLabel)
        #expect(snapshot.initialBalanceMinor == store.initialBalanceMinor)
        #expect(snapshot.expenses == store.expenses)
    }

    @Test func roundTripsStoreThroughFileStorage() throws {
        let directoryURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        var store = ExpenseStore()
        store.add(Expense(amountMinor: 85_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000)))
        store.add(Expense(amountMinor: 1_250, createdAt: Date(timeIntervalSince1970: 1_700_000_060)))
        let persisting = FileAppStateStore(directoryURL: directoryURL)
        try persisting.saveSnapshot(store.appStateSnapshot())
        guard case .snapshot(let loaded) = persisting.loadSnapshot() else {
            Issue.record("Expected .snapshot after round-trip")
            return
        }
        let restored = ExpenseStore(snapshot: loaded)
        #expect(restored.controlLabel == store.controlLabel)
        #expect(restored.initialBalanceMinor == store.initialBalanceMinor)
        #expect(restored.expenses == store.expenses)
        #expect(restored.balanceMinor == store.balanceMinor)
    }
}