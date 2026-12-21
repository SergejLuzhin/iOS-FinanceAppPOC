import Foundation

struct KeypadSaveRequest {
    let session: String
    let revision: Int
    let displayed: String
}

struct KeypadSaveFlow {
    let drafts: any KeypadDraftPersisting
    let state: any AppStatePersisting
    let diagnostics: (any DiagnosticLogPersisting)?
    let publisher: WidgetSnapshotPublisher

    func prepare(trace: KeypadTrace?) throws {
        try process(nil, trace: trace)
    }

    func save(
        key: String, session: String, revision: Int, displayed: String, trace: KeypadTrace?
    ) throws {
        trace?.detail = "\(key) экран \(session.prefix(8)) r\(revision)"
        guard key == "save" else {
            trace?.finish("старая клавиша")
            return
        }
        try process(
            KeypadSaveRequest(session: session, revision: revision, displayed: displayed),
            trace: trace
        )
    }

    private func process(_ request: KeypadSaveRequest?, trace: KeypadTrace?) throws {
        var publication: (session: UUID, balance: Int, recovering: Bool)?
        let result = try drafts.withLock {
            trace?.detail += " чтение"
            var draft: KeypadDraft
            do {
                draft = try drafts.read()
            } catch CocoaError.fileReadNoSuchFile where request == nil {
                try drafts.write(KeypadDraft())
                return "создан черновик"
            }
            trace?.detail += " \(draft.marker)"
            if let request, request.session != draft.session.uuidString { return "старый сеанс" }
            if request == nil && draft.phase == .editing { return "готов" }
            trace?.detail += " сверка"
            guard case .snapshot(let snapshot) = state.loadSnapshot() else {
                draft.message = "Данные недоступны"
                try drafts.write(draft)
                return draft.message
            }
            if draft.phase != .editing || snapshot.expenses.contains(where: { $0.id == draft.session }) {
                publication = try reconcile(draft, with: snapshot, recovering: true, trace: trace)
                return publication == nil ? "возврат к вводу" : "расход уже сохранён"
            }
            guard let request else { return "без изменений" }
            guard let amount = AmountParsing.parseMinor(from: draft.text) else {
                draft.message = "Введите сумму больше нуля"
                try drafts.write(draft)
                return draft.message
            }
            guard draft.revision == request.revision, draft.text == request.displayed else {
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
                _ = try QuickExpenseSaving.saveExpense(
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
            publication = try reconcile(draft, with: updated, recovering: writeError != nil, trace: trace)
            if publication == nil, let writeError {
                log(DiagnosticEvent.saveFailed, "Виджет 17Б", String(describing: writeError), trace: trace)
            }
            return publication == nil ? "не сохранено" : "сохранено"
        }
        if let publication {
            trace?.detail += " \(publication.session.uuidString.prefix(8)) r0 editing"
            try publish(
                publication.balance, session: publication.session,
                recovering: publication.recovering, trace: trace
            )
        }
        trace?.finish(result)
    }

    private func reconcile(
        _ draft: KeypadDraft, with snapshot: AppStateSnapshot, recovering: Bool, trace: KeypadTrace?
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
            log(DiagnosticEvent.saveFailed, "Виджет 17Б", "конфликт ID расхода", trace: trace)
            throw KeypadError.conflictingExpense
        }
        if recovering, draft.phase == .pending {
            QuickExpenseSaving.recordSave(saved, title: "Виджет 17Б", diagnostics: diagnostics)
        }
        let next = KeypadDraft(message: "Расход сохранён")
        try drafts.write(next)
        return (next.session, ExpenseStore(snapshot: snapshot).balanceMinor, recovering)
    }

    private func publish(
        _ balance: Int, session: UUID, recovering: Bool, trace: KeypadTrace?
    ) throws {
        if recovering, case .snapshot(let current) = publisher.snapshotStore.loadSnapshot(),
           current.balanceMinor == balance {
            return
        }
        do {
            try publisher.publish(balanceMinor: balance, sourceText: "Виджет 17Б") {
                event, availability, text in
                self.log(event, availability, text, trace: trace)
            }
        } catch {
            try drafts.withLock {
                var draft = try drafts.read()
                guard draft.session == session, draft.revision == 0 else { return }
                draft.message = "Сохранено, баланс не обновлён"
                try drafts.write(draft)
            }
        }
    }

    private func log(
        _ event: String, _ availability: String?, _ text: String?, trace: KeypadTrace?
    ) {
        if let diagnostics {
            QuickExpenseSaving.appendDiagnostic(
                entry: DiagnosticEntry(
                    source: .unknown, event: event, availability: availability, resultText: text
                ),
                diagnostics: diagnostics
            )
        } else {
            trace?.detail += " \(availability ?? event): \(text ?? "")"
        }
    }
}
