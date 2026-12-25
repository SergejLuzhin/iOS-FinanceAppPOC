import BackgroundTasks
import Foundation
import Testing
@testable import FinancePOC

@MainActor
struct BackgroundEventTests {
    private static let oldProcessedID = UUID(uuidString: "00000000-0000-4000-8000-000000000021")!
    private static let idA = UUID(uuidString: "00000000-0000-4000-8000-0000000000A1")!
    private static let idB = UUID(uuidString: "00000000-0000-4000-8000-0000000000B2")!
    private static let runA = UUID(uuidString: "00000000-0000-4000-8000-0000000000C1")!
    private static let runB = UUID(uuidString: "00000000-0000-4000-8000-0000000000C2")!
    private static let runC = UUID(uuidString: "00000000-0000-4000-8000-0000000000C3")!
    private static let tSeconds = 1_700_000_000
    private static let eventAmount = 1_234

    private static let sEvent = "test_event_scheduled"
    private static let qEvent = "bg_request_submitted"
    private static let xEvent = "bg_request_failed"
    private static let bEvent = "bg_task_started"
    private static let fEvent = "bg_task_finished"
    private static let pEvent = "test_event_processed"
    private static let eEvent = "test_event_failed"
    private static let gEvent = "test_event_foreground_check"
    private static let trackedEvents: Set<String> = [
        sEvent, qEvent, xEvent, bEvent, fEvent, pEvent, eEvent, gEvent,
    ]

    private func date(_ seconds: Int) -> Date {
        Date(timeIntervalSince1970: TimeInterval(seconds))
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeBaseSnapshot(label: String = "stage22-label") -> AppStateSnapshot {
        AppStateSnapshot(
            controlLabel: label,
            initialBalanceMinor: 750_000,
            expenses: [
                Expense(id: UUID(uuidString: "00000000-0000-4000-8000-0000000000E1")!, amountMinor: 2_500, createdAt: date(Self.tSeconds - 600)),
                Expense(id: UUID(uuidString: "00000000-0000-4000-8000-0000000000E2")!, amountMinor: 4_100, createdAt: date(Self.tSeconds - 300)),
            ]
        )
    }

    private func makePendingSnapshot(base: AppStateSnapshot, id: UUID, dueAt: Date) -> AppStateSnapshot {
        var snapshot = base
        snapshot.testEvent = TestExpenseEvent(id: id, dueAt: dueAt, amountMinor: Self.eventAmount, processedAt: nil)
        return snapshot
    }

    private func balance(of snapshot: AppStateSnapshot) -> Int {
        ExpenseStore(snapshot: snapshot).balanceMinor
    }

    private func logEntries(_ logStore: FileDiagnosticLogStore) -> [DiagnosticEntry] {
        switch logStore.loadEntries() {
        case .empty:
            return []
        case .entries(let entries):
            return entries
        case .failedRead(let error):
            Issue.record("Unexpected diagnostic log read failure: \(error)")
            return []
        }
    }

    private func experimentEntries(_ logStore: FileDiagnosticLogStore) -> [DiagnosticEntry] {
        logEntries(logStore).filter { Self.trackedEvents.contains($0.event) }
    }

    private func logEventNames(_ logStore: FileDiagnosticLogStore) -> [String] {
        experimentEntries(logStore).map(\.event)
    }

    private func isInvalidDataError(_ error: any Error) -> Bool {
        guard let storeError = error as? AppStateStoreError, case .invalidData = storeError else {
            return false
        }
        return true
    }

    private func containsDateText(_ text: String?, _ target: Date) -> Bool {
        guard let text, !text.isEmpty else { return false }
        if text.contains(ISO8601DateFormatter().string(from: target)) {
            return true
        }
        let timeFormatter = DateFormatter()
        timeFormatter.locale = Locale(identifier: "en_POSIX")
        timeFormatter.timeZone = .current
        timeFormatter.dateFormat = "HH:mm:ss"
        if text.contains(timeFormatter.string(from: target)) {
            return true
        }
        let utcTimeFormatter = DateFormatter()
        utcTimeFormatter.locale = Locale(identifier: "en_POSIX")
        utcTimeFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        utcTimeFormatter.dateFormat = "HH:mm:ss"
        if text.contains(utcTimeFormatter.string(from: target)) {
            return true
        }
        let fullFormatter = DateFormatter()
        fullFormatter.locale = Locale(identifier: "en_POSIX")
        fullFormatter.timeZone = .current
        fullFormatter.dateFormat = "dd.MM.yyyy HH:mm:ss"
        return text.contains(fullFormatter.string(from: target))
    }

    private func checkCommonKnownEvent(
        _ entry: DiagnosticEntry,
        id: UUID,
        dueAt: Date,
        expectedSourceLabel: String?
    ) {
        #expect(entry.experimentId == id.uuidString)
        #expect(containsDateText(entry.resultText, dueAt))
        if let expectedSourceLabel {
            #expect(entry.resultText?.contains(expectedSourceLabel) == true)
        }
    }

    private func checkBackgroundEntry(_ entry: DiagnosticEntry, runID: UUID) {
        #expect(entry.source == .unknown)
        #expect(entry.resultText?.contains(runID.uuidString) == true)
        #expect(entry.resultText?.contains("фон") == true)
    }

    private func makeEnvironment(initial: AppStateSnapshot? = nil) throws -> BackgroundTestEnvironment {
        let stateDir = try makeTemporaryDirectory()
        let logDir = try makeTemporaryDirectory()
        let fileStore = FileAppStateStore(directoryURL: stateDir)
        if let initial {
            try fileStore.saveSnapshot(initial)
        }
        let spy = BackgroundSpyStore(base: fileStore)
        let logStore = FileDiagnosticLogStore(directoryURL: logDir)
        let recorder = BackgroundEffectRecorder()
        let submitErrorBox = BackgroundErrorBox()
        let coordinator = BackgroundEventCoordinator(
            persisting: spy,
            diagnostics: logStore,
            submit: { dueAt in
                recorder.effectOrder.append("submit")
                recorder.submitDates.append(dueAt)
                recorder.submitLogNames.append(logEventNamesForCallbacks(logStore))
                if let error = submitErrorBox.error {
                    throw error
                }
            },
            cancel: {
                recorder.effectOrder.append("cancel")
                recorder.cancelLockDepths.append(spy.lockDepth)
            },
            publish: { snapshot in
                recorder.effectOrder.append("publish")
                recorder.published.append(snapshot)
                recorder.publishLogNames.append(logEventNamesForCallbacks(logStore))
                recorder.publishLockDepths.append(spy.lockDepth)
                if case .snapshot(let onDisk) = fileStore.loadSnapshot() {
                    recorder.publishOnDisk.append(onDisk)
                } else {
                    recorder.publishOnDisk.append(nil)
                }
            }
        )
        return BackgroundTestEnvironment(
            stateDir: stateDir,
            logDir: logDir,
            fileStore: fileStore,
            spy: spy,
            logStore: logStore,
            recorder: recorder,
            submitErrorBox: submitErrorBox,
            coordinator: coordinator
        )
    }

    private func logEventNamesForCallbacks(_ logStore: FileDiagnosticLogStore) -> [String] {
        logEventNames(logStore)
    }

    private func makeProcessedOldSnapshot(base: AppStateSnapshot) -> AppStateSnapshot {
        var snapshot = base
        let oldDue = date(Self.tSeconds - 900)
        snapshot.testEvent = TestExpenseEvent(
            id: Self.oldProcessedID,
            dueAt: oldDue,
            amountMinor: Self.eventAmount,
            processedAt: date(Self.tSeconds - 890)
        )
        snapshot.expenses.append(
            Expense(id: Self.oldProcessedID, amountMinor: Self.eventAmount, createdAt: oldDue)
        )
        return snapshot
    }

    @Test func schedulesAfterCommit() throws {
        let env = try makeEnvironment(initial: makeBaseSnapshot())
        defer { env.cleanup() }
        let tFractional = Date(timeIntervalSince1970: TimeInterval(Self.tSeconds) + 0.75)
        let dueAt = date(Self.tSeconds + 180)
        let baseBalance = balance(of: makeBaseSnapshot())

        let result = try env.coordinator.schedule(id: Self.idA, now: tFractional)

        var expected = makeBaseSnapshot()
        expected.testEvent = TestExpenseEvent(id: Self.idA, dueAt: dueAt, amountMinor: Self.eventAmount, processedAt: nil)
        #expect(result == expected)
        #expect(result.testEvent?.processedAt == nil)
        #expect(result.expenses == expected.expenses)
        #expect(balance(of: result) == baseBalance)
        #expect(env.spy.events == [.lockEnter, .load, .saveAttempt, .saveSuccess, .lockExit])
        #expect(env.spy.saveAttemptCount == 1)
        #expect(env.spy.saveSuccessCount == 1)
        #expect(env.spy.lockDepth == 0)
        #expect(try env.fileStore.loadSnapshot().snapshotOrNil() == expected)

        #expect(env.recorder.submitDates == [dueAt])
        #expect(env.recorder.submitLogNames.count == 1)
        #expect(env.recorder.submitLogNames.first == [Self.sEvent])
        #expect(env.recorder.published.isEmpty)
        #expect(env.recorder.effectOrder == ["submit"])
        #expect(env.recorder.cancelLockDepths.isEmpty)

        let entries = experimentEntries(env.logStore)
        #expect(entries.map(\.event) == [Self.sEvent, Self.qEvent])
        #expect(entries.count == 2)
        checkCommonKnownEvent(entries[0], id: Self.idA, dueAt: dueAt, expectedSourceLabel: "назначение")
        checkCommonKnownEvent(entries[1], id: Self.idA, dueAt: dueAt, expectedSourceLabel: nil)
        #expect(!entries.contains { $0.event == Self.pEvent || $0.event == Self.bEvent || $0.event == Self.fEvent || $0.event == Self.xEvent })
    }

    @Test func replacesOnlyProcessedSlot() throws {
        let processedOld = makeProcessedOldSnapshot(base: makeBaseSnapshot(label: "replace-slot"))
        #expect(processedOld.hasConsistentTestEvent)
        let env = try makeEnvironment(initial: processedOld)
        defer { env.cleanup() }

        let tA = Self.tSeconds
        let dueA = date(tA + 180)
        let scheduledA = try env.coordinator.schedule(id: Self.idA, now: date(tA))

        var expectedA = processedOld
        expectedA.testEvent = TestExpenseEvent(id: Self.idA, dueAt: dueA, amountMinor: Self.eventAmount, processedAt: nil)
        #expect(scheduledA == expectedA)
        #expect(scheduledA.expenses.contains { $0.id == Self.oldProcessedID && $0.createdAt == date(Self.tSeconds - 900) })
        #expect(scheduledA.expenses.count == processedOld.expenses.count)
        #expect(env.recorder.submitDates == [dueA])
        #expect(env.recorder.effectOrder == ["submit"])
        #expect(logEventNames(env.logStore) == [Self.sEvent, Self.qEvent])

        let stateURL = env.stateDir.appendingPathComponent("app-state.json")
        let bytesAfterA = try Data(contentsOf: stateURL)
        env.spy.events.removeAll()

        let beforeDue = try env.coordinator.schedule(id: Self.idB, now: date(tA + 30))
        #expect(beforeDue == expectedA)
        #expect(beforeDue.testEvent?.id == Self.idA)
        #expect(beforeDue.testEvent?.dueAt == dueA)
        #expect(beforeDue.testEvent?.processedAt == nil)
        #expect(env.spy.events == [.lockEnter, .load, .lockExit])

        env.spy.events.removeAll()
        let afterDue = try env.coordinator.schedule(id: Self.idB, now: date(Self.tSeconds + 180 + 45))
        #expect(afterDue == expectedA)
        #expect(afterDue.testEvent?.id == Self.idA)
        #expect(afterDue.testEvent?.dueAt == dueA)
        #expect(afterDue.testEvent?.processedAt == nil)
        #expect(afterDue.expenses.filter { $0.id == Self.idA }.isEmpty)
        #expect(env.spy.events == [.lockEnter, .load, .lockExit])

        #expect(env.spy.saveAttemptCount == 1)
        #expect(env.spy.saveSuccessCount == 1)
        #expect(env.spy.lockDepth == 0)
        #expect(env.recorder.submitDates == [dueA])
        #expect(env.recorder.effectOrder == ["submit"])
        #expect(env.recorder.published.isEmpty)
        #expect(logEventNames(env.logStore) == [Self.sEvent, Self.qEvent])
        #expect(try Data(contentsOf: stateURL) == bytesAfterA)
        #expect(env.experimentEntries().allSatisfy { $0.experimentId != Self.idB.uuidString })
    }

    @Test func failedScheduleDoesNotSubmit() throws {
        let collisionBase = makeBaseSnapshot(label: "occupied-expense")
        var collisionSnapshot = collisionBase
        collisionSnapshot.expenses.append(
            Expense(id: Self.idA, amountMinor: Self.eventAmount, createdAt: date(Self.tSeconds - 100))
        )
        let collisionEnv = try makeEnvironment(initial: collisionSnapshot)
        defer { collisionEnv.cleanup() }
        let collisionURL = collisionEnv.stateDir.appendingPathComponent("app-state.json")
        let collisionBytes = try Data(contentsOf: collisionURL)

        var caughtInvalidData = false
        do {
            _ = try collisionEnv.coordinator.schedule(id: Self.idA, now: date(Self.tSeconds))
        } catch {
            caughtInvalidData = isInvalidDataError(error)
        }
        #expect(caughtInvalidData)
        #expect(collisionEnv.spy.events == [.lockEnter, .load, .lockExit])
        #expect(collisionEnv.spy.saveAttemptCount == 0)
        #expect(collisionEnv.spy.lockDepth == 0)
        #expect(try Data(contentsOf: collisionURL) == collisionBytes)
        #expect(try collisionEnv.fileStore.loadSnapshot().snapshotOrNil() == collisionSnapshot)
        let collisionLog = experimentEntries(collisionEnv.logStore)
        #expect(collisionLog.map(\.event) == [Self.eEvent])
        #expect(collisionLog.first?.resultText == "источник назначение: invalidData")
        #expect(collisionEnv.recorder.submitDates.isEmpty)
        #expect(collisionEnv.recorder.published.isEmpty)
        #expect(collisionEnv.recorder.effectOrder.isEmpty)

        let writeBase = makeBaseSnapshot(label: "write-failure")
        let writeEnv = try makeEnvironment(initial: writeBase)
        defer { writeEnv.cleanup() }
        let writeURL = writeEnv.stateDir.appendingPathComponent("app-state.json")
        let writeBytes = try Data(contentsOf: writeURL)
        let writeError = NSError(
            domain: "BackgroundEventTests.Save",
            code: 4242,
            userInfo: [NSLocalizedDescriptionKey: "Injected save failure 4242"]
        )
        writeEnv.spy.saveError = writeError

        var caughtOriginal = false
        do {
            _ = try writeEnv.coordinator.schedule(id: Self.idA, now: date(Self.tSeconds))
        } catch let error as NSError {
            caughtOriginal = error.domain == writeError.domain && error.code == writeError.code
        }
        #expect(caughtOriginal)
        #expect(writeEnv.spy.events == [.lockEnter, .load, .saveAttempt, .lockExit])
        #expect(writeEnv.spy.saveAttemptCount == 1)
        #expect(writeEnv.spy.saveSuccessCount == 0)
        #expect(writeEnv.spy.lockDepth == 0)
        #expect(try Data(contentsOf: writeURL) == writeBytes)
        #expect(try writeEnv.fileStore.loadSnapshot().snapshotOrNil() == writeBase)
        let writeLog = experimentEntries(writeEnv.logStore)
        #expect(writeLog.map(\.event) == [Self.eEvent])
        #expect(writeLog.first?.resultText?.contains("4242") == true)
        #expect(writeEnv.recorder.submitDates.isEmpty)
        #expect(writeEnv.recorder.published.isEmpty)
        #expect(writeEnv.recorder.effectOrder.isEmpty)
    }

    @Test func rejectionKeepsCatchUp() throws {
        let base = makeBaseSnapshot(label: "reject-catchup")
        let env = try makeEnvironment(initial: base)
        defer { env.cleanup() }
        let dueAt = date(Self.tSeconds + 180)
        let submitError = NSError(
            domain: "BackgroundEventTests.Submit",
            code: 9001,
            userInfo: [NSLocalizedDescriptionKey: "BG submit denied 9001"]
        )
        env.submitErrorBox.error = submitError

        let scheduled = try env.coordinator.schedule(id: Self.idA, now: date(Self.tSeconds))

        var expectedPending = base
        expectedPending.testEvent = TestExpenseEvent(id: Self.idA, dueAt: dueAt, amountMinor: Self.eventAmount, processedAt: nil)
        #expect(scheduled == expectedPending)
        #expect(env.recorder.submitDates == [dueAt])
        #expect(env.recorder.submitLogNames.count == 1)
        #expect(env.recorder.submitLogNames.first == [Self.sEvent])
        #expect(env.recorder.published.isEmpty)
        #expect(env.recorder.effectOrder == ["submit"])

        let afterSchedule = experimentEntries(env.logStore)
        #expect(afterSchedule.map(\.event) == [Self.sEvent, Self.xEvent])
        checkCommonKnownEvent(afterSchedule[0], id: Self.idA, dueAt: dueAt, expectedSourceLabel: "назначение")
        checkCommonKnownEvent(afterSchedule[1], id: Self.idA, dueAt: dueAt, expectedSourceLabel: nil)
        #expect(afterSchedule[1].resultText?.contains("9001") == true)
        #expect(!afterSchedule.contains { $0.event == Self.qEvent || $0.event == Self.bEvent || $0.event == Self.fEvent })
        #expect(try env.fileStore.loadSnapshot().snapshotOrNil() == expectedPending)

        env.spy.events.removeAll()
        let caughtUp = try env.coordinator.checkForeground(now: dueAt, sourceText: "запуск")

        var expectedProcessed = base
        expectedProcessed.testEvent = TestExpenseEvent(id: Self.idA, dueAt: dueAt, amountMinor: Self.eventAmount, processedAt: dueAt)
        expectedProcessed.expenses.append(Expense(id: Self.idA, amountMinor: Self.eventAmount, createdAt: dueAt))
        #expect(caughtUp == expectedProcessed)
        #expect(caughtUp.expenses.filter { $0.id == Self.idA }.count == 1)
        #expect(env.spy.events == [.lockEnter, .load, .saveAttempt, .saveSuccess, .lockExit])
        #expect(env.spy.lockDepth == 0)
        #expect(env.recorder.effectOrder == ["submit", "publish", "cancel"])
        #expect(env.recorder.published == [expectedProcessed])
        #expect(env.recorder.publishOnDisk == [expectedProcessed])
        #expect(env.recorder.publishLockDepths == [0])
        #expect(env.recorder.cancelLockDepths == [0])
        #expect(env.recorder.publishLogNames.last == [Self.sEvent, Self.xEvent, Self.pEvent])
        #expect(logEventNames(env.logStore) == [Self.sEvent, Self.xEvent, Self.pEvent])

        let pEntry = experimentEntries(env.logStore).last
        #expect(pEntry != nil)
        if let pEntry {
            checkCommonKnownEvent(pEntry, id: Self.idA, dueAt: dueAt, expectedSourceLabel: "запуск")
            #expect(containsDateText(pEntry.resultText, dueAt))
            #expect(pEntry.resultText?.contains("12,34") == true || pEntry.resultText?.contains("1234") == true)
        }

        env.spy.events.removeAll()
        let reactivated = try env.coordinator.checkForeground(now: date(Self.tSeconds + 180 + 30), sourceText: "активация")
        #expect(reactivated == expectedProcessed)
        #expect(env.spy.events == [.lockEnter, .load, .lockExit])
        #expect(env.spy.saveAttemptCount == 2)
        #expect(env.spy.lockDepth == 0)
        #expect(env.recorder.published.count == 1)
        #expect(env.recorder.effectOrder == ["submit", "publish", "cancel"])
        #expect(logEventNames(env.logStore) == [Self.sEvent, Self.xEvent, Self.pEvent, Self.gEvent])

        let gEntries = experimentEntries(env.logStore).filter { $0.event == Self.gEvent }
        #expect(gEntries.count == 1)
        if let g = gEntries.first {
            checkCommonKnownEvent(g, id: Self.idA, dueAt: dueAt, expectedSourceLabel: "активация")
        }
        #expect(!logEventNames(env.logStore).contains(Self.qEvent))
        #expect(!logEventNames(env.logStore).contains(Self.bEvent))
        #expect(!logEventNames(env.logStore).contains(Self.fEvent))
        #expect(try env.fileStore.loadSnapshot().snapshotOrNil() == expectedProcessed)
    }

    @Test func backgroundWinsOnce() throws {
        let base = makeBaseSnapshot(label: "bg-wins")
        let dueAt = date(Self.tSeconds + 180)
        let pending = makePendingSnapshot(base: base, id: Self.idA, dueAt: dueAt)
        let env = try makeEnvironment(initial: pending)
        defer { env.cleanup() }
        let baseBalance = balance(of: base)
        let completion = BackgroundCompletionBox()

        let run = env.coordinator.startBackground(runID: Self.runA, complete: { success in
            completion.results.append(success)
            completion.logNamesAtCompletion.append(logNamesForCompletion(env.logStore))
        })

        #expect(logEventNames(env.logStore) == [Self.bEvent])
        #expect(completion.results.isEmpty)
        #expect(env.recorder.published.isEmpty)
        #expect(try env.fileStore.loadSnapshot().snapshotOrNil() == pending)

        run.perform(now: dueAt)

        var expected = pending
        expected.testEvent?.processedAt = dueAt
        expected.expenses.append(Expense(id: Self.idA, amountMinor: Self.eventAmount, createdAt: dueAt))
        #expect(try env.fileStore.loadSnapshot().snapshotOrNil() == expected)
        #expect(expected.testEvent?.dueAt == dueAt)
        #expect(expected.testEvent?.processedAt == dueAt)
        #expect(balance(of: expected) == baseBalance - Self.eventAmount)
        #expect(expected.expenses.last?.createdAt == dueAt)
        #expect(expected.expenses.filter { $0.id == Self.idA }.count == 1)
        #expect(env.spy.events == [.lockEnter, .load, .saveAttempt, .saveSuccess, .lockExit])
        #expect(env.spy.saveAttemptCount == 1)
        #expect(env.spy.lockDepth == 0)
        #expect(env.recorder.published == [expected])
        #expect(env.recorder.publishOnDisk == [expected])
        #expect(env.recorder.publishLockDepths == [0])
        #expect(env.recorder.publishLogNames == [[Self.bEvent, Self.pEvent]])
        #expect(env.recorder.effectOrder == ["publish"])
        #expect(completion.results == [true])
        #expect(completion.logNamesAtCompletion == [[Self.bEvent, Self.pEvent, Self.fEvent]])

        let bgEntries = experimentEntries(env.logStore)
        #expect(bgEntries.map(\.event) == [Self.bEvent, Self.pEvent, Self.fEvent])
        checkBackgroundEntry(bgEntries[0], runID: Self.runA)
        checkBackgroundEntry(bgEntries[1], runID: Self.runA)
        #expect(bgEntries[1].experimentId == Self.idA.uuidString)
        checkBackgroundEntry(bgEntries[2], runID: Self.runA)
        #expect(bgEntries[2].experimentId == Self.idA.uuidString)
        #expect(bgEntries[2].resultText?.contains("processed") == true)

        let activated = try env.coordinator.checkForeground(now: date(Self.tSeconds + 200), sourceText: "активация")
        #expect(activated == expected)
        #expect(env.spy.saveAttemptCount == 1)
        #expect(env.recorder.published.count == 1)
        #expect(env.recorder.effectOrder == ["publish"])
        #expect(completion.results == [true])
        #expect(logEventNames(env.logStore) == [Self.bEvent, Self.pEvent, Self.fEvent, Self.gEvent])
        let gEntry = experimentEntries(env.logStore).last
        if let gEntry {
            checkCommonKnownEvent(gEntry, id: Self.idA, dueAt: dueAt, expectedSourceLabel: "активация")
        } else {
            Issue.record("Expected G entry after activation")
        }
    }

    @Test func foregroundWinsLateDelivery() throws {
        let base = makeBaseSnapshot(label: "fg-wins")
        let dueAt = date(Self.tSeconds + 180)
        let pending = makePendingSnapshot(base: base, id: Self.idA, dueAt: dueAt)
        let env = try makeEnvironment(initial: pending)
        defer { env.cleanup() }
        let lateNow = Date(timeIntervalSince1970: TimeInterval(Self.tSeconds + 180 + 601) + 0.9)
        let expectedProcessedAt = date(Self.tSeconds + 180 + 601)

        let caughtUp = try env.coordinator.checkForeground(now: lateNow, sourceText: "запуск")

        var expected = pending
        expected.testEvent?.processedAt = expectedProcessedAt
        expected.expenses.append(Expense(id: Self.idA, amountMinor: Self.eventAmount, createdAt: dueAt))
        #expect(caughtUp == expected)
        #expect(caughtUp.testEvent?.processedAt == expectedProcessedAt)
        #expect(caughtUp.testEvent?.processedAt != lateNow)
        #expect(caughtUp.expenses.last?.createdAt == dueAt)
        #expect(env.spy.events == [.lockEnter, .load, .saveAttempt, .saveSuccess, .lockExit])
        #expect(env.spy.lockDepth == 0)
        #expect(env.recorder.published == [expected])
        #expect(env.recorder.publishOnDisk == [expected])
        #expect(env.recorder.publishLockDepths == [0])
        #expect(env.recorder.effectOrder == ["publish", "cancel"])
        #expect(logEventNames(env.logStore) == [Self.pEvent])
        if let pEntry = experimentEntries(env.logStore).first {
            checkCommonKnownEvent(pEntry, id: Self.idA, dueAt: dueAt, expectedSourceLabel: "запуск")
            #expect(containsDateText(pEntry.resultText, expectedProcessedAt))
        } else {
            Issue.record("Expected foreground P entry")
        }

        env.spy.events.removeAll()
        let completion = BackgroundCompletionBox()
        let run = env.coordinator.startBackground(runID: Self.runB, complete: { success in
            completion.results.append(success)
            completion.logNamesAtCompletion.append(logNamesForCompletion(env.logStore))
        })
        run.perform(now: date(Self.tSeconds + 180 + 700))

        #expect(completion.results == [true])
        #expect(completion.logNamesAtCompletion == [[Self.pEvent, Self.bEvent, Self.fEvent]])
        #expect(logEventNames(env.logStore) == [Self.pEvent, Self.bEvent, Self.fEvent])
        let runEntries = experimentEntries(env.logStore)
        #expect(runEntries.count == 3)
        checkBackgroundEntry(runEntries[1], runID: Self.runB)
        checkBackgroundEntry(runEntries[2], runID: Self.runB)
        #expect(runEntries[2].resultText?.contains("unchanged") == true)
        #expect(env.spy.saveAttemptCount == 1)
        #expect(env.recorder.published.count == 1)
        #expect(env.recorder.effectOrder == ["publish", "cancel"])
        #expect(try env.fileStore.loadSnapshot().snapshotOrNil() == expected)

        env.spy.events.removeAll()
        let activated = try env.coordinator.checkForeground(now: date(Self.tSeconds + 180 + 800), sourceText: "активация")
        #expect(activated == expected)
        #expect(env.spy.events == [.lockEnter, .load, .lockExit])
        #expect(env.recorder.published.count == 1)
        #expect(env.recorder.effectOrder == ["publish", "cancel"])
        #expect(completion.results == [true])
        #expect(try env.fileStore.loadSnapshot().snapshotOrNil() == expected)
        #expect(logEventNames(env.logStore) == [Self.pEvent, Self.bEvent, Self.fEvent, Self.gEvent])
        let gEntries = experimentEntries(env.logStore).filter { $0.event == Self.gEvent }
        #expect(gEntries.count == 1)
        #expect(gEntries.first?.experimentId == Self.idA.uuidString)
        #expect(gEntries.first?.resultText?.contains("активация") == true)
        #expect(try env.fileStore.loadSnapshot().snapshotOrNil()?.expenses.filter { $0.id == Self.idA }.count == 1)
    }

    @Test func earlyOrEmptyDoesNothing() throws {
        let base = makeBaseSnapshot(label: "early-empty")
        let dueAt = date(Self.tSeconds + 180)
        let emptyState = base
        let earlyPending = makePendingSnapshot(base: base, id: Self.idB, dueAt: dueAt)

        for (index, initial) in [emptyState, earlyPending].enumerated() {
            let env = try makeEnvironment(initial: initial)
            defer { env.cleanup() }
            let completion = BackgroundCompletionBox()
            let run = env.coordinator.startBackground(runID: Self.runC, complete: { success in
                completion.results.append(success)
            })

            run.perform(now: date(Self.tSeconds + 170))

            #expect(completion.results == [true])
            #expect(env.spy.saveAttemptCount == 0)
            #expect(env.spy.lockDepth == 0)
            #expect(env.recorder.published.isEmpty)
            #expect(env.recorder.submitDates.isEmpty)
            #expect(env.recorder.effectOrder.isEmpty)
            #expect(try env.fileStore.loadSnapshot().snapshotOrNil() == initial)
            let names = logEventNames(env.logStore)
            #expect(names == [Self.bEvent, Self.fEvent], "Case \(index) unexpected log: \(names)")
            let entries = experimentEntries(env.logStore)
            #expect(entries.count == 2)
            checkBackgroundEntry(entries[0], runID: Self.runC)
            checkBackgroundEntry(entries[1], runID: Self.runC)
            #expect(entries[1].resultText?.contains("unchanged") == true)
            #expect(!names.contains(Self.pEvent))
            #expect(try env.fileStore.loadSnapshot().snapshotOrNil()?.expenses.filter { $0.id == Self.idB }.isEmpty == true)
        }
    }

    @Test func expirationHasSingleWinner() throws {
        let base = makeBaseSnapshot(label: "expire-winner")
        let dueAt = date(Self.tSeconds + 180)
        let pending = makePendingSnapshot(base: base, id: Self.idA, dueAt: dueAt)
        let env = try makeEnvironment(initial: pending)
        defer { env.cleanup() }
        let firstCompletion = BackgroundCompletionBox()
        let secondCompletion = BackgroundCompletionBox()

        let expiredRun = env.coordinator.startBackground(runID: Self.runA, complete: { success in
            firstCompletion.results.append(success)
            firstCompletion.logNamesAtCompletion.append(logNamesForCompletion(env.logStore))
        })
        #expect(logEventNames(env.logStore) == [Self.bEvent])

        expiredRun.expire()
        expiredRun.expire()
        expiredRun.perform(now: dueAt)

        #expect(firstCompletion.results == [false])
        #expect(firstCompletion.logNamesAtCompletion.count == 1)
        #expect(firstCompletion.logNamesAtCompletion.first == [Self.bEvent, Self.fEvent])
        #expect(logEventNames(env.logStore) == [Self.bEvent, Self.fEvent])
        #expect(env.spy.events.isEmpty)
        #expect(env.spy.loadCount == 0)
        #expect(env.spy.saveAttemptCount == 0)
        #expect(env.recorder.published.isEmpty)
        #expect(env.recorder.effectOrder.isEmpty)
        #expect(try env.fileStore.loadSnapshot().snapshotOrNil() == pending)

        let expiredEntries = experimentEntries(env.logStore)
        checkBackgroundEntry(expiredEntries[0], runID: Self.runA)
        checkBackgroundEntry(expiredEntries[1], runID: Self.runA)
        #expect(expiredEntries[1].resultText?.contains("expired") == true)

        env.spy.events.removeAll()
        let workingRun = env.coordinator.startBackground(runID: Self.runB, complete: { success in
            secondCompletion.results.append(success)
            secondCompletion.logNamesAtCompletion.append(logNamesForCompletion(env.logStore))
        })
        workingRun.perform(now: dueAt)

        workingRun.perform(now: date(Self.tSeconds + 180 + 15))
        workingRun.expire()

        #expect(secondCompletion.results == [true])
        #expect(secondCompletion.logNamesAtCompletion.count == 1)
        #expect(firstCompletion.results == [false])
        #expect(firstCompletion.logNamesAtCompletion.count == 1)
        #expect(env.spy.events == [.lockEnter, .load, .saveAttempt, .saveSuccess, .lockExit])
        #expect(env.spy.saveAttemptCount == 1)
        #expect(env.spy.lockDepth == 0)
        #expect(env.recorder.published.count == 1)
        #expect(env.recorder.publishOnDisk == env.recorder.published)
        #expect(env.recorder.effectOrder == ["publish"])

        var expected = pending
        expected.testEvent?.processedAt = dueAt
        expected.expenses.append(Expense(id: Self.idA, amountMinor: Self.eventAmount, createdAt: dueAt))
        #expect(try env.fileStore.loadSnapshot().snapshotOrNil() == expected)
        #expect(expected.expenses.filter { $0.id == Self.idA }.count == 1)

        let allExperiment = experimentEntries(env.logStore)
        #expect(allExperiment.map(\.event) == [
            Self.bEvent, Self.fEvent, Self.bEvent, Self.pEvent, Self.fEvent,
        ])
        checkBackgroundEntry(allExperiment[2], runID: Self.runB)
        checkBackgroundEntry(allExperiment[3], runID: Self.runB)
        checkBackgroundEntry(allExperiment[4], runID: Self.runB)
        #expect(allExperiment[4].resultText?.contains("processed") == true)
        #expect(allExperiment[4].experimentId == Self.idA.uuidString)
        #expect(allExperiment[4].resultText?.contains(Self.runA.uuidString) == false)
    }

    @Test func failedRunCanCatchUp() throws {
        let base = makeBaseSnapshot(label: "failed-run")
        let dueAt = date(Self.tSeconds + 180)
        let pending = makePendingSnapshot(base: base, id: Self.idA, dueAt: dueAt)

        for mode in ["busy", "write"] {
            let env = try makeEnvironment(initial: pending)
            defer { env.cleanup() }
            let writeError = NSError(
                domain: "BackgroundEventTests.RunSave",
                code: 4343,
                userInfo: [NSLocalizedDescriptionKey: "Injected background save failure 4343"]
            )
            if mode == "busy" {
                env.spy.lockError = AppStateStoreError.busy
            } else {
                env.spy.saveError = writeError
            }
            let completion = BackgroundCompletionBox()
            let run = env.coordinator.startBackground(runID: Self.runA, complete: { success in
                completion.results.append(success)
                completion.logNamesAtCompletion.append(logNamesForCompletion(env.logStore))
            })

            run.perform(now: dueAt)

            #expect(completion.results == [false])
            #expect(completion.logNamesAtCompletion == [[Self.bEvent, Self.eEvent, Self.fEvent]])
            #expect(logEventNames(env.logStore) == [Self.bEvent, Self.eEvent, Self.fEvent])
            #expect(env.spy.lockDepth == 0)
            #expect(env.spy.saveSuccessCount == 0)
            if mode == "busy" {
                #expect(env.spy.saveAttemptCount == 0)
            } else {
                #expect(env.spy.saveAttemptCount == 1)
            }
            #expect(env.recorder.published.isEmpty)
            #expect(env.recorder.effectOrder.isEmpty)
            #expect(try env.fileStore.loadSnapshot().snapshotOrNil() == pending)

            let failedEntries = experimentEntries(env.logStore)
            checkBackgroundEntry(failedEntries[0], runID: Self.runA)
            #expect(failedEntries[1].source == .unknown)
            #expect(failedEntries[1].resultText?.contains(Self.runA.uuidString) == true)
            #expect(!(failedEntries[1].resultText ?? "").isEmpty)
            if mode == "write" {
                #expect(failedEntries[1].resultText?.contains("4343") == true)
            }
            checkBackgroundEntry(failedEntries[2], runID: Self.runA)
            #expect(failedEntries[2].resultText?.contains("failed") == true)
            #expect(!logEventNames(env.logStore).contains(Self.pEvent))

            if mode == "busy" {
                env.spy.lockError = nil
            } else {
                env.spy.saveError = nil
            }
            env.spy.events.removeAll()
            let catchUpNow = date(Self.tSeconds + 180 + 20)
            let caughtUp = try env.coordinator.checkForeground(now: catchUpNow, sourceText: "активация")

            var expected = pending
            expected.testEvent?.processedAt = catchUpNow
            expected.expenses.append(Expense(id: Self.idA, amountMinor: Self.eventAmount, createdAt: dueAt))
            #expect(caughtUp == expected)
            #expect(caughtUp.expenses.filter { $0.id == Self.idA }.count == 1)
            #expect(caughtUp.expenses.last?.createdAt == dueAt)
            #expect(env.spy.events == [.lockEnter, .load, .saveAttempt, .saveSuccess, .lockExit])
            #expect(env.spy.lockDepth == 0)
            #expect(env.recorder.published == [expected])
            #expect(env.recorder.publishOnDisk == [expected])
            #expect(env.recorder.effectOrder == ["publish", "cancel"])
            #expect(completion.results == [false])
            #expect(completion.logNamesAtCompletion.count == 1)
            #expect(logEventNames(env.logStore) == [
                Self.bEvent, Self.eEvent, Self.fEvent, Self.pEvent,
            ])
            if let pEntry = experimentEntries(env.logStore).last {
                checkCommonKnownEvent(pEntry, id: Self.idA, dueAt: dueAt, expectedSourceLabel: "активация")
            }
        }
    }

    @Test func twoExperimentsSurviveReload() throws {
        let base = makeBaseSnapshot(label: "two-experiments-marker")
        let env = try makeEnvironment(initial: base)
        defer { env.cleanup() }
        let baseBalance = balance(of: base)
        let dueA = date(Self.tSeconds + 180)
        let secondT = Self.tSeconds + 180 + 60
        let dueB = date(secondT + 180)
        let firstCompletion = BackgroundCompletionBox()

        let scheduledA = try env.coordinator.schedule(id: Self.idA, now: Date(timeIntervalSince1970: TimeInterval(Self.tSeconds) + 0.4))
        var expectedPendingA = base
        expectedPendingA.testEvent = TestExpenseEvent(id: Self.idA, dueAt: dueA, amountMinor: Self.eventAmount, processedAt: nil)
        #expect(scheduledA == expectedPendingA)

        let runAObject = env.coordinator.startBackground(runID: Self.runA, complete: { success in
            firstCompletion.results.append(success)
        })
        runAObject.perform(now: dueA)

        #expect(firstCompletion.results == [true])
        #expect(env.recorder.published.count == 1)
        #expect(env.recorder.effectOrder == ["submit", "publish"])
        #expect(try env.fileStore.loadSnapshot().snapshotOrNil()?.expenses.filter { $0.id == Self.idA }.count == 1)

        let scheduledB = try env.coordinator.schedule(id: Self.idB, now: Date(timeIntervalSince1970: TimeInterval(secondT) + 0.5))
        var expectedPendingB = base
        expectedPendingB.expenses.append(Expense(id: Self.idA, amountMinor: Self.eventAmount, createdAt: dueA))
        expectedPendingB.testEvent = TestExpenseEvent(id: Self.idB, dueAt: dueB, amountMinor: Self.eventAmount, processedAt: nil)
        #expect(scheduledB == expectedPendingB)
        #expect(scheduledB.testEvent?.id == Self.idB)
        #expect(scheduledB.expenses.filter { $0.id == Self.idA }.count == 1)
        #expect(env.recorder.effectOrder == ["submit", "publish", "submit"])

        let foregroundB = try env.coordinator.checkForeground(now: date(secondT + 180 + 45), sourceText: "запуск")

        var expectedFinal = base
        expectedFinal.expenses.append(Expense(id: Self.idA, amountMinor: Self.eventAmount, createdAt: dueA))
        expectedFinal.expenses.append(Expense(id: Self.idB, amountMinor: Self.eventAmount, createdAt: dueB))
        expectedFinal.testEvent = TestExpenseEvent(
            id: Self.idB,
            dueAt: dueB,
            amountMinor: Self.eventAmount,
            processedAt: date(secondT + 180 + 45)
        )
        #expect(foregroundB == expectedFinal)
        #expect(foregroundB.hasConsistentTestEvent)
        #expect(foregroundB.expenses.filter { $0.id == Self.idA }.count == 1)
        #expect(foregroundB.expenses.filter { $0.id == Self.idB }.count == 1)
        #expect(foregroundB.expenses.first { $0.id == Self.idA }?.createdAt == dueA)
        #expect(foregroundB.expenses.first { $0.id == Self.idB }?.createdAt == dueB)
        #expect(balance(of: foregroundB) == baseBalance - 2 * Self.eventAmount)
        #expect(env.recorder.submitDates == [dueA, dueB])
        #expect(env.recorder.effectOrder == ["submit", "publish", "submit", "publish", "cancel"])
        #expect(env.recorder.published.count == 2)
        #expect(env.recorder.publishOnDisk == env.recorder.published)
        #expect(env.recorder.publishLockDepths == [0, 0])
        #expect(balance(of: env.recorder.published[0]) == baseBalance - Self.eventAmount)
        #expect(balance(of: env.recorder.published[1]) == baseBalance - 2 * Self.eventAmount)
        #expect(firstCompletion.results == [true])

        let entries = experimentEntries(env.logStore)
        #expect(entries.map(\.event) == [
            Self.sEvent, Self.qEvent, Self.bEvent, Self.pEvent, Self.fEvent,
            Self.sEvent, Self.qEvent, Self.pEvent,
        ])
        checkCommonKnownEvent(entries[0], id: Self.idA, dueAt: dueA, expectedSourceLabel: "назначение")
        checkCommonKnownEvent(entries[1], id: Self.idA, dueAt: dueA, expectedSourceLabel: nil)
        checkBackgroundEntry(entries[2], runID: Self.runA)
        checkBackgroundEntry(entries[3], runID: Self.runA)
        #expect(entries[3].experimentId == Self.idA.uuidString)
        checkBackgroundEntry(entries[4], runID: Self.runA)
        #expect(entries[4].resultText?.contains("processed") == true)
        checkCommonKnownEvent(entries[5], id: Self.idB, dueAt: dueB, expectedSourceLabel: "назначение")
        checkCommonKnownEvent(entries[6], id: Self.idB, dueAt: dueB, expectedSourceLabel: nil)
        checkCommonKnownEvent(entries[7], id: Self.idB, dueAt: dueB, expectedSourceLabel: "запуск")

        #expect(entries.filter { $0.event == Self.sEvent && $0.experimentId == Self.idA.uuidString }.count == 1)
        #expect(entries.filter { $0.event == Self.qEvent && $0.experimentId == Self.idA.uuidString }.count == 1)
        #expect(entries.filter { $0.event == Self.sEvent && $0.experimentId == Self.idB.uuidString }.count == 1)
        #expect(entries.filter { $0.event == Self.qEvent && $0.experimentId == Self.idB.uuidString }.count == 1)
        #expect(entries.filter { $0.event == Self.pEvent }.count == 2)
        #expect(!entries.contains { $0.event == Self.eEvent || $0.event == Self.xEvent })

        let freshStore = FileAppStateStore(directoryURL: env.stateDir)
        guard let reloaded = freshStore.loadSnapshot().snapshotOrNil() else {
            Issue.record("Expected snapshot after reloading with a new store")
            return
        }
        #expect(reloaded == expectedFinal)
        #expect(reloaded.testEvent?.id == Self.idB)
        #expect(reloaded.testEvent?.processedAt == date(secondT + 180 + 45))
        #expect(reloaded.testEvent?.dueAt == dueB)
        #expect(reloaded.hasConsistentTestEvent)
        #expect(reloaded.controlLabel == base.controlLabel)
        #expect(reloaded.initialBalanceMinor == base.initialBalanceMinor)
        #expect(reloaded.version == base.version)
        #expect(reloaded.expenses.count == base.expenses.count + 2)
        for originalExpense in base.expenses {
            #expect(reloaded.expenses.contains(originalExpense))
        }
        #expect(reloaded.expenses.filter { $0.id == Self.idA }.count == 1)
        #expect(reloaded.expenses.filter { $0.id == Self.idB }.count == 1)
        #expect(reloaded.expenses.first { $0.id == Self.idA }?.createdAt == dueA)
        #expect(reloaded.expenses.first { $0.id == Self.idB }?.createdAt == dueB)
        #expect(balance(of: reloaded) == baseBalance - 2_468)
        #expect(ExpenseStore(snapshot: reloaded).testEvent?.id == Self.idB)
        #expect(env.cancelCount == 1)
    }

    private func logNamesForCompletion(_ logStore: FileDiagnosticLogStore) -> [String] {
        logEventNames(logStore)
    }

    @Test func registrationControlsSubmission() throws {
        let expectedIdentifier = "com.sergeyluzhinpersonalteam.FinancePOC.missed-event"
        let caseIDs = [
            UUID(uuidString: "00000000-0000-4000-8000-0000000000D1")!,
            UUID(uuidString: "00000000-0000-4000-8000-0000000000D2")!,
            UUID(uuidString: "00000000-0000-4000-8000-0000000000D3")!,
        ]
        let cases: [(registered: Bool, submitError: NSError?)] = [
            (false, nil),
            (true, nil),
            (true, NSError(
                domain: "BackgroundEventTests.AdapterSubmit",
                code: 7771,
                userInfo: [NSLocalizedDescriptionKey: "Adapter submit marker ZQX7771"]
            )),
        ]
        let now = Date(timeIntervalSince1970: TimeInterval(Self.tSeconds) + 0.75)
        let dueAt = date(Self.tSeconds + 180)

        for index in cases.indices {
            let testCase = cases[index]
            let caseID = caseIDs[index]
            let stateDir = try makeTemporaryDirectory()
            let logDir = try makeTemporaryDirectory()
            defer {
                try? FileManager.default.removeItem(at: stateDir)
                try? FileManager.default.removeItem(at: logDir)
            }

            let base = makeBaseSnapshot(label: "a13-slot-\(index)")
            let fileStore = FileAppStateStore(directoryURL: stateDir)
            try fileStore.saveSnapshot(base)
            let spy = BackgroundSpyStore(base: fileStore)
            let logStore = FileDiagnosticLogStore(directoryURL: logDir)
            var adapterRequests: [BGAppRefreshTaskRequest] = []
            var requestLogNames: [[String]] = []
            var submitLockDepths: [Int] = []
            var cancelCount = 0
            var publishCount = 0

            let coordinator = BackgroundEventCoordinator(
                persisting: spy,
                diagnostics: logStore,
                submit: { requestedDueAt in
                    try AppDelegate.submitMissedEvent(
                        dueAt: requestedDueAt,
                        registered: testCase.registered,
                        submit: { request in
                            submitLockDepths.append(spy.lockDepth)
                            requestLogNames.append(logEventNames(logStore))
                            adapterRequests.append(request)
                            if let submitError = testCase.submitError {
                                throw submitError
                            }
                        }
                    )
                },
                cancel: {
                    cancelCount += 1
                },
                publish: { _ in
                    publishCount += 1
                }
            )

            let result = try coordinator.schedule(id: caseID, now: now)

            var expectedPending = base
            expectedPending.testEvent = TestExpenseEvent(
                id: caseID,
                dueAt: dueAt,
                amountMinor: Self.eventAmount,
                processedAt: nil
            )
            #expect(result == expectedPending)
            #expect(result.testEvent?.id == caseID)
            #expect(result.testEvent?.dueAt == dueAt)
            #expect(result.testEvent?.amountMinor == Self.eventAmount)
            #expect(result.testEvent?.processedAt == nil)
            #expect(result.expenses == base.expenses)
            #expect(try fileStore.loadSnapshot().snapshotOrNil() == expectedPending)
            #expect(spy.events == [.lockEnter, .load, .saveAttempt, .saveSuccess, .lockExit])
            #expect(spy.saveAttemptCount == 1)
            #expect(spy.saveSuccessCount == 1)
            #expect(spy.lockDepth == 0)
            #expect(cancelCount == 0)
            #expect(publishCount == 0)

            let entries = experimentEntries(logStore)
            if index == 0 {
                #expect(adapterRequests.count == 0)
                #expect(entries.map(\.event) == [Self.sEvent, Self.xEvent])
                #expect(entries.count == 2)
                checkCommonKnownEvent(entries[0], id: caseID, dueAt: dueAt, expectedSourceLabel: "назначение")
                #expect(submitLockDepths.isEmpty)
                #expect(entries[1].experimentId == caseID.uuidString)
                #expect(containsDateText(entries[1].resultText, dueAt))
                #expect(entries[1].resultText?.contains("registrationFailed") == true)
            } else {
                #expect(adapterRequests.count == 1)
                #expect(submitLockDepths == [0])
                if let request = adapterRequests.first {
                    #expect(request.identifier == expectedIdentifier)
                    #expect(request.earliestBeginDate == dueAt)
                }
                #expect(requestLogNames.count == 1)
                #expect(requestLogNames.first == [Self.sEvent])
                checkCommonKnownEvent(entries[0], id: caseID, dueAt: dueAt, expectedSourceLabel: "назначение")
                if index == 1 {
                    #expect(entries.map(\.event) == [Self.sEvent, Self.qEvent])
                    #expect(entries.count == 2)
                    checkCommonKnownEvent(entries[1], id: caseID, dueAt: dueAt, expectedSourceLabel: nil)
                } else {
                    #expect(entries.map(\.event) == [Self.sEvent, Self.xEvent])
                    #expect(entries.count == 2)
                    #expect(entries[1].experimentId == caseID.uuidString)
                    #expect(containsDateText(entries[1].resultText, dueAt))
                    #expect(entries[1].resultText?.contains("ZQX7771") == true)
                    #expect(entries[1].resultText?.contains("registrationFailed") != true)
                }
            }
        }
    }
}

private extension AppStateLoadResult {
    func snapshotOrNil() -> AppStateSnapshot? {
        if case .snapshot(let snapshot) = self {
            return snapshot
        }
        return nil
    }
}

private enum BackgroundSpyEvent: Equatable {
    case lockEnter
    case lockExit
    case load
    case saveAttempt
    case saveSuccess
}

private final class BackgroundSpyStore: AppStatePersisting {
    private let base: any AppStatePersisting
    var events: [BackgroundSpyEvent] = []
    var lockError: (any Error)?
    var saveError: (any Error)?
    private(set) var lockDepth = 0
    private(set) var saveAttemptCount = 0
    private(set) var saveSuccessCount = 0
    private(set) var loadCount = 0

    init(base: any AppStatePersisting) {
        self.base = base
    }

    func withLock<T>(_ body: () throws -> T) throws -> T {
        if let lockError {
            throw lockError
        }
        events.append(.lockEnter)
        lockDepth += 1
        defer {
            lockDepth -= 1
            events.append(.lockExit)
        }
        return try body()
    }

    func loadSnapshot() -> AppStateLoadResult {
        events.append(.load)
        loadCount += 1
        return base.loadSnapshot()
    }

    func saveSnapshot(_ snapshot: AppStateSnapshot) throws {
        events.append(.saveAttempt)
        saveAttemptCount += 1
        if let saveError {
            throw saveError
        }
        try base.saveSnapshot(snapshot)
        events.append(.saveSuccess)
        saveSuccessCount += 1
    }
}

private final class BackgroundEffectRecorder {
    var effectOrder: [String] = []
    var submitDates: [Date] = []
    var submitLogNames: [[String]] = []
    var published: [AppStateSnapshot] = []
    var publishLogNames: [[String]] = []
    var publishOnDisk: [AppStateSnapshot?] = []
    var publishLockDepths: [Int] = []
    var cancelLockDepths: [Int] = []
}

private final class BackgroundErrorBox {
    var error: (any Error)?
}

private final class BackgroundCompletionBox {
    var results: [Bool] = []
    var logNamesAtCompletion: [[String]] = []
}

private struct BackgroundTestEnvironment {
    let stateDir: URL
    let logDir: URL
    let fileStore: FileAppStateStore
    let spy: BackgroundSpyStore
    let logStore: FileDiagnosticLogStore
    let recorder: BackgroundEffectRecorder
    let submitErrorBox: BackgroundErrorBox
    let coordinator: BackgroundEventCoordinator

    var cancelCount: Int {
        recorder.cancelLockDepths.count
    }

    func experimentEntries() -> [DiagnosticEntry] {
        switch logStore.loadEntries() {
        case .empty:
            return []
        case .entries(let entries):
            return entries.filter { entry in
                [
                    "test_event_scheduled", "bg_request_submitted", "bg_request_failed",
                    "bg_task_started", "bg_task_finished", "test_event_processed",
                    "test_event_failed", "test_event_foreground_check",
                ].contains(entry.event)
            }
        case .failedRead:
            return []
        }
    }

    func cleanup() {
        try? FileManager.default.removeItem(at: stateDir)
        try? FileManager.default.removeItem(at: logDir)
    }
}
