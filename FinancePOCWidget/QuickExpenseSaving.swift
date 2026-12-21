import Foundation

enum SaveQuickExpenseIntentError: Error, LocalizedError {
    case invalidAmount(String)
    case stateUnavailable(String)

    var errorDescription: String? {
        switch self {
        case .invalidAmount(let reason):
            return "Некорректная сумма расхода: \(reason)"
        case .stateUnavailable(let reason):
            return "Не удалось прочитать сохранённые данные: \(reason)"
        }
    }
}

enum QuickExpenseSaving {
    static func saveExpense(
        id: UUID?,
        title: String,
        amountMinor: Int,
        persisting: any AppStatePersisting,
        diagnostics: (any DiagnosticLogPersisting)? = nil
    ) throws -> Expense {
        guard amountMinor > 0 else {
            throw SaveQuickExpenseIntentError.invalidAmount("значение \(amountMinor) коп.")
        }
        return try persisting.withLock {
            var store: ExpenseStore
            switch persisting.loadSnapshot() {
            case .empty:
                guard id == nil else {
                    throw SaveQuickExpenseIntentError.stateUnavailable("нет исходного состояния")
                }
                store = ExpenseStore()
            case .snapshot(let snapshot):
                store = ExpenseStore(snapshot: snapshot)
            case .failedRead(let error):
                let reason = String(describing: error)
                appendDiagnostic(
                    entry: DiagnosticEntry(
                        source: .unknown,
                        event: DiagnosticEvent.saveFailed,
                        availability: "фоновое сохранение не выполнено",
                        resultText: reason
                    ),
                    diagnostics: diagnostics
                )
                throw SaveQuickExpenseIntentError.stateUnavailable(reason)
            }
            if let id, let existing = store.expenses.first(where: { $0.id == id }) {
                guard existing.amountMinor == amountMinor else {
                    throw SaveQuickExpenseIntentError.stateUnavailable("конфликт ID расхода")
                }
                return existing
            }
            var total = amountMinor
            for item in store.expenses {
                let (next, overflow) = total.addingReportingOverflow(item.amountMinor)
                guard !overflow, item.amountMinor > 0 else {
                    throw SaveQuickExpenseIntentError.invalidAmount("недопустимая сумма расходов")
                }
                total = next
            }
            let (balance, overflow) = store.initialBalanceMinor.subtractingReportingOverflow(total)
            guard !overflow, balance != Int.min else {
                throw SaveQuickExpenseIntentError.invalidAmount("переполнение баланса")
            }
            let expense = Expense(id: id ?? UUID(), amountMinor: amountMinor)
            store.add(expense)
            try persisting.saveSnapshot(store.appStateSnapshot())
            recordSave(expense, title: title, diagnostics: diagnostics)
            return expense
        }
    }

    static func recordSave(
        _ expense: Expense, title: String, diagnostics: (any DiagnosticLogPersisting)?
    ) {
        guard let diagnostics else { return }
        let prefix = "id \(expense.id.uuidString), "
        if case .entries(let entries) = diagnostics.loadEntries(),
           entries.contains(where: {
               $0.event == DiagnosticEvent.expenseSaved && $0.resultText?.hasPrefix(prefix) == true
           }) {
            return
        }
        let entry = DiagnosticEntry(
            source: .unknown,
            event: DiagnosticEvent.expenseSaved,
            availability: "сохранено в фоне",
            resultText: "\(prefix)сумма \(expense.amountMinor) коп., название \(title)"
        )
        appendDiagnostic(entry: entry, diagnostics: diagnostics)
    }

    static func appendDiagnostic(
        entry: DiagnosticEntry,
        diagnostics: (any DiagnosticLogPersisting)?
    ) {
        guard let diagnostics else { return }
        let existing: [DiagnosticEntry]
        switch diagnostics.loadEntries() {
        case .empty:
            existing = []
        case .entries(let entries):
            existing = entries
        case .failedRead:
            existing = []
        }
        let updated = Array((existing + [entry]).suffix(FileDiagnosticLogStore.retentionLimit))
        try? diagnostics.saveEntries(updated)
    }
}
