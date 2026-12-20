import AppIntents

struct OpenQuickExpenseWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Быстрый расход из виджета"
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        let markerStore = WidgetLaunchMarkerStore(containerURL: WidgetSharedStorage.containerURL())
        try? markerStore.writeMarker()
        return .result()
    }
}