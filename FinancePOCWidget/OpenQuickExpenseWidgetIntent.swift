import AppIntents
import Foundation

struct OpenQuickExpenseWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Быстрый расход из виджета"
    static var openAppWhenRun: Bool = true

    #if FINANCEPOC_APP
    @MainActor var router: QuickExpenseRouter?
    @MainActor var diagnostics: (any DiagnosticLogPersisting)?
    #endif

    @MainActor
    func perform() async throws -> some IntentResult {
        #if FINANCEPOC_APP
        WidgetLaunchHandling.handleButton(
            diagnostics: diagnostics ?? FileDiagnosticLogStore(
                directoryURL: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ),
            router: router ?? .shared
        )
        #else
        let markerStore = WidgetLaunchMarkerStore(containerURL: WidgetSharedStorage.containerURL())
        try? markerStore.writeMarker()
        #endif
        return .result()
    }
}
