import AppIntents
import Foundation

struct KeypadIntent: AppIntent {
    static var title: LocalizedStringResource = "Ввести расход в виджете"
    static var isDiscoverable: Bool { false }
    static var allowedExecutionTargets: IntentExecutionTargets { [.main] }
    static var supportedModes: IntentModes { .background }

    @Parameter(title: "Клавиша") var key: String
    @Parameter(title: "Сеанс") var session: String
    @Parameter(title: "Версия ввода") var revision: Int
    @Parameter(title: "На экране") var displayed: String

    init() {}

    init(key: String, draft: KeypadDraft) {
        self.key = key
        session = draft.session.uuidString
        revision = draft.revision
        displayed = draft.text.isEmpty ? "empty" : draft.text
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let trace = KeypadTrace(.save)
        do {
            try handleKey(trace: trace)
        } catch {
            trace.fail(error)
            throw error
        }
        return .result()
    }

    @MainActor
    private func handleKey(trace: KeypadTrace) throws {
        #if FINANCEPOC_APP
        defer { WidgetCenterTimelineReloader().reloadTimelines(ofKind: WidgetKind.keypad) }
        try KeypadHandler.live().handle(self, trace: trace)
        #else
        trace.detail = "неожиданный процесс расширения"
        throw KeypadError.unavailable
        #endif
    }
}
