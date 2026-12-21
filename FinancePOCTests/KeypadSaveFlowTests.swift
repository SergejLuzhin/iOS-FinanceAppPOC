import Foundation
import Testing

@testable import FinancePOC

@MainActor
private final class SaveFlowFixture: AppStatePersisting, KeypadDraftPersisting {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let diagnostics = FakeDiagnosticLogStore()
    let reloader = FakeTimelineReloader()
    var draft = KeypadDraft()
    var snapshot = AppStateSnapshot(
        controlLabel: "demo", initialBalanceMinor: 1_000_000, expenses: [Expense(amountMinor: 100)]
    )
    var failRead = false
    var failSave = false
    var failCleanup = false
    var failPublish = false
    var failPending = false
    var stateReads = 0

    func makeFlow(extensionMode: Bool = false) -> KeypadSaveFlow {
        KeypadSaveFlow(
            drafts: self, state: self,
            diagnostics: extensionMode ? nil : diagnostics,
            publisher: WidgetSnapshotPublisher(
                snapshotStore: WidgetSnapshotStore(containerURL: failPublish ? nil : directory),
                timelineReloading: reloader
            )
        )
    }

    var savedEvents: [DiagnosticEntry] {
        diagnostics.entries.filter { $0.event == DiagnosticEvent.expenseSaved }
    }

    func loadSnapshot() -> AppStateLoadResult {
        stateReads += 1
        return failRead ? .failedRead(AppStateStoreError.invalidData) : .snapshot(snapshot)
    }

    func saveSnapshot(_ snapshot: AppStateSnapshot) throws {
        if failSave { throw AppStateStoreError.missingDirectory }
        self.snapshot = snapshot
    }

    func withLock<T>(_ body: () throws -> T) throws -> T { try body() }

    func read() -> KeypadDraft { draft }

    func write(_ draft: KeypadDraft) throws {
        if failPending && draft.phase == .pending { throw KeypadError.unavailable }
        if failCleanup && draft.session != self.draft.session { throw KeypadError.unavailable }
        self.draft = draft
    }

    func press(_ key: String, from screen: KeypadDraft? = nil) throws {
        let visible = screen ?? draft
        if key == "save" {
            try makeFlow().save(
                key: key, session: visible.session.uuidString, revision: visible.revision,
                displayed: visible.text.isEmpty ? "empty" : visible.text, trace: nil
            )
        } else {
            try edit(key: key, session: visible.session.uuidString)
        }
    }
}

@MainActor
struct KeypadSaveFlowTests {
    private func makeDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makePublisher(directory: URL) -> WidgetSnapshotPublisher {
        WidgetSnapshotPublisher(
            snapshotStore: WidgetSnapshotStore(containerURL: directory),
            timelineReloading: FakeTimelineReloader()
        )
    }

    @Test(arguments: ["850", "12,50", "12,5", "0,01", "11"])
    func sequencesAndPrecisionCommitExactAmounts(_ text: String) throws {
        let fixture = SaveFlowFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let initial = fixture.snapshot
        let screen = fixture.draft
        for key in text { try fixture.press(String(key)) }
        #expect(fixture.draft.text == text)
        #expect(fixture.snapshot == initial)
        #expect(fixture.reloader.requestedKinds.isEmpty)
        try fixture.press("save")
        let amount = try #require(["850": 85_000, "12,50": 1_250, "12,5": 1_250, "0,01": 1, "11": 1_100][text])
        #expect(fixture.snapshot.controlLabel == initial.controlLabel)
        #expect(fixture.snapshot.expenses.count == 2)
        #expect(fixture.snapshot.expenses.first == initial.expenses.first)
        #expect(fixture.snapshot.expenses.last?.id == screen.session)
        #expect(fixture.snapshot.expenses.last?.amountMinor == amount)
        #expect(ExpenseStore(snapshot: fixture.snapshot).balanceMinor == 999_900 - amount)
        #expect(fixture.savedEvents.count == 1)
        #expect(fixture.draft.text.isEmpty)
        #expect(fixture.draft.session != screen.session)
        #expect(fixture.reloader.requestedKinds == [WidgetKind.test, WidgetKind.keypad])
    }

    @Test func correctionsAndDraftKeyLimitsCommitCorrectedValues() throws {
        let fixture = SaveFlowFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        for key in "859" { try fixture.press(String(key)) }
        try fixture.press("delete")
        #expect(fixture.draft.text == "85")
        try fixture.press("save")
        #expect(fixture.snapshot.expenses.last?.amountMinor == 8_500)
        for key in "12,59" { try fixture.press(String(key)) }
        try fixture.press("delete")
        #expect(fixture.draft.text == "12,5")
        try fixture.press("save")
        #expect(fixture.snapshot.expenses.count == 3)
        #expect(fixture.snapshot.expenses.last?.amountMinor == 1_250)

        var draft = KeypadDraft()
        draft.edit(",")
        draft.edit(",")
        #expect(draft.text == "0,")
        draft.edit("0")
        draft.edit("1")
        draft.edit("9")
        #expect(draft.text == "0,01")
        #expect(!draft.message.isEmpty)
        draft = KeypadDraft(text: "123456789")
        draft.edit("0")
        #expect(draft.text == "123456789")
        draft = KeypadDraft(text: "0")
        draft.edit("5")
        #expect(draft.text == "5")
        draft = KeypadDraft()
        draft.edit("delete")
        #expect(draft.text.isEmpty)
    }

    @Test func invalidAmountsNeverCommit() throws {
        let fixture = SaveFlowFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let initial = fixture.snapshot
        for text in ["", "0", "0,00", "12,"] {
            fixture.draft = KeypadDraft(text: text)
            try fixture.press("save")
            #expect(fixture.draft.text == text)
            #expect(fixture.draft.message == "Введите сумму больше нуля")
            #expect(fixture.draft.phase == .editing)
        }
        #expect(fixture.snapshot == initial)
        #expect(fixture.savedEvents.isEmpty)
        #expect(fixture.reloader.requestedKinds.isEmpty)
    }

    @Test func cancelStartsFreshSessionAndIgnoresOldButtons() throws {
        let fixture = SaveFlowFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let initial = fixture.snapshot
        for key in "85" { try fixture.press(String(key)) }
        let old = fixture.draft
        try fixture.edit(key: "cancel", session: old.session.uuidString)
        #expect(fixture.draft.session != old.session)
        #expect(fixture.draft.text.isEmpty)
        try fixture.edit(key: "8", session: old.session.uuidString)
        #expect(fixture.draft.text.isEmpty)
        try fixture.press("save", from: old)
        #expect(fixture.snapshot == initial)
        #expect(fixture.savedEvents.isEmpty)
        #expect(fixture.reloader.requestedKinds.isEmpty)
    }

    @Test func doubleSaveFromOneRenderCommitsOnce() throws {
        let fixture = SaveFlowFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        for key in "850" { try fixture.press(String(key)) }
        let ready = fixture.draft
        try fixture.press("save")
        try fixture.press("save", from: ready)
        #expect(fixture.snapshot.expenses.count == 2)
        #expect(fixture.snapshot.expenses.last?.id == ready.session)
        #expect(fixture.snapshot.expenses.last?.amountMinor == 85_000)
        #expect(fixture.savedEvents.count == 1)
        #expect(fixture.savedEvents.first?.resultText?.contains(ready.session.uuidString) == true)
        #expect(fixture.reloader.requestedKinds == [WidgetKind.test, WidgetKind.keypad])
        #expect(fixture.draft.text.isEmpty)
        #expect(fixture.draft.session != ready.session)
    }

    @Test func repeatedSavingNewSessionsCreatesDistinctExpenses() throws {
        let fixture = SaveFlowFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        try fixture.press("8")
        try fixture.press("save")
        let firstID = try #require(fixture.snapshot.expenses.last?.id)
        try fixture.press("5")
        try fixture.press("save")
        #expect(fixture.snapshot.expenses.count == 3)
        #expect(fixture.snapshot.expenses.last?.id != firstID)
        #expect(fixture.snapshot.expenses.last?.amountMinor == 500)
        #expect(fixture.savedEvents.count == 2)
    }

    @Test func conflictingSessionIDCannotOverwriteExistingExpense() throws {
        let fixture = SaveFlowFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let existingID = fixture.snapshot.expenses[0].id
        fixture.draft = KeypadDraft(session: existingID, text: "2")
        #expect(throws: KeypadError.self) { try fixture.press("save") }
        #expect(fixture.draft.phase == .editing)
        #expect(fixture.snapshot.expenses.count == 1)
        #expect(fixture.snapshot.expenses[0].amountMinor == 100)
        #expect(fixture.savedEvents.isEmpty)
        #expect(fixture.reloader.requestedKinds.isEmpty)
        #expect(fixture.diagnostics.entries.contains { $0.event == DiagnosticEvent.saveFailed })
    }

    @Test func overflowAndEmptyBalanceAreRejected() throws {
        let fixture = SaveFlowFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        fixture.snapshot.expenses = [Expense(amountMinor: Int.max)]
        try fixture.press("2")
        try fixture.press("save")
        #expect(fixture.snapshot.expenses.count == 1)
        #expect(fixture.draft.message == "Не сохранено. Подтвердите заново")
        fixture.snapshot = AppStateSnapshot(controlLabel: "demo", initialBalanceMinor: Int.min)
        fixture.draft = KeypadDraft()
        try fixture.press("1")
        try fixture.press("save")
        #expect(fixture.snapshot.expenses.isEmpty)
        #expect(fixture.savedEvents.isEmpty)
        #expect(fixture.draft.message == "Не сохранено. Подтвердите заново")
    }

    @Test func missingStateFileCannotCreateEmptyDatabase() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let drafts = KeypadDraftStore(containerURL: directory)
        let state = FileAppStateStore(directoryURL: directory)
        let flow = KeypadSaveFlow(
            drafts: drafts, state: state, diagnostics: nil, publisher: makePublisher(directory: directory)
        )
        let draft = KeypadDraft(text: "8")
        try drafts.withLock { try drafts.write(draft) }
        try flow.save(
            key: "save", session: draft.session.uuidString, revision: draft.revision,
            displayed: "8", trace: nil
        )
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("app-state.json").path))
        #expect(try drafts.read().message == "Данные недоступны")
        #expect(try drafts.read().phase == .editing)
        guard case .empty = state.loadSnapshot() else {
            Issue.record("Создана пустая база из расширения")
            return
        }
        #expect(throws: SaveQuickExpenseIntentError.self) {
            _ = try QuickExpenseSaving.saveExpense(
                id: draft.session, title: "Виджет 17Б", amountMinor: 800, persisting: state,
                diagnostics: nil
            )
        }
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("app-state.json").path))
    }

    @Test func unreadableStateBlocksSavingWithMessage() throws {
        let fixture = SaveFlowFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        try fixture.press("8")
        fixture.failRead = true
        try fixture.press("save")
        #expect(fixture.draft.message == "Данные недоступны")
        #expect(fixture.draft.phase == .editing)
        #expect(fixture.savedEvents.isEmpty)
        #expect(fixture.reloader.requestedKinds.isEmpty)
    }

    @Test func corruptedDraftFailsClosedWithoutTouchingState() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let drafts = KeypadDraftStore(containerURL: directory)
        let state = FileAppStateStore(directoryURL: directory)
        let flow = KeypadSaveFlow(
            drafts: drafts, state: state, diagnostics: nil, publisher: makePublisher(directory: directory)
        )
        let file = directory.appendingPathComponent("keypad-draft.json")
        try Data([0]).write(to: file)
        #expect(throws: DecodingError.self) { try flow.prepare(trace: nil) }
        let invalid = try JSONEncoder().encode(KeypadDraft(text: "-50"))
        try invalid.write(to: file)
        #expect(throws: KeypadError.self) {
            try flow.save(
                key: "save", session: UUID().uuidString, revision: 0, displayed: "-50", trace: nil
            )
        }
        #expect(try Data(contentsOf: file) == invalid)
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("app-state.json").path))
    }

    @Test func unavailableContainerRefusesEverything() throws {
        let flow = KeypadSaveFlow(
            drafts: KeypadDraftStore(containerURL: nil),
            state: FileAppStateStore(directoryURL: nil),
            diagnostics: nil,
            publisher: WidgetSnapshotPublisher(
                snapshotStore: WidgetSnapshotStore(containerURL: nil),
                timelineReloading: FakeTimelineReloader()
            )
        )
        #expect(throws: KeypadError.self) { try flow.prepare(trace: nil) }
        #expect(throws: KeypadError.self) {
            try flow.save(
                key: "save", session: UUID().uuidString, revision: 0, displayed: "8", trace: nil
            )
        }
    }

    @Test func failedStateWriteReturnsToEditingWithInputPreserved() throws {
        let fixture = SaveFlowFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let initial = fixture.snapshot
        try fixture.press("1")
        let ready = fixture.draft
        fixture.failSave = true
        try fixture.press("save")
        #expect(fixture.snapshot == initial)
        #expect(fixture.savedEvents.isEmpty)
        #expect(fixture.draft.text == "1")
        #expect(fixture.draft.phase == .editing)
        #expect(fixture.draft.message == "Не сохранено. Подтвердите заново")
        #expect(fixture.draft.revision == ready.revision + 1)
        #expect(fixture.reloader.requestedKinds.isEmpty)
        fixture.failSave = false
        try fixture.press("save")
        #expect(fixture.snapshot.expenses.count == 2)
        #expect(fixture.snapshot.expenses.last?.id == ready.session)
        #expect(fixture.savedEvents.count == 1)
    }

    @Test func failedPendingMarkerWriteLeavesScreenAndStateConsistent() throws {
        let fixture = SaveFlowFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let initial = fixture.snapshot
        try fixture.press("8")
        let screen = fixture.draft
        fixture.failPending = true
        #expect(throws: KeypadError.self) { try fixture.press("save") }
        #expect(fixture.draft == screen)
        #expect(fixture.snapshot == initial)
        #expect(fixture.savedEvents.isEmpty)
        fixture.failPending = false
        try fixture.press("save")
        #expect(fixture.snapshot.expenses.count == 2)
    }

    @Test func failedCleanupKeepsPendingUntilPreparationReconciles() throws {
        let fixture = SaveFlowFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        try fixture.press("8")
        let ready = fixture.draft
        fixture.failCleanup = true
        #expect(throws: KeypadError.self) { try fixture.press("save") }
        fixture.failCleanup = false
        #expect(fixture.draft.phase == .pending)
        #expect(fixture.draft.text == "8")
        #expect(fixture.snapshot.expenses.count == 2)
        try fixture.makeFlow().prepare(trace: nil)
        #expect(fixture.draft.phase == .editing)
        #expect(fixture.draft.text.isEmpty)
        #expect(fixture.savedEvents.count == 1)
        #expect(fixture.savedEvents.first?.resultText?.contains(ready.session.uuidString) == true)
        try fixture.press("save", from: ready)
        #expect(fixture.snapshot.expenses.count == 2)
        #expect(fixture.savedEvents.count == 1)
        #expect(fixture.reloader.requestedKinds == [WidgetKind.test, WidgetKind.keypad])
    }

    @Test func publishFailureKeepsSavedExpenseAndDoesNotDuplicate() throws {
        let fixture = SaveFlowFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        try fixture.press("1")
        let ready = fixture.draft
        fixture.failPublish = true
        try fixture.press("save")
        #expect(fixture.savedEvents.count == 1)
        #expect(fixture.snapshot.expenses.count == 2)
        #expect(fixture.snapshot.expenses.last?.id == ready.session)
        #expect(fixture.draft.message == "Сохранено, баланс не обновлён")
        #expect(fixture.draft.text.isEmpty)
        #expect(fixture.reloader.requestedKinds.isEmpty)
        fixture.failPublish = false
        try fixture.press("8")
        try fixture.press("save")
        #expect(fixture.snapshot.expenses.count == 3)
        #expect(fixture.snapshot.expenses.filter { $0.id == ready.session }.count == 1)
        #expect(fixture.savedEvents.count == 2)
    }

    @Test func successfulSavePublishesSingleSnapshotForBothWidgets() throws {
        let fixture = SaveFlowFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        for key in "850" { try fixture.press(String(key)) }
        try fixture.press("save")
        guard case .snapshot(let published) = fixture.makeFlow().publisher.snapshotStore.loadSnapshot()
        else {
            Issue.record("Снимок не опубликован")
            return
        }
        #expect(published.changeNumber == 1)
        #expect(published.balanceMinor == 999_900 - 85_000)
        #expect(fixture.reloader.requestedKinds == [WidgetKind.test, WidgetKind.keypad])
        #expect(fixture.diagnostics.entries.contains { $0.event == DiagnosticEvent.widgetSnapshotSaved })
        #expect(
            fixture.diagnostics.entries.contains { $0.event == DiagnosticEvent.widgetTimelineReloadRequested }
        )
    }

    @Test func widgetSaveSurvivesFollowingAppAndCommandSaves() throws {
        try crossWriterOrder(widgetFirst: true)
        try crossWriterOrder(widgetFirst: false)
    }

    private func crossWriterOrder(widgetFirst: Bool) throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let state = FileAppStateStore(directoryURL: directory)
        try state.saveSnapshot(AppStateSnapshot(controlLabel: "demo", initialBalanceMinor: 1_000_000))
        let drafts = KeypadDraftStore(containerURL: directory)
        let flow = KeypadSaveFlow(
            drafts: drafts, state: state, diagnostics: nil, publisher: makePublisher(directory: directory)
        )
        let formExpense = Expense(amountMinor: 700)
        var widgetExpense: Expense?
        if widgetFirst {
            widgetExpense = try saveFromWidget(drafts: drafts, flow: flow, key: "5")
            _ = try AddExpensePersistence.persistNewExpense(expense: formExpense, persisting: state)
            _ = try SaveQuickExpenseIntent.saveExpense(
                title: "команда", amountMinor: 300, persisting: state, diagnostics: FakeDiagnosticLogStore()
            )
        } else {
            _ = try AddExpensePersistence.persistNewExpense(expense: formExpense, persisting: state)
            _ = try SaveQuickExpenseIntent.saveExpense(
                title: "команда", amountMinor: 300, persisting: state, diagnostics: FakeDiagnosticLogStore()
            )
            widgetExpense = try saveFromWidget(drafts: drafts, flow: flow, key: "8")
        }
        guard case .snapshot(let final) = state.loadSnapshot() else {
            Issue.record("Состояние не прочитано после перекрёстных записей")
            return
        }
        let widgetID = try #require(widgetExpense?.id)
        #expect(final.expenses.count == 3)
        #expect(final.expenses.contains { $0.id == formExpense.id })
        #expect(final.expenses.contains { $0.id == widgetID })
        #expect(final.expenses.first { $0.id == widgetID }?.amountMinor == (widgetFirst ? 500 : 800))
        #expect(ExpenseStore(snapshot: final).balanceMinor == 1_000_000 - 700 - 300 - (widgetFirst ? 500 : 800))
    }

    private func saveFromWidget(
        drafts: KeypadDraftStore, flow: KeypadSaveFlow, key: String
    ) throws -> Expense? {
        try flow.prepare(trace: nil)
        let created = try drafts.read()
        try drafts.edit(key: key, session: created.session.uuidString)
        let ready = try drafts.read()
        try flow.save(
            key: "save", session: ready.session.uuidString, revision: ready.revision,
            displayed: key, trace: nil
        )
        guard case .snapshot(let snapshot) = FileAppStateStore(
            directoryURL: drafts.containerURL
        ).loadSnapshot() else { return nil }
        return snapshot.expenses.first { $0.id == ready.session }
    }

    @Test func prepareCoversCreationEditingAndReconciliation() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let drafts = KeypadDraftStore(containerURL: directory)
        let state = FileAppStateStore(directoryURL: directory)
        let diagnostics = FakeDiagnosticLogStore()
        let flow = KeypadSaveFlow(
            drafts: drafts, state: state, diagnostics: diagnostics,
            publisher: makePublisher(directory: directory)
        )
        try flow.prepare(trace: nil)
        let created = try drafts.read()
        #expect(created.phase == .editing)
        try flow.prepare(trace: nil)
        #expect(try drafts.read() == created)
        try state.saveSnapshot(
            AppStateSnapshot(
                controlLabel: "demo", initialBalanceMinor: 1_000_000,
                expenses: [Expense(id: created.session, amountMinor: 800)]
            )
        )
        try drafts.withLock {
            var pending = created
            pending.phase = .pending
            pending.text = "8"
            try drafts.write(pending)
        }
        try flow.prepare(trace: nil)
        let finalized = try drafts.read()
        #expect(finalized.phase == .editing)
        #expect(finalized.text.isEmpty)
        #expect(finalized.session != created.session)
        #expect(diagnostics.entries.filter { $0.event == DiagnosticEvent.expenseSaved }.count == 1)
        try drafts.withLock {
            var pending = finalized
            pending.phase = .pending
            pending.text = "8"
            try drafts.write(pending)
        }
        try flow.prepare(trace: nil)
        let returned = try drafts.read()
        #expect(returned.phase == .editing)
        #expect(returned.revision == finalized.revision + 1)
        #expect(returned.message == "Не сохранено. Подтвердите заново")
    }

    @Test func nonSaveKeysAreRejectedWithoutStateReads() throws {
        let fixture = SaveFlowFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let screen = fixture.draft
        for key in ["8", "delete", "cancel", ""] {
            try fixture.makeFlow().save(
                key: key, session: screen.session.uuidString, revision: screen.revision,
                displayed: screen.text.isEmpty ? "empty" : screen.text, trace: nil
            )
        }
        #expect(fixture.stateReads == 0)
        #expect(fixture.draft == screen)
        #expect(fixture.snapshot.expenses.count == 1)
        #expect(fixture.savedEvents.isEmpty)
    }

    @Test func traceRecordsEntryResultsAndFailures() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let drafts = KeypadDraftStore(containerURL: directory)
        let state = FileAppStateStore(directoryURL: directory)
        try state.saveSnapshot(AppStateSnapshot(controlLabel: "demo", initialBalanceMinor: 1_000_000))
        let flow = KeypadSaveFlow(
            drafts: drafts, state: state, diagnostics: nil, publisher: makePublisher(directory: directory)
        )
        try flow.prepare(trace: nil)
        let created = try drafts.read()
        try drafts.edit(key: "8", session: created.session.uuidString)
        let ready = try drafts.read()
        try flow.save(
            key: "save", session: ready.session.uuidString, revision: ready.revision,
            displayed: "8", trace: KeypadTrace(.save, container: directory)
        )
        #expect(KeypadTrace.latest(in: directory).contains("вход"))
        #expect(KeypadTrace.latest(in: directory).contains("сохранено"))
        try flow.save(
            key: "save", session: UUID().uuidString, revision: 0, displayed: "8",
            trace: KeypadTrace(.save, container: directory)
        )
        #expect(KeypadTrace.latest(in: directory).contains("старый сеанс"))
        try flow.save(
            key: "8", session: ready.session.uuidString, revision: ready.revision, displayed: "8",
            trace: KeypadTrace(.save, container: directory)
        )
        #expect(KeypadTrace.latest(in: directory).contains("старая клавиша"))

        let fixture = SaveFlowFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        try FileManager.default.createDirectory(at: fixture.directory, withIntermediateDirectories: true)
        try fixture.press("8")
        let screen = fixture.draft
        fixture.failPending = true
        let failed = KeypadTrace(.save, container: fixture.directory)
        do {
            try fixture.makeFlow().save(
                key: "save", session: screen.session.uuidString, revision: screen.revision,
                displayed: "8", trace: failed
            )
            Issue.record("Ожидалась ошибка записи pending")
        } catch {
            failed.fail(error)
        }
        #expect(KeypadTrace.latest(in: fixture.directory).contains("ошибка"))
    }

    @Test func draftAndStateLocksRefuseConcurrentWriters() throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let state = FileAppStateStore(directoryURL: directory)
        try state.saveSnapshot(AppStateSnapshot(controlLabel: "demo", initialBalanceMinor: 1_000_000))
        let firstDrafts = KeypadDraftStore(containerURL: directory)
        let secondDrafts = KeypadDraftStore(containerURL: directory)
        let flow = KeypadSaveFlow(
            drafts: secondDrafts, state: state, diagnostics: nil,
            publisher: makePublisher(directory: directory)
        )
        try flow.prepare(trace: nil)
        let created = try secondDrafts.read()
        try secondDrafts.edit(key: "5", session: created.session.uuidString)
        let ready = try secondDrafts.read()
        _ = try firstDrafts.withLock {
            #expect(throws: KeypadError.self) {
                try flow.save(
                    key: "save", session: ready.session.uuidString, revision: ready.revision,
                    displayed: "5", trace: nil
                )
            }
        }
        guard case .snapshot(let afterBusy) = state.loadSnapshot() else {
            Issue.record("Состояние не прочитано после занятой блокировки черновика")
            return
        }
        #expect(afterBusy.expenses.isEmpty)
        #expect(try secondDrafts.read() == ready)
        try flow.save(
            key: "save", session: ready.session.uuidString, revision: ready.revision,
            displayed: "5", trace: nil
        )
        guard case .snapshot(let afterRetry) = state.loadSnapshot() else {
            Issue.record("Состояние не прочитано после освобождения блокировки")
            return
        }
        #expect(afterRetry.expenses.count == 1)
        #expect(afterRetry.expenses.first?.amountMinor == 500)

        let lockingState = FileAppStateStore(directoryURL: directory)
        let competingState = FileAppStateStore(directoryURL: directory)
        let competingFlow = KeypadSaveFlow(
            drafts: firstDrafts, state: competingState, diagnostics: nil,
            publisher: makePublisher(directory: directory)
        )
        try competingFlow.prepare(trace: nil)
        let secondCreated = try firstDrafts.read()
        try firstDrafts.edit(key: "8", session: secondCreated.session.uuidString)
        let secondReady = try firstDrafts.read()
        try lockingState.withLock {
            try competingFlow.save(
                key: "save", session: secondReady.session.uuidString, revision: secondReady.revision,
                displayed: "8", trace: nil
            )
        }
        #expect(try firstDrafts.read().message == "Не сохранено. Подтвердите заново")
        #expect(try firstDrafts.read().phase == .editing)
        guard case .snapshot(let busyState) = state.loadSnapshot() else {
            Issue.record("Состояние не прочитано после занятой блокировки базы")
            return
        }
        #expect(busyState.expenses.count == 1)
        try competingFlow.save(
            key: "save", session: secondReady.session.uuidString,
            revision: secondReady.revision + 1, displayed: "8", trace: nil
        )
        guard case .snapshot(let finalState) = state.loadSnapshot() else {
            Issue.record("Состояние не прочитано после повторного сохранения")
            return
        }
        #expect(finalState.expenses.count == 2)
    }
}
