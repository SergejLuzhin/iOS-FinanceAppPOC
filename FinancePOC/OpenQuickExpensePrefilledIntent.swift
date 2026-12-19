import AppIntents

struct OpenQuickExpensePrefilledIntent: AppIntent {
    static var title: LocalizedStringResource = "Быстрый расход (форма)"
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Название")
    var expenseTitle: String

    @Parameter(title: "Сумма", currencyCodes: ["RUB"])
    var amount: IntentCurrencyAmount

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let amountMinor = SaveQuickExpenseIntent.minorUnits(from: amount) else {
            let reason = "код \(amount.currencyCode), значение \(amount.amount)"
            throw SaveQuickExpenseIntentError.invalidAmount(reason)
        }
        Self.requestOpen(
            router: .shared,
            prefill: QuickExpensePrefill(title: expenseTitle, amountMinor: amountMinor)
        )
        return .result()
    }

    @MainActor
    static func requestOpen(router: QuickExpenseRouter, prefill: QuickExpensePrefill) {
        router.openQuickExpense(prefill: prefill)
    }
}
