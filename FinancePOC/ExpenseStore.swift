import Foundation

struct ExpenseStore {
    let initialBalanceMinor: Int
    private(set) var expenses: [Expense] = []

    init(initialBalanceMinor: Int = 1_000_000) {
        self.initialBalanceMinor = initialBalanceMinor
    }

    var balanceMinor: Int {
        initialBalanceMinor - expenses.reduce(0) { $0 + $1.amountMinor }
    }

    mutating func add(_ expense: Expense) {
        expenses.append(expense)
    }
}

struct ExpenseFormModel {
    var amountText = ""
    private var didSave = false

    var parsedAmountMinor: Int? {
        AmountParsing.parseMinor(from: amountText)
    }

    var canSave: Bool {
        guard !didSave else { return false }
        guard let amountMinor = parsedAmountMinor else { return false }
        return amountMinor > 0
    }

    mutating func save(into store: inout ExpenseStore) -> Expense? {
        guard canSave, let amountMinor = parsedAmountMinor else { return nil }
        let expense = Expense(amountMinor: amountMinor)
        store.add(expense)
        didSave = true
        return expense
    }
}