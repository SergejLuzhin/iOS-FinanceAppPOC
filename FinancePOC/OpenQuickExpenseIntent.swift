import AppIntents

struct OpenQuickExpenseIntent: AppIntent {
    static var title: LocalizedStringResource = "Быстрый расход"
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        Self.requestOpen(router: .shared)
        return .result()
    }

    @MainActor
    static func requestOpen(router: QuickExpenseRouter) {
        router.openQuickExpense()
    }
}