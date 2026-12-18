import Testing
@testable import FinancePOC

struct ExpenseFormModelTests {
    @Test func saveRejectsEmptyText() {
        var store = ExpenseStore()
        var form = ExpenseFormModel()
        #expect(form.save(into: &store) == nil)
        #expect(store.expenses.isEmpty)
        #expect(!form.canSave)
    }

    @Test func saveRejectsZeroAndNegative() {
        var store = ExpenseStore()
        var form = ExpenseFormModel()
        form.amountText = "0"
        #expect(form.save(into: &store) == nil)
        form.amountText = "-5"
        #expect(form.save(into: &store) == nil)
        #expect(store.expenses.isEmpty)
    }

    @Test func saveCreatesSingleExpense() {
        var store = ExpenseStore()
        var form = ExpenseFormModel()
        form.amountText = "850"
        let saved = form.save(into: &store)
        #expect(saved != nil)
        #expect(store.expenses.count == 1)
        #expect(store.balanceMinor == 915_000)
    }

    @Test func secondSaveDoesNotDuplicate() {
        var store = ExpenseStore()
        var form = ExpenseFormModel()
        form.amountText = "850"
        #expect(form.save(into: &store) != nil)
        #expect(form.save(into: &store) == nil)
        #expect(store.expenses.count == 1)
        #expect(store.balanceMinor == 915_000)
    }

    @Test func failedSaveDoesNotBurnGuard() {
        var store = ExpenseStore()
        var form = ExpenseFormModel()
        #expect(form.save(into: &store) == nil)
        form.amountText = "100"
        #expect(form.save(into: &store) != nil)
        #expect(store.expenses.count == 1)
    }
}