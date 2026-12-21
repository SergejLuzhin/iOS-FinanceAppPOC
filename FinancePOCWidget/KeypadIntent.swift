import AppIntents
import Foundation
import WidgetKit

struct KeypadIntent: AppIntent {
    static var title: LocalizedStringResource = "Ввести расход в виджете"
    static var isDiscoverable: Bool { false }
    static var allowedExecutionTargets: IntentExecutionTargets { [.widgetKitExtension] }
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
        defer { WidgetCenterTimelineReloader().reloadTimelines(ofKind: WidgetKind.keypad) }
        do {
            let container = WidgetSharedStorage.containerURL()
            let flow = KeypadSaveFlow(
                drafts: KeypadDraftStore(containerURL: container),
                state: FileAppStateStore(directoryURL: container),
                diagnostics: nil,
                publisher: WidgetSnapshotPublisher(
                    snapshotStore: WidgetSnapshotStore(containerURL: container),
                    timelineReloading: WidgetCenterTimelineReloader()
                )
            )
            try flow.save(
                key: key, session: session, revision: revision, displayed: displayed, trace: trace
            )
        } catch {
            trace.fail(error)
            throw error
        }
        return .result()
    }
}
