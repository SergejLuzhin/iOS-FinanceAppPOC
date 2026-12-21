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
        try process(nil, trace: nil)
    }

    func handle(_ intent: KeypadIntent, trace: KeypadTrace? = nil) throws {
        trace?.detail = "\(intent.key) экран \(intent.session.prefix(8)) r\(intent.revision)"
        guard intent.key == "save" else {
            trace?.finish("старая клавиша")
            return
        }
        try process(intent, trace: trace)
    }

    private func process(_ intent: KeypadIntent?, trace: KeypadTrace?) throws {
        var publication: (session: UUID, balance: Int, recovering: Bool)?
        let result = try drafts.withLock {
            trace?.detail += " чтение"
            var draft: KeypadDraft
            do {
                draft = try drafts.read()
            } catch CocoaError.fileReadNoSuchFile where intent == nil {
                try drafts.write(KeypadDraft())
                return "создан черновик"
            }
            trace?.detail += " \(draft.marker)"
            if let intent, intent.session != draft.session.uuidString { return "старый сеанс" }
            if intent == nil && draft.phase == .editing { return "готов" }
            trace?.detail += " сверка"
            guard case .snapshot(let snapshot) = state.loadSnapshot() else {
                draft.message = "Данные недоступны"
                try drafts.write(draft)
                return draft.message
            }
            if draft.phase != .editing || snapshot.expenses.contains(where: { $0.id == draft.session }) {
                publication = try reconcile(draft, with: snapshot, recovering: true)
                return publication == nil ? "возврат к вводу" : "расход уже сохранён"
            }
            guard let intent else { return "без изменений" }
            guard let amount = AmountParsing.parseMinor(from: draft.text) else {
                draft.message = "Введите сумму больше нуля"
                try drafts.write(draft)
                return draft.message
            }
            guard draft.revision == intent.revision, draft.text == intent.displayed else {
                draft.message = "Проверьте сумму и подтвердите"
                try drafts.write(draft)
                return draft.message
            }
            draft.phase = .pending
            draft.message = "Проверьте сохранение"
            trace?.detail += " запись pending"
            try drafts.write(draft)
            trace?.detail += " расход"
            var writeError: Error?
            do {
                _ = try SaveQuickExpenseIntent.saveExpense(
                    id: draft.session, title: "Виджет 17Б", amountMinor: amount,
                    persisting: state, diagnostics: diagnostics
                )
            } catch {
                writeError = error
            }
            guard case .snapshot(let updated) = state.loadSnapshot() else {
                return "pending: база недоступна"
            }
            trace?.detail += " завершение"
            publication = try reconcile(draft, with: updated, recovering: writeError != nil)
            if publication == nil, let writeError {
                log(DiagnosticEvent.saveFailed, "Виджет 17Б", String(describing: writeError))
            }
            return publication == nil ? "не сохранено" : "сохранено"
        }
        if let publication {
            trace?.detail += " \(publication.session.uuidString.prefix(8)) r0 editing"
            try publish(publication.balance, session: publication.session, recovering: publication.recovering)
        }
        trace?.finish(result)
    }

    private func reconcile(
        _ draft: KeypadDraft, with snapshot: AppStateSnapshot, recovering: Bool
    ) throws -> (session: UUID, balance: Int, recovering: Bool)? {
        guard let saved = snapshot.expenses.first(where: { $0.id == draft.session }) else {
            var editable = draft
            editable.phase = .editing
            editable.revision += 1
            editable.message = draft.phase == .pending ? "Не сохранено. Подтвердите заново" : ""
            try drafts.write(editable)
            return nil
        }
        guard saved.amountMinor == AmountParsing.parseMinor(from: draft.text) else {
            log(DiagnosticEvent.saveFailed, "Виджет 17Б", "конфликт ID расхода")
            throw KeypadError.conflictingExpense
        }
        if recovering, draft.phase == .pending {
            SaveQuickExpenseIntent.recordSave(saved, title: "Виджет 17Б", diagnostics: diagnostics)
        }
        let next = KeypadDraft(message: "Расход сохранён")
        try drafts.write(next)
        return (next.session, ExpenseStore(snapshot: snapshot).balanceMinor, recovering)
    }

    private func publish(_ balance: Int, session: UUID, recovering: Bool) throws {
        if recovering, case .snapshot(let current) = publisher.snapshotStore.loadSnapshot(),
           current.balanceMinor == balance {
            return
        }
        do {
            try publisher.publish(balanceMinor: balance, sourceText: "Виджет 17Б", log: log)
        } catch {
            try drafts.withLock {
                var draft = try drafts.read()
                guard draft.session == session, draft.revision == 0 else { return }
                draft.message = "Сохранено, баланс не обновлён"
                try drafts.write(draft)
            }
        }
    }

    private func log(_ event: String, _ availability: String?, _ text: String?) {
        SaveQuickExpenseIntent.appendDiagnostic(
            entry: DiagnosticEntry(source: .unknown, event: event, availability: availability, resultText: text),
            diagnostics: diagnostics
        )
    }
}
