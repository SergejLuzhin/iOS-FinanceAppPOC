import AppIntents
import Foundation
import WidgetKit

struct KeypadEditIntent: AppIntent {
    static var title: LocalizedStringResource = "Изменить сумму в виджете"
    static var isDiscoverable: Bool { false }
    static var allowedExecutionTargets: IntentExecutionTargets { [.widgetKitExtension] }
    static var supportedModes: IntentModes { .background }

    @Parameter(title: "Клавиша") var key: String
    @Parameter(title: "Сеанс") var session: String

    init() {}

    init(key: String, draft: KeypadDraft) {
        self.key = key
        session = draft.session.uuidString
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let trace = KeypadTrace(.edit)
        do {
            let store = KeypadDraftStore(containerURL: WidgetSharedStorage.containerURL())
            try store.edit(key: key, session: session, trace: trace)
        } catch {
            trace.fail(error)
            WidgetCenter.shared.reloadTimelines(ofKind: WidgetKind.keypad)
            throw error
        }
        return .result()
    }
}
