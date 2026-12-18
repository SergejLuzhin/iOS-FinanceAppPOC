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
}