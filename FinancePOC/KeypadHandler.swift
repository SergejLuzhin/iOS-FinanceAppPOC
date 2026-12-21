import Foundation

@MainActor
struct KeypadHandler {
    let drafts: any KeypadDraftPersisting
    let state: any AppStatePersisting
    let diagnostics: any DiagnosticLogPersisting
    let publisher: WidgetSnapshotPublisher

    static func live(state: (any AppStatePersisting)? = nil) -> KeypadHandler {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        let container = WidgetSharedStorage.containerURL()
        let resolvedState = state ?? FileAppStateStore(directoryURL: container)
        let diagnostics = FileDiagnosticLogStore(directoryURL: documents)
        _ = AppStateMigration.migrateIfNeeded(
            shared: resolvedState,
            legacy: FileAppStateStore(directoryURL: documents),
            markerURL: AppStateMigration.markerURL(containerURL: container),
            diagnostics: diagnostics
        )
        return KeypadHandler(
            drafts: KeypadDraftStore(containerURL: container),
            state: resolvedState,
            diagnostics: diagnostics,
            publisher: WidgetSnapshotPublisher(
                snapshotStore: WidgetSnapshotStore(containerURL: container),
                timelineReloading: WidgetCenterTimelineReloader()
            )
        )
    }

    func initializeMissingState() throws -> ExpenseStore {
        try drafts.withLock {
            do {
                let draft = try drafts.read()
                guard draft.phase == .editing else { throw KeypadError.unresolvedSave }
            } catch CocoaError.fileReadNoSuchFile {
            }
            return try state.withLock {
                guard case .empty = state.loadSnapshot() else { throw AppStateStoreError.invalidData }
                let fresh = ExpenseStore()
                try state.saveSnapshot(fresh.appStateSnapshot())
                return fresh
            }
        }
    }

    func prepare() throws {
        try flow.prepare(trace: nil)
    }

    func handle(_ intent: KeypadIntent, trace: KeypadTrace? = nil) throws {
        try flow.save(
            key: intent.key, session: intent.session,
            revision: intent.revision, displayed: intent.displayed, trace: trace
        )
    }

    private var flow: KeypadSaveFlow {
        KeypadSaveFlow(
            drafts: drafts, state: state, diagnostics: diagnostics, publisher: publisher
        )
    }
}
