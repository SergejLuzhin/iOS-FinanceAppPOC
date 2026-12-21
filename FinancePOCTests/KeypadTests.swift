import AppIntents
import Foundation
import Testing

@testable import FinancePOC

@MainActor
private final class KeypadFixture: AppStatePersisting, KeypadDraftPersisting {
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
    var failAfterCommit = false
    var stateReads = 0

    var handler: KeypadHandler {
        handler(using: self)
    }

    func handler(using store: any KeypadDraftPersisting) -> KeypadHandler {
        KeypadHandler(
            drafts: store, state: self, diagnostics: diagnostics,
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
        if failAfterCommit { throw AppStateStoreError.invalidData }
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
            try handler.handle(KeypadIntent(key: key, draft: visible))
        } else {
            try edit(key: key, session: visible.session.uuidString)
        }
    }
}

@MainActor
struct KeypadTests {
    @Test func competingEditorsAndPreparationCannotBypassLock() throws {
        let fixture = KeypadFixture()
        try FileManager.default.createDirectory(at: fixture.directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let first = KeypadDraftStore(containerURL: fixture.directory)
        let second = KeypadDraftStore(containerURL: fixture.directory)
        let handler = fixture.handler(using: second)
        try handler.prepare()
        let old = try first.read()
        func interrupt() throws {
            try first.withLock {
                #expect(throws: KeypadError.self) { try handler.prepare() }
                #expect(throws: KeypadError.self) {
                    try second.edit(key: "5", session: old.session.uuidString)
                }
                throw AppStateStoreError.invalidData
            }
        }
        #expect(throws: AppStateStoreError.self) { try interrupt() }
        #expect(try second.read() == old)
        try second.edit(key: "8", session: old.session.uuidString)
        #expect(try first.read().text == "8")
    }

    @Test func editAndSaveRoutesRejectEachOthersActionsAndTraceFailures() throws {
        let fixture = KeypadFixture()
        try FileManager.default.createDirectory(at: fixture.directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let old = fixture.draft
        try fixture.edit(key: "save", session: old.session.uuidString)
        try fixture.handler.handle(KeypadIntent(key: "8", draft: old))
        #expect(fixture.draft == old)
        #expect(fixture.stateReads == 0)
        let trace = KeypadTrace(.edit, container: fixture.directory)
        try fixture.edit(key: "8", session: UUID().uuidString, trace: trace)
        #expect(KeypadTrace.latest(in: fixture.directory).contains("старый сеанс"))
        let missing = KeypadDraftStore(containerURL: fixture.directory)
        let failed = KeypadTrace(.edit, container: fixture.directory)
        do {
            try missing.edit(key: "8", session: old.session.uuidString, trace: failed)
            Issue.record("Ожидалась ошибка чтения")
        } catch {
            failed.fail(error)
        }
        #expect(KeypadTrace.latest(in: fixture.directory).contains("чтение ошибка"))
        try fixture.edit(key: "8", session: old.session.uuidString, trace: KeypadTrace(.edit, container: nil))
        #expect(fixture.draft.text == "8")
    }

    @Test func legacySessionRequiresReconciliationAndUnknownPhaseFailsClosed() throws {
        let fixture = KeypadFixture()
        try FileManager.default.createDirectory(at: fixture.directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let store = KeypadDraftStore(containerURL: fixture.directory)
        let handler = fixture.handler(using: store)
        let old = KeypadDraft(revision: 1, text: "1", phase: nil)
        let file = fixture.directory.appendingPathComponent("keypad-draft.json")
        let data = try JSONEncoder().encode(old)
        try data.write(to: file)
        try store.edit(key: "8", session: old.session.uuidString)
        #expect(try store.read() == old)
        try handler.prepare()
        #expect(try store.read().phase == .editing)
        #expect(try store.read().text == "1")
        fixture.snapshot.expenses = [Expense(id: old.session, amountMinor: 100)]
        try data.write(to: file)
        try handler.prepare()
        #expect(try store.read().session != old.session)
        #expect(try store.read().text.isEmpty)
        #expect(fixture.savedEvents.isEmpty)
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["phase"] = "unknown"
        try JSONSerialization.data(withJSONObject: object).write(to: file)
        #expect(throws: DecodingError.self) { try handler.prepare() }
    }

    @Test func pendingRequiresDurableMarkerAndFreshConfirmationAfterInterruption() throws {
        let fixture = KeypadFixture()
        try fixture.press("8")
        let screen = fixture.draft
        fixture.failPending = true
        #expect(throws: KeypadError.self) { try fixture.press("save") }
        #expect(fixture.draft == screen)
        fixture.failPending = false
        fixture.draft.phase = .pending
        fixture.failRead = true
        try fixture.handler.prepare()
        #expect(fixture.draft.phase == .pending)
        fixture.failRead = false
        try fixture.press("save")
        #expect(fixture.draft.phase == .editing)
        #expect(fixture.draft.revision == screen.revision + 1)
        try fixture.press("save", from: screen)
        #expect(fixture.snapshot.expenses.count == 1)
        #expect(fixture.savedEvents.isEmpty)
        fixture.draft.phase = .pending
        fixture.snapshot.expenses = [Expense(id: screen.session, amountMinor: 1)]
        #expect(throws: KeypadError.self) { try fixture.handler.prepare() }
        #expect(fixture.draft.phase == .pending)
    }

    @Test func coldLaunchDoesNotReplaceMissingStateDuringUnresolvedSave() throws {
        let fixture = KeypadFixture()
        try FileManager.default.createDirectory(at: fixture.directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let drafts = KeypadDraftStore(containerURL: fixture.directory)
        let state = FileAppStateStore(directoryURL: fixture.directory)
        let handler = KeypadHandler(
            drafts: drafts, state: state, diagnostics: fixture.diagnostics,
            publisher: fixture.handler.publisher
        )
        let pending = KeypadDraft(revision: 1, text: "8", phase: .pending)
        try drafts.withLock { try drafts.write(pending) }
        for _ in 0..<2 {
            #expect(throws: KeypadError.unresolvedSave) { try handler.initializeMissingState() }
            try handler.prepare()
            try drafts.edit(key: "cancel", session: pending.session.uuidString)
            let current = try drafts.read()
            #expect(current.phase == .pending)
            #expect(current.session == pending.session)
            #expect(current.text == pending.text)
            guard case .empty = state.loadSnapshot() else {
                Issue.record("Создана новая база при несверенном расходе")
                return
            }
        }
        #expect(fixture.savedEvents.isEmpty)
    }

    @Test func firstLaunchCanCreateStateWithoutDraft() throws {
        let fixture = KeypadFixture()
        try FileManager.default.createDirectory(at: fixture.directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let drafts = KeypadDraftStore(containerURL: fixture.directory)
        let state = FileAppStateStore(directoryURL: fixture.directory)
        let handler = KeypadHandler(
            drafts: drafts, state: state, diagnostics: fixture.diagnostics,
            publisher: fixture.handler.publisher
        )
        let fresh = try handler.initializeMissingState()
        try handler.prepare()
        guard case .snapshot(let snapshot) = state.loadSnapshot() else {
            Issue.record("Не создана начальная база")
            return
        }
        #expect(snapshot == fresh.appStateSnapshot())
        #expect(try drafts.read().phase == .editing)
        #expect(throws: AppStateStoreError.self) { try handler.initializeMissingState() }
    }

    @Test func ambiguousWriteIsReconciledWithoutSecondInsert() throws {
        let fixture = KeypadFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        fixture.failAfterCommit = true
        try fixture.press("8")
        let screen = fixture.draft
        try fixture.press("save")
        try fixture.press("save", from: screen)
        #expect(fixture.snapshot.expenses.count == 2)
        #expect(fixture.snapshot.expenses.last?.id == screen.session)
        #expect(fixture.savedEvents.count == 1)
        #expect(fixture.savedEvents.first?.resultText == "id \(screen.session.uuidString), сумма 800 коп., название Виджет 17Б")
        #expect(!fixture.diagnostics.entries.contains { $0.event == DiagnosticEvent.saveFailed })
        #expect(fixture.draft.text.isEmpty)
        #expect(fixture.reloader.requestedKinds.count == 2)
    }

    @Test func saveIntentExecutesInWidgetExtension() {
        #expect(KeypadIntent.allowedExecutionTargets == [.widgetKitExtension])
        #expect(KeypadIntent.supportedModes == .background)
        #expect(!KeypadIntent.isDiscoverable)
        let draft = KeypadDraft(revision: 4, text: "12,5")
        let intent = KeypadIntent(key: "save", draft: draft)
        #expect(intent.key == "save")
        #expect(intent.displayed == "12,5")
        #expect(intent.session == draft.session.uuidString)
        #expect(intent.revision == 4)
    }

    @Test func editingPreservesPrecisionAndRejectsExtraDigits() {
        var draft = KeypadDraft()
        for (key, expected) in [
            ("delete", ""), ("unknown", ""), (",", "0,"), (",", "0,"),
            ("0", "0,0"), ("1", "0,01"), ("9", "0,01"), ("delete", "0,0"),
            ("delete", "0,"), ("delete", "0"), ("1", "1"), ("1", "11")
        ] {
            draft.edit(key)
            #expect(draft.text == expected)
        }
        draft = KeypadDraft(text: "123456789")
        draft.edit("0")
        #expect(draft.text == "123456789")
        #expect(!draft.message.isEmpty)
    }

    @Test func persistentSessionSurvivesActivationAndCorruptionFailsClosed() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = KeypadDraftStore(containerURL: directory)
        let fixture = KeypadFixture()
        let handler = fixture.handler(using: store)
        try handler.prepare()
        let session = try store.read().session
        let trace = KeypadTrace(.edit, container: directory)
        #expect(KeypadTrace.latest(in: directory).contains("вход"))
        try store.edit(key: "8", session: session.uuidString, trace: trace)
        let draft = try KeypadDraftStore(containerURL: directory).read()
        #expect(draft.text == "8")
        #expect(draft.revision == 1)
        #expect(fixture.stateReads == 0)
        #expect(fixture.reloader.requestedKinds.isEmpty)
        #expect(KeypadTrace.latest(in: directory).contains("готово \(draft.marker)"))
        try handler.prepare()
        #expect(try store.read() == draft)
        let file = directory.appendingPathComponent("keypad-draft.json")
        let invalid = try JSONEncoder().encode(KeypadDraft(text: "-50"))
        try invalid.write(to: file)
        #expect(throws: KeypadError.self) { try handler.prepare() }
        #expect(try Data(contentsOf: file) == invalid)
        try Data([0]).write(to: file)
        #expect(throws: DecodingError.self) { try store.read() }
        #expect(throws: KeypadError.self) { try KeypadDraftStore(containerURL: nil).read() }
    }

    @Test(arguments: ["850", "12,50", "12,5", "0,01", "11"])
    func rapidEntryAndRepeatedConfirmation(_ text: String) throws {
        let fixture = KeypadFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let initial = fixture.snapshot
        let screen = fixture.draft
        for (index, key) in text.enumerated() {
            try fixture.press(String(key), from: screen)
            #expect(fixture.draft.text == String(text.prefix(index + 1)))
        }
        #expect(fixture.snapshot == initial)
        #expect(fixture.reloader.requestedKinds.isEmpty)
        let ready = fixture.draft
        try fixture.press("save")
        try fixture.press("save", from: ready)
        let amount = try #require(["850": 85_000, "12,50": 1250, "12,5": 1250, "0,01": 1, "11": 1100][text])
        #expect(fixture.snapshot.controlLabel == initial.controlLabel)
        #expect(fixture.snapshot.expenses.count == 2)
        #expect(fixture.snapshot.expenses.first == initial.expenses.first)
        #expect(fixture.snapshot.expenses.last?.id == screen.session)
        #expect(fixture.snapshot.expenses.last?.amountMinor == amount)
        #expect(fixture.savedEvents.count == 1)
        #expect(fixture.savedEvents.first?.resultText?.contains(screen.session.uuidString) == true)
        #expect(fixture.draft.text.isEmpty)
        #expect(fixture.draft.session != screen.session)
        #expect(fixture.reloader.requestedKinds == [WidgetKind.test, WidgetKind.keypad])
        guard case .snapshot(let published) = fixture.handler.publisher.snapshotStore.loadSnapshot() else {
            Issue.record("Снимок не опубликован")
            return
        }
        #expect(published.changeNumber == 1)
        #expect(published.balanceMinor == 999_900 - amount)
        for key in text { try fixture.press(String(key)) }
        try fixture.press("save")
        #expect(fixture.snapshot.expenses.count == 3)
        #expect(fixture.snapshot.expenses.last?.id != screen.session)
    }

    @Test func invalidStaleAndCancelledActionsNeverCommit() throws {
        let fixture = KeypadFixture()
        let initial = fixture.snapshot
        for text in ["", "0", "0,00", "12,"] {
            fixture.draft = KeypadDraft(text: text)
            try fixture.press("save")
            #expect(fixture.draft.text == text)
        }
        try fixture.press("5")
        try fixture.press("9")
        let stale = fixture.draft
        try fixture.press("delete")
        try fixture.press("0")
        try fixture.press("save", from: stale)
        #expect(fixture.draft.text == "12,50")
        let ready = fixture.draft
        try fixture.press("cancel")
        try fixture.press("8", from: ready)
        try fixture.press("save", from: ready)
        #expect(fixture.draft.text.isEmpty)
        #expect(fixture.snapshot == initial)
        #expect(fixture.savedEvents.isEmpty)
        #expect(fixture.reloader.requestedKinds.isEmpty)
    }

    @Test func failedCleanupRecoversBeforeFurtherInput() throws {
        let fixture = KeypadFixture()
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        try fixture.press("8")
        let ready = fixture.draft
        fixture.failCleanup = true
        #expect(throws: KeypadError.self) { try fixture.press("save") }
        fixture.failCleanup = false
        try fixture.press("5")
        try fixture.press("cancel")
        #expect(fixture.draft.phase == .pending)
        #expect(fixture.draft.text == "8")
        try fixture.handler.prepare()
        try fixture.press("save", from: ready)
        #expect(fixture.snapshot.expenses.count == 2)
        #expect(fixture.savedEvents.count == 1)
        #expect(fixture.draft.text.isEmpty)
        #expect(fixture.reloader.requestedKinds.count == 2)
    }

    @Test func failedStoragePreservesInputAndPublicationFailureDoesNotRetryExpense() throws {
        let fixture = KeypadFixture()
        let initial = fixture.snapshot
        try fixture.press("1")
        fixture.failRead = true
        try fixture.press("save")
        fixture.failRead = false
        fixture.failSave = true
        try fixture.press("save")
        #expect(fixture.snapshot == initial)
        #expect(fixture.savedEvents.isEmpty)
        #expect(fixture.draft.text == "1")
        fixture.failSave = false
        fixture.failPublish = true
        try fixture.press("save")
        #expect(fixture.savedEvents.count == 1)
        #expect(fixture.draft.message == "Сохранено, баланс не обновлён")
        #expect(fixture.draft.text.isEmpty)
        #expect(fixture.reloader.requestedKinds.isEmpty)
    }

    @Test func stableIDRequiresExistingStateAndReplayingItDoesNotLogAnotherSave() throws {
        let fixture = KeypadFixture()
        let id = UUID()
        func save(to store: any AppStatePersisting) throws -> Expense {
            try SaveQuickExpenseIntent.saveExpense(
                id: id, title: "Виджет 17Б", amountMinor: 1250,
                persisting: store, diagnostics: fixture.diagnostics
            )
        }
        try FileManager.default.createDirectory(at: fixture.directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fixture.directory) }
        let missing = FileAppStateStore(directoryURL: fixture.directory)
        #expect(throws: SaveQuickExpenseIntentError.self) { try save(to: missing) }
        let expense = try save(to: fixture)
        #expect(try save(to: fixture) == expense)
        #expect(fixture.snapshot.expenses.count == 2)
        #expect(fixture.savedEvents.count == 1)
    }

    @Test func conflictingIDAndArithmeticOverflowCannotAddExpense() throws {
        let fixture = KeypadFixture()
        fixture.draft = KeypadDraft(session: fixture.snapshot.expenses[0].id, text: "2")
        #expect(throws: KeypadError.self) { try fixture.press("save") }
        fixture.draft = KeypadDraft(text: "2")
        fixture.snapshot.expenses = [Expense(amountMinor: Int.max)]
        try fixture.press("save")
        fixture.snapshot.expenses = []
        fixture.snapshot.initialBalanceMinor = Int.min
        try fixture.press("save")
        #expect(fixture.snapshot.expenses.isEmpty)
        #expect(fixture.savedEvents.isEmpty)
    }
}
