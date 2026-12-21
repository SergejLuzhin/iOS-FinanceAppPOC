import AppIntents
import Foundation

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
        let containerURL = WidgetSharedStorage.containerURL()
        let persisting = FileAppStateStore(directoryURL: containerURL)
        let migrationResult = AppStateMigration.migrateIfNeeded(
            shared: persisting,
            legacy: FileAppStateStore(directoryURL: documentDirectoryURL),
            markerURL: AppStateMigration.markerURL(containerURL: containerURL),
            diagnostics: diagnostics
        )
        if case .failed(let error) = migrationResult {
            throw SaveQuickExpenseIntentError.stateUnavailable(String(describing: error))
        }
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
        try saveExpense(
            id: nil, title: title, amountMinor: amountMinor,
            persisting: persisting, diagnostics: diagnostics
        )
    }

    static func saveExpense(
        id: UUID?,
        title: String,
        amountMinor: Int,
        persisting: any AppStatePersisting,
        diagnostics: any DiagnosticLogPersisting
    ) throws -> Expense {
        try QuickExpenseSaving.saveExpense(
            id: id, title: title, amountMinor: amountMinor,
            persisting: persisting, diagnostics: diagnostics
        )
    }

    static func appendDiagnostic(
        entry: DiagnosticEntry,
        diagnostics: any DiagnosticLogPersisting
    ) {
        QuickExpenseSaving.appendDiagnostic(entry: entry, diagnostics: diagnostics)
    }
}
