import AppIntents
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

struct SaveQuickExpenseIntent: AppIntent {
    static var title: LocalizedStringResource = "Сохранить быстрый расход"
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Название")
    var expenseTitle: String

    @Parameter(title: "Сумма", currencyCodes: ["RUB"])
    var amount: IntentCurrencyAmount

    @MainActor
    func perform() async throws -> some IntentResult {
        let documentDirectoryURL = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first
        let diagnostics = FileDiagnosticLogStore(directoryURL: documentDirectoryURL)
        guard let amountMinor = Self.minorUnits(from: amount) else {
            let reason = "код \(amount.currencyCode), значение \(amount.amount)"
            Self.appendDiagnostic(
                entry: DiagnosticEntry(
                    source: .unknown,
                    event: DiagnosticEvent.saveFailed,
                    availability: "фоновое сохранение не выполнено",
                    resultText: "некорректная сумма: \(reason)"
                ),
                diagnostics: diagnostics
            )
            throw SaveQuickExpenseIntentError.invalidAmount(reason)
        }
        let persisting = FileAppStateStore(directoryURL: documentDirectoryURL)
        _ = try Self.saveExpense(
            title: expenseTitle,
            amountMinor: amountMinor,
            persisting: persisting,
            diagnostics: diagnostics
        )
        Self.publishWidgetSnapshot(persisting: persisting, diagnostics: diagnostics)
        return .result()
    }

    static func publishWidgetSnapshot(
        persisting: any AppStatePersisting,
        diagnostics: any DiagnosticLogPersisting
    ) {
        guard case .snapshot(let snapshot) = persisting.loadSnapshot() else {
            appendDiagnostic(
                entry: DiagnosticEntry(
                    source: .unknown,
                    event: DiagnosticEvent.saveFailed,
                    availability: "публикация снимка не выполнена",
                    resultText: "состояние не перечитано после успешного сохранения"
                ),
                diagnostics: diagnostics
            )
            return
        }
        let publisher = WidgetSnapshotPublisher(
            snapshotStore: WidgetSnapshotStore(containerURL: WidgetSharedStorage.containerURL()),
            timelineReloading: WidgetCenterTimelineReloader()
        )
        _ = try? publisher.publish(
            balanceMinor: ExpenseStore(snapshot: snapshot).balanceMinor,
            sourceText: "фон (интент)"
        ) { event, availability, resultText in
            appendDiagnostic(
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

    static func minorUnits(from amount: IntentCurrencyAmount) -> Int? {
        minorUnits(from: amount.amount)
    }

    static func minorUnits(from decimal: Decimal) -> Int? {
        let description = (decimal * 100).description
        guard !description.contains("."), !description.contains("E") else { return nil }
        guard let minor = Int(description) else { return nil }
        return minor > 0 ? minor : nil
    }

    static func saveExpense(
        title: String,
        amountMinor: Int,
        persisting: any AppStatePersisting,
        diagnostics: any DiagnosticLogPersisting
    ) throws -> Expense {
        guard amountMinor > 0 else {
            throw SaveQuickExpenseIntentError.invalidAmount("значение \(amountMinor) коп.")
        }
        var store: ExpenseStore
        switch persisting.loadSnapshot() {
        case .empty:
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
        let expense = Expense(amountMinor: amountMinor)
        store.add(expense)
        try persisting.saveSnapshot(store.appStateSnapshot())
        let entry = DiagnosticEntry(
            source: .unknown,
            event: DiagnosticEvent.expenseSaved,
            availability: "сохранено в фоне",
            resultText: "id \(expense.id.uuidString), сумма \(expense.amountMinor) коп., название \(title)"
        )
        appendDiagnostic(entry: entry, diagnostics: diagnostics)
        return expense
    }

    private static func appendDiagnostic(
        entry: DiagnosticEntry,
        diagnostics: any DiagnosticLogPersisting
    ) {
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