import Foundation
import Testing
@testable import FinancePOC

@MainActor
struct MissedEventTests {
    private static let eventID = UUID(uuidString: "00000000-0000-4000-8000-000000000021")!
    private static let tSeconds = 1_700_000_000
    private static let dueSeconds = tSeconds + 180
    private static let eventAmount = 1_234

    private var tDate: Date { Date(timeIntervalSince1970: TimeInterval(Self.tSeconds)) }
    private var dueDate: Date { Date(timeIntervalSince1970: TimeInterval(Self.dueSeconds)) }

    private func date(_ seconds: Int) -> Date {
        Date(timeIntervalSince1970: TimeInterval(seconds))
    }

    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeBaseSnapshot(
        label: String = "stage21-base",
        initialBalanceMinor: Int = 750_000,
        expenses: [Expense]? = nil
    ) -> AppStateSnapshot {
        AppStateSnapshot(
            controlLabel: label,
            initialBalanceMinor: initialBalanceMinor,
            expenses: expenses ?? [
                Expense(
                    id: UUID(),
                    amountMinor: 2_500,
                    createdAt: Date(timeIntervalSince1970: TimeInterval(Self.tSeconds - 300))
                )
            ]
        )
    }

    private func makePendingSnapshot(base: AppStateSnapshot) -> AppStateSnapshot {
        var snapshot = base
        snapshot.testEvent = TestExpenseEvent(
            id: Self.eventID,
            dueAt: dueDate,
            amountMinor: Self.eventAmount,
            processedAt: nil
        )
        return snapshot
    }

    private func requireSnapshot(from store: any AppStatePersisting) throws -> AppStateSnapshot {
        guard case .snapshot(let snapshot) = store.loadSnapshot() else {
            throw HelperError.expectedSnapshot
        }
        return snapshot
    }

    private func isoEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private func balance(of snapshot: AppStateSnapshot) -> Int {
        ExpenseStore(snapshot: snapshot).balanceMinor
    }

    private func isAppStateInvalidData(_ error: any Error) -> Bool {
        guard let storeError = error as? AppStateStoreError, case .invalidData = storeError else {
            return false
        }
        return true
    }

    private func isBackupInvalidData(_ error: any Error) -> Bool {
        guard let importError = error as? BackupImportError, case .invalidData = importError else {
            return false
        }
        return true
    }

    private func expectAppStateError(
        _ kind: ExpectedStoreError,
        _ operation: () throws -> Void
    ) {
        do {
            try operation()
            Issue.record("Expected AppStateStoreError \(kind), but operation succeeded")
        } catch let error as AppStateStoreError {
            switch kind {
            case .busy:
                guard case .busy = error else {
                    Issue.record("Expected busy, got \(error)")
                    return
                }
            case .invalidData:
                guard case .invalidData = error else {
                    Issue.record("Expected invalidData, got \(error)")
                    return
                }
            case .unavailableState:
                guard case .unavailableState = error else {
                    Issue.record("Expected unavailableState, got \(error)")
                    return
                }
            }
        } catch {
            Issue.record("Expected AppStateStoreError \(kind), got \(error)")
        }
    }

    private func expectInvalidBackupData(_ operation: () throws -> Void) {
        do {
            try operation()
            Issue.record("Expected BackupImportError.invalidData, but operation succeeded")
        } catch let error as BackupImportError {
            #expect(isBackupInvalidData(error))
        } catch {
            Issue.record("Expected BackupImportError.invalidData, got \(error)")
        }
    }

    @Test func legacyStateAndBackup() throws {
        let stateDir = try makeTemporaryDirectory()
        let backupDir = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: stateDir)
            try? FileManager.default.removeItem(at: backupDir)
        }

        let expenseID = UUID()
        let createdAt = date(Self.tSeconds - 600)
        let exportedAt = date(Self.tSeconds - 60)
        let isoFormatter = ISO8601DateFormatter()
        let legacySnapshotJSON = """
        {"version":1,"controlLabel":"legacy-label","initialBalanceMinor":750000,"expenses":[{"id":"\(expenseID.uuidString)","amountMinor":4200,"createdAt":"\(isoFormatter.string(from: createdAt))"}]}
        """
        let legacyBackupJSON = """
        {"formatVersion":1,"exportedAt":"\(isoFormatter.string(from: exportedAt))","snapshot":\(legacySnapshotJSON)}
        """

        let stateURL = stateDir.appendingPathComponent("app-state.json")
        let backupURL = backupDir.appendingPathComponent("legacy-backup.json")
        try Data(legacySnapshotJSON.utf8).write(to: stateURL)
        try Data(legacyBackupJSON.utf8).write(to: backupURL)

        let expected = AppStateSnapshot(
            controlLabel: "legacy-label",
            initialBalanceMinor: 750_000,
            expenses: [Expense(id: expenseID, amountMinor: 4_200, createdAt: createdAt)]
        )

        let fileStore = FileAppStateStore(directoryURL: stateDir)
        let loadedState = try requireSnapshot(from: fileStore)
        #expect(loadedState == expected)
        #expect(loadedState.testEvent == nil)
        #expect(loadedState.hasConsistentTestEvent)

        let loadedBackup = try BackupFileReader().readAndValidate(at: backupURL)
        #expect(loadedBackup.formatVersion == 1)
        #expect(loadedBackup.snapshot == expected)
        #expect(loadedBackup.snapshot.testEvent == nil)

        let stateBytesBefore = try Data(contentsOf: stateURL)
        let backupBytesBefore = try Data(contentsOf: backupURL)
        let spy = RecordingStore(base: fileStore)
        let result = try MissedEventProcessor.run(
            .check,
            now: date(Self.dueSeconds + 500),
            persisting: spy,
            onCommit: spy.recordCommit
        )

        #expect(result == expected)
        #expect(result.testEvent == nil)
        #expect(spy.events == [.lockEnter, .load, .lockExit])
        #expect(spy.commits.isEmpty)
        #expect(spy.saveAttemptCount == 0)
        #expect(try Data(contentsOf: stateURL) == stateBytesBefore)
        #expect(try Data(contentsOf: backupURL) == backupBytesBefore)
    }

    @Test func schedulesOnlyOnce() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let fileStore = FileAppStateStore(directoryURL: directory)
        let base = makeBaseSnapshot()
        try fileStore.saveSnapshot(base)
        let spy = RecordingStore(base: fileStore)

        let scheduled = try MissedEventProcessor.run(
            .schedule,
            now: Date(timeIntervalSince1970: TimeInterval(Self.tSeconds) + 0.75),
            persisting: spy,
            onCommit: spy.recordCommit
        )

        let expectedEvent = TestExpenseEvent(
            id: Self.eventID,
            dueAt: dueDate,
            amountMinor: Self.eventAmount,
            processedAt: nil
        )
        var expected = base
        expected.testEvent = expectedEvent

        #expect(scheduled == expected)
        #expect(scheduled.testEvent?.id == Self.eventID)
        #expect(scheduled.testEvent?.id.uuidString == "00000000-0000-4000-8000-000000000021")
        #expect(scheduled.testEvent?.dueAt == dueDate)
        #expect(scheduled.testEvent?.amountMinor == Self.eventAmount)
        #expect(scheduled.testEvent?.processedAt == nil)
        #expect(scheduled.expenses == base.expenses)
        #expect(spy.events == [.lockEnter, .load, .saveAttempt, .saveSuccess, .lockExit, .commit])
        #expect(spy.commits == [expected])
        #expect(try requireSnapshot(from: fileStore) == expected)

        let stateURL = directory.appendingPathComponent("app-state.json")
        let bytesAfterSchedule = try Data(contentsOf: stateURL)
        let object = try JSONSerialization.jsonObject(with: bytesAfterSchedule) as? [String: Any]
        #expect(object?["testEvent"] != nil)

        spy.events.removeAll()
        let repeatedBefore = try MissedEventProcessor.run(
            .schedule,
            now: date(Self.tSeconds + 60),
            persisting: spy,
            onCommit: spy.recordCommit
        )
        #expect(repeatedBefore == expected)
        #expect(spy.events == [.lockEnter, .load, .lockExit])

        spy.events.removeAll()
        let repeatedAfter = try MissedEventProcessor.run(
            .schedule,
            now: date(Self.dueSeconds + 50),
            persisting: spy,
            onCommit: spy.recordCommit
        )
        #expect(repeatedAfter == expected)
        #expect(repeatedAfter.testEvent?.dueAt == dueDate)
        #expect(repeatedAfter.testEvent?.processedAt == nil)
        #expect(repeatedAfter.expenses.filter { $0.id == Self.eventID }.isEmpty)
        #expect(spy.events == [.lockEnter, .load, .lockExit])
        #expect(spy.commits == [expected])
        #expect(spy.saveAttemptCount == 1)
        #expect(spy.saveSuccessCount == 1)
        #expect(try Data(contentsOf: stateURL) == bytesAfterSchedule)
    }

    @Test func beforeDeadline() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let fileStore = FileAppStateStore(directoryURL: directory)
        let pending = makePendingSnapshot(base: makeBaseSnapshot())
        #expect(pending.hasConsistentTestEvent)
        try fileStore.saveSnapshot(pending)

        let stateURL = directory.appendingPathComponent("app-state.json")
        let bytesBefore = try Data(contentsOf: stateURL)
        let spy = RecordingStore(base: fileStore)
        let result = try MissedEventProcessor.run(
            .check,
            now: Date(timeIntervalSince1970: TimeInterval(Self.dueSeconds) - 0.1),
            persisting: spy,
            onCommit: spy.recordCommit
        )

        #expect(result == pending)
        #expect(result.testEvent?.processedAt == nil)
        #expect(result.expenses.filter { $0.id == Self.eventID }.isEmpty)
        #expect(spy.events == [.lockEnter, .load, .lockExit])
        #expect(spy.commits.isEmpty)
        #expect(spy.saveAttemptCount == 0)
        #expect(try Data(contentsOf: stateURL) == bytesBefore)
    }

    @Test func atDeadline() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let fileStore = FileAppStateStore(directoryURL: directory)
        let pending = makePendingSnapshot(base: makeBaseSnapshot())
        try fileStore.saveSnapshot(pending)
        let previousBalance = balance(of: pending)

        let spy = RecordingStore(base: fileStore)
        let result = try MissedEventProcessor.run(
            .check,
            now: dueDate,
            persisting: spy,
            onCommit: spy.recordCommit
        )

        var expected = pending
        expected.testEvent?.processedAt = dueDate
        expected.expenses.append(
            Expense(id: Self.eventID, amountMinor: Self.eventAmount, createdAt: dueDate)
        )

        #expect(result == expected)
        #expect(result.testEvent?.processedAt == dueDate)
        #expect(result.testEvent?.dueAt == dueDate)
        #expect(result.hasConsistentTestEvent)
        #expect(result.expenses.last?.id == Self.eventID)
        #expect(result.expenses.last?.amountMinor == Self.eventAmount)
        #expect(result.expenses.last?.createdAt == dueDate)
        #expect(result.expenses.filter { $0.id == Self.eventID }.count == 1)
        #expect(balance(of: result) == previousBalance - Self.eventAmount)
        #expect(spy.events == [.lockEnter, .load, .saveAttempt, .saveSuccess, .lockExit, .commit])
        #expect(spy.commits == [expected])
        #expect(try requireSnapshot(from: fileStore) == expected)
    }

    @Test func lateLaunchAndReactivation() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let unrelated = [
            Expense(id: UUID(), amountMinor: 4_000, createdAt: date(Self.tSeconds - 500)),
            Expense(id: UUID(), amountMinor: 1_100, createdAt: date(Self.tSeconds - 200))
        ]
        let base = makeBaseSnapshot(
            label: "launch-label",
            initialBalanceMinor: 640_000,
            expenses: unrelated
        )
        let pending = makePendingSnapshot(base: base)
        let writerStore = FileAppStateStore(directoryURL: directory)
        try writerStore.saveSnapshot(pending)

        let secondInstance = FileAppStateStore(directoryURL: directory)
        let spy = RecordingStore(base: secondInstance)
        let lateNow = Date(timeIntervalSince1970: TimeInterval(Self.dueSeconds + 601) + 0.9)
        let processedAt = date(Self.dueSeconds + 601)

        let result = try MissedEventProcessor.run(
            .check,
            now: lateNow,
            persisting: spy,
            onCommit: spy.recordCommit
        )

        var expected = pending
        expected.testEvent?.processedAt = processedAt
        expected.expenses.append(
            Expense(id: Self.eventID, amountMinor: Self.eventAmount, createdAt: dueDate)
        )

        #expect(result == expected)
        #expect(result.testEvent?.dueAt == dueDate)
        #expect(result.testEvent?.processedAt == processedAt)
        #expect(result.testEvent?.processedAt != lateNow)
        #expect(result.expenses.last?.createdAt == dueDate)
        #expect(result.controlLabel == base.controlLabel)
        #expect(Array(result.expenses.dropLast()) == unrelated)
        #expect(spy.events == [.lockEnter, .load, .saveAttempt, .saveSuccess, .lockExit, .commit])
        #expect(spy.commits == [expected])

        let reread = try requireSnapshot(from: FileAppStateStore(directoryURL: directory))
        #expect(reread == expected)
        #expect(result.expenses.filter { $0.id == Self.eventID }.count == 1)

        spy.events.removeAll()
        let repeatedCheck = try MissedEventProcessor.run(
            .check,
            now: date(Self.dueSeconds + 700),
            persisting: spy,
            onCommit: spy.recordCommit
        )
        #expect(repeatedCheck == expected)
        #expect(spy.events == [.lockEnter, .load, .lockExit])

        spy.events.removeAll()
        let repeatedSchedule = try MissedEventProcessor.run(
            .schedule,
            now: date(Self.dueSeconds + 800),
            persisting: spy,
            onCommit: spy.recordCommit
        )
        #expect(repeatedSchedule == expected)
        #expect(repeatedSchedule.testEvent?.processedAt == processedAt)
        #expect(repeatedSchedule.expenses.filter { $0.id == Self.eventID }.count == 1)
        #expect(spy.events == [.lockEnter, .load, .lockExit])
        #expect(spy.commits == [expected])
        #expect(spy.saveAttemptCount == 1)
        #expect(try requireSnapshot(from: secondInstance) == expected)
    }

    @Test func unavailableStateDoesNotCommit() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let stateURL = directory.appendingPathComponent("app-state.json")

        for (action, label) in [(MissedEventProcessor.Action.schedule, "schedule"), (MissedEventProcessor.Action.check, "check")] {
            let busyBaseDir = directory.appendingPathComponent("busy-\(label)", isDirectory: true)
            try FileManager.default.createDirectory(at: busyBaseDir, withIntermediateDirectories: true)
            let busyBaseStore = FileAppStateStore(directoryURL: busyBaseDir)
            let base = makeBaseSnapshot()
            try busyBaseStore.saveSnapshot(base)
            let busySpy = RecordingStore(base: busyBaseStore)
            busySpy.lockError = AppStateStoreError.busy

            expectAppStateError(.busy) {
                _ = try MissedEventProcessor.run(
                    action,
                    now: date(Self.dueSeconds + 10),
                    persisting: busySpy,
                    onCommit: busySpy.recordCommit
                )
            }
            #expect(!busySpy.events.contains(.load))
            #expect(!busySpy.events.contains(.saveAttempt))
            #expect(busySpy.saveAttemptCount == 0)
            #expect(busySpy.commits.isEmpty)
            #expect(busySpy.lockDepth == 0)
            #expect(try requireSnapshot(from: busyBaseStore) == base)

            let emptyDir = directory.appendingPathComponent("empty-\(label)", isDirectory: true)
            try FileManager.default.createDirectory(at: emptyDir, withIntermediateDirectories: true)
            let emptySpy = RecordingStore(base: FileAppStateStore(directoryURL: emptyDir))
            expectAppStateError(.unavailableState) {
                _ = try MissedEventProcessor.run(
                    action,
                    now: date(Self.dueSeconds + 10),
                    persisting: emptySpy,
                    onCommit: emptySpy.recordCommit
                )
            }
            #expect(emptySpy.events == [.lockEnter, .load, .lockExit])
            #expect(emptySpy.commits.isEmpty)
            #expect(emptySpy.saveAttemptCount == 0)
            #expect(emptySpy.lockDepth == 0)
            #expect(!FileManager.default.fileExists(atPath: emptyDir.appendingPathComponent("app-state.json").path))

            let readErrorDir = directory.appendingPathComponent("read-\(label)", isDirectory: true)
            try FileManager.default.createDirectory(at: readErrorDir, withIntermediateDirectories: true)
            let readBaseStore = FileAppStateStore(directoryURL: readErrorDir)
            try readBaseStore.saveSnapshot(base)
            let readSpy = RecordingStore(base: readBaseStore)
            readSpy.loadOverride = .failedRead(StubFailure.readFailed)

            do {
                _ = try MissedEventProcessor.run(
                    action,
                    now: date(Self.dueSeconds + 10),
                    persisting: readSpy,
                    onCommit: readSpy.recordCommit
                )
                Issue.record("Expected StubFailure.readFailed")
            } catch let error as StubFailure {
                #expect(error == .readFailed)
            } catch {
                Issue.record("Expected original read error, got \(error)")
            }
            #expect(readSpy.events == [.lockEnter, .load, .lockExit])
            #expect(readSpy.commits.isEmpty)
            #expect(readSpy.saveAttemptCount == 0)
            #expect(readSpy.lockDepth == 0)
            #expect(try requireSnapshot(from: readBaseStore) == base)
        }
        #expect(!FileManager.default.fileExists(atPath: stateURL.path))
    }

    @Test func failedWriteCanRetry() throws {
        let scheduleDir = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: scheduleDir) }

        let scheduleStore = FileAppStateStore(directoryURL: scheduleDir)
        let base = makeBaseSnapshot(label: "retry-schedule")
        try scheduleStore.saveSnapshot(base)
        let scheduleURL = scheduleDir.appendingPathComponent("app-state.json")
        let scheduleBytesBefore = try Data(contentsOf: scheduleURL)

        let scheduleSpy = RecordingStore(base: scheduleStore)
        scheduleSpy.saveError = StubFailure.writeFailed
        do {
            _ = try MissedEventProcessor.run(
                .schedule,
                now: Date(timeIntervalSince1970: TimeInterval(Self.tSeconds) + 0.75),
                persisting: scheduleSpy,
                onCommit: scheduleSpy.recordCommit
            )
            Issue.record("Expected schedule save failure")
        } catch let error as StubFailure {
            #expect(error == .writeFailed)
        } catch {
            Issue.record("Unexpected schedule error: \(error)")
        }

        #expect(scheduleSpy.events == [.lockEnter, .load, .saveAttempt, .lockExit])
        #expect(scheduleSpy.saveAttemptCount == 1)
        #expect(scheduleSpy.saveSuccessCount == 0)
        #expect(scheduleSpy.commits.isEmpty)
        #expect(scheduleSpy.lockDepth == 0)
        #expect(try Data(contentsOf: scheduleURL) == scheduleBytesBefore)
        #expect(try requireSnapshot(from: scheduleStore) == base)

        scheduleSpy.saveError = nil
        scheduleSpy.events.removeAll()
        let scheduled = try MissedEventProcessor.run(
            .schedule,
            now: Date(timeIntervalSince1970: TimeInterval(Self.tSeconds) + 0.75),
            persisting: scheduleSpy,
            onCommit: scheduleSpy.recordCommit
        )
        var expectedScheduled = base
        expectedScheduled.testEvent = TestExpenseEvent(
            id: Self.eventID,
            dueAt: dueDate,
            amountMinor: Self.eventAmount,
            processedAt: nil
        )
        #expect(scheduled == expectedScheduled)
        #expect(scheduleSpy.events == [.lockEnter, .load, .saveAttempt, .saveSuccess, .lockExit, .commit])
        #expect(scheduleSpy.saveAttemptCount == 2)
        #expect(scheduleSpy.saveSuccessCount == 1)
        #expect(scheduleSpy.commits == [expectedScheduled])
        #expect(scheduleSpy.lockDepth == 0)
        #expect(try requireSnapshot(from: scheduleStore) == expectedScheduled)

        let checkDir = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: checkDir) }
        let checkStore = FileAppStateStore(directoryURL: checkDir)
        let pending = makePendingSnapshot(base: makeBaseSnapshot(label: "retry-check"))
        try checkStore.saveSnapshot(pending)
        let checkURL = checkDir.appendingPathComponent("app-state.json")
        let checkBytesBefore = try Data(contentsOf: checkURL)

        let checkSpy = RecordingStore(base: checkStore)
        checkSpy.saveError = StubFailure.writeFailed
        do {
            _ = try MissedEventProcessor.run(
                .check,
                now: date(Self.dueSeconds + 50),
                persisting: checkSpy,
                onCommit: checkSpy.recordCommit
            )
            Issue.record("Expected check save failure")
        } catch let error as StubFailure {
            #expect(error == .writeFailed)
        } catch {
            Issue.record("Unexpected check error: \(error)")
        }

        #expect(checkSpy.events == [.lockEnter, .load, .saveAttempt, .lockExit])
        #expect(checkSpy.saveAttemptCount == 1)
        #expect(checkSpy.saveSuccessCount == 0)
        #expect(checkSpy.commits.isEmpty)
        #expect(checkSpy.lockDepth == 0)
        #expect(try Data(contentsOf: checkURL) == checkBytesBefore)
        #expect(try requireSnapshot(from: checkStore) == pending)

        checkSpy.saveError = nil
        checkSpy.events.removeAll()
        let checked = try MissedEventProcessor.run(
            .check,
            now: date(Self.dueSeconds + 50),
            persisting: checkSpy,
            onCommit: checkSpy.recordCommit
        )
        var expectedChecked = pending
        expectedChecked.testEvent?.processedAt = date(Self.dueSeconds + 50)
        expectedChecked.expenses.append(
            Expense(id: Self.eventID, amountMinor: Self.eventAmount, createdAt: dueDate)
        )
        #expect(checked == expectedChecked)
        #expect(checkSpy.events == [.lockEnter, .load, .saveAttempt, .saveSuccess, .lockExit, .commit])
        #expect(checkSpy.saveAttemptCount == 2)
        #expect(checkSpy.saveSuccessCount == 1)
        #expect(checkSpy.commits == [expectedChecked])
        #expect(checkSpy.lockDepth == 0)
        #expect(try requireSnapshot(from: checkStore) == expectedChecked)
    }

    @Test func rejectsConflictsAndOverflow() throws {
        let occupiedDir = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: occupiedDir) }
        let occupiedStore = FileAppStateStore(directoryURL: occupiedDir)
        var occupiedBase = makeBaseSnapshot(label: "occupied-id")
        occupiedBase.expenses.append(
            Expense(id: Self.eventID, amountMinor: Self.eventAmount, createdAt: date(Self.tSeconds - 50))
        )
        #expect(occupiedBase.hasConsistentTestEvent)
        try occupiedStore.saveSnapshot(occupiedBase)
        let occupiedURL = occupiedDir.appendingPathComponent("app-state.json")
        let occupiedBytes = try Data(contentsOf: occupiedURL)

        let occupiedSpy = RecordingStore(base: occupiedStore)
        expectAppStateError(.invalidData) {
            _ = try MissedEventProcessor.run(
                .schedule,
                now: date(Self.tSeconds),
                persisting: occupiedSpy,
                onCommit: occupiedSpy.recordCommit
            )
        }
        #expect(occupiedSpy.events == [.lockEnter, .load, .lockExit])
        #expect(occupiedSpy.saveAttemptCount == 0)
        #expect(occupiedSpy.commits.isEmpty)
        #expect(occupiedSpy.lockDepth == 0)
        #expect(try Data(contentsOf: occupiedURL) == occupiedBytes)
        #expect(try requireSnapshot(from: occupiedStore) == occupiedBase)

        let pendingConflictDir = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: pendingConflictDir) }
        var conflictSnapshot = makePendingSnapshot(base: makeBaseSnapshot(label: "pending-conflict"))
        conflictSnapshot.expenses.append(
            Expense(id: Self.eventID, amountMinor: Self.eventAmount, createdAt: dueDate)
        )
        #expect(!conflictSnapshot.hasConsistentTestEvent)
        try isoEncoder().encode(conflictSnapshot).write(
            to: pendingConflictDir.appendingPathComponent("app-state.json")
        )
        let conflictURL = pendingConflictDir.appendingPathComponent("app-state.json")
        let conflictBytes = try Data(contentsOf: conflictURL)
        let conflictBaseStore = FileAppStateStore(directoryURL: pendingConflictDir)
        let conflictSpy = RecordingStore(base: conflictBaseStore)
        conflictSpy.loadOverride = .snapshot(conflictSnapshot)

        expectAppStateError(.invalidData) {
            _ = try MissedEventProcessor.run(
                .check,
                now: date(Self.dueSeconds + 10),
                persisting: conflictSpy,
                onCommit: conflictSpy.recordCommit
            )
        }
        #expect(conflictSpy.events == [.lockEnter, .load, .lockExit])
        #expect(conflictSpy.saveAttemptCount == 0)
        #expect(conflictSpy.commits.isEmpty)
        #expect(conflictSpy.lockDepth == 0)
        #expect(try Data(contentsOf: conflictURL) == conflictBytes)

        let unrelated = Expense(id: UUID(), amountMinor: 1_000, createdAt: date(Self.tSeconds - 100))
        let sumOverflow = makePendingSnapshot(
            base: makeBaseSnapshot(
                label: "sum-overflow",
                initialBalanceMinor: 1_000_000,
                expenses: [Expense(id: UUID(), amountMinor: Int.max - 500 - 1_000, createdAt: date(Self.tSeconds - 200)), unrelated]
            )
        )
        #expect(sumOverflow.hasConsistentTestEvent)

        let subtractionUnderflow = makePendingSnapshot(
            base: makeBaseSnapshot(
                label: "subtraction-underflow",
                initialBalanceMinor: Int.min + 1_000,
                expenses: [unrelated]
            )
        )
        #expect(subtractionUnderflow.hasConsistentTestEvent)

        let exactIntMinBalance = makePendingSnapshot(
            base: makeBaseSnapshot(
                label: "int-min-balance",
                initialBalanceMinor: Int.min + 1_000 + Self.eventAmount,
                expenses: [unrelated]
            )
        )
        #expect(exactIntMinBalance.hasConsistentTestEvent)

        for snapshot in [sumOverflow, subtractionUnderflow, exactIntMinBalance] {
            let dir = try makeTemporaryDirectory()
            defer { try? FileManager.default.removeItem(at: dir) }
            let store = FileAppStateStore(directoryURL: dir)
            try store.saveSnapshot(snapshot)
            let url = dir.appendingPathComponent("app-state.json")
            let bytesBefore = try Data(contentsOf: url)
            let spy = RecordingStore(base: store)

            expectAppStateError(.invalidData) {
                _ = try MissedEventProcessor.run(
                    .check,
                    now: date(Self.dueSeconds + 10),
                    persisting: spy,
                    onCommit: spy.recordCommit
                )
            }
            #expect(spy.events == [.lockEnter, .load, .lockExit])
            #expect(spy.saveAttemptCount == 0)
            #expect(spy.commits.isEmpty)
            #expect(spy.lockDepth == 0)
            #expect(try Data(contentsOf: url) == bytesBefore)
            #expect(try requireSnapshot(from: store) == snapshot)
        }
    }

    @Test func otherWritersPreserveEvent() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let fileStore = FileAppStateStore(directoryURL: directory)
        let baseExpense = Expense(id: UUID(), amountMinor: 10_000, createdAt: date(Self.tSeconds - 400))
        let base = makeBaseSnapshot(
            label: "writers-label",
            initialBalanceMinor: 1_000_000,
            expenses: [baseExpense]
        )
        try fileStore.saveSnapshot(base)
        #expect(ExpenseStore().testEvent == nil)
        #expect(ExpenseStore(snapshot: base).testEvent == nil)

        var runCommits: [AppStateSnapshot] = []
        let scheduled = try MissedEventProcessor.run(
            .schedule,
            now: tDate,
            persisting: fileStore,
            onCommit: { runCommits.append($0) }
        )
        let pendingEvent = TestExpenseEvent(
            id: Self.eventID,
            dueAt: dueDate,
            amountMinor: Self.eventAmount,
            processedAt: nil
        )
        #expect(scheduled.testEvent == pendingEvent)
        #expect(runCommits.count == 1)

        let formExpense = Expense(id: UUID(), amountMinor: 2_500, createdAt: date(Self.tSeconds - 120))
        let formStore = try AddExpensePersistence.persistNewExpense(
            expense: formExpense,
            persisting: fileStore
        )
        #expect(formStore.testEvent == pendingEvent)
        #expect(formStore.appStateSnapshot().testEvent == pendingEvent)
        #expect(try requireSnapshot(from: fileStore).testEvent == pendingEvent)

        let quickID = UUID()
        let quickExpense = try QuickExpenseSaving.saveExpense(
            id: quickID,
            title: "команда/виджет",
            amountMinor: 3_400,
            persisting: fileStore,
            diagnostics: nil
        )
        #expect(quickExpense.id == quickID)
        #expect(quickExpense.amountMinor == 3_400)
        #expect(try requireSnapshot(from: fileStore).testEvent == pendingEvent)

        let processedAt = date(Self.dueSeconds + 5)
        let caughtUp = try MissedEventProcessor.run(
            .check,
            now: processedAt,
            persisting: fileStore,
            onCommit: { runCommits.append($0) }
        )
        let processedEvent = TestExpenseEvent(
            id: Self.eventID,
            dueAt: dueDate,
            amountMinor: Self.eventAmount,
            processedAt: processedAt
        )
        #expect(caughtUp.testEvent == processedEvent)
        #expect(runCommits.count == 2)

        let laterExpense = Expense(id: UUID(), amountMinor: 777, createdAt: date(Self.tSeconds + 700))
        let laterStore = try AddExpensePersistence.persistNewExpense(
            expense: laterExpense,
            persisting: fileStore
        )
        #expect(laterStore.testEvent == processedEvent)

        let freshReader = FileAppStateStore(directoryURL: directory)
        let reloaded = try requireSnapshot(from: freshReader)
        let expectedIDs = [baseExpense.id, formExpense.id, quickID, Self.eventID, laterExpense.id]
        #expect(reloaded.testEvent == processedEvent)
        #expect(reloaded.hasConsistentTestEvent)
        #expect(reloaded.controlLabel == base.controlLabel)
        #expect(reloaded.initialBalanceMinor == base.initialBalanceMinor)
        #expect(reloaded.expenses.map(\.id) == expectedIDs)
        for id in expectedIDs {
            #expect(reloaded.expenses.filter { $0.id == id }.count == 1)
        }
        #expect(reloaded.expenses.last?.id == laterExpense.id)
        let eventExpense = reloaded.expenses.first { $0.id == Self.eventID }
        #expect(eventExpense?.amountMinor == Self.eventAmount)
        #expect(eventExpense?.createdAt == dueDate)
        #expect(reloaded.expenses.first(where: { $0.id == baseExpense.id })?.amountMinor == baseExpense.amountMinor)
        #expect(reloaded.expenses.first(where: { $0.id == formExpense.id })?.amountMinor == formExpense.amountMinor)
        #expect(reloaded.expenses.first(where: { $0.id == quickID })?.amountMinor == quickExpense.amountMinor)
        #expect(reloaded.expenses.first(where: { $0.id == laterExpense.id })?.amountMinor == laterExpense.amountMinor)
        let expectedTotal = baseExpense.amountMinor + formExpense.amountMinor + quickExpense.amountMinor + Self.eventAmount + laterExpense.amountMinor
        #expect(reloaded.expenses.reduce(0) { $0 + $1.amountMinor } == expectedTotal)
        #expect(balance(of: reloaded) == base.initialBalanceMinor - expectedTotal)
    }

    @Test func restoredProcessedEventStaysProcessed() throws {
        let exportDir = try makeTemporaryDirectory()
        let stateDir = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: exportDir)
            try? FileManager.default.removeItem(at: stateDir)
        }

        let originalDue = dueDate
        let originalProcessed = date(Self.dueSeconds + 42)
        var processedSnapshot = makeBaseSnapshot(
            label: "processed-backup-label",
            initialBalanceMinor: 500_000,
            expenses: [
                Expense(id: UUID(), amountMinor: 7_000, createdAt: date(Self.tSeconds - 50)),
                Expense(id: Self.eventID, amountMinor: Self.eventAmount, createdAt: originalDue)
            ]
        )
        processedSnapshot.testEvent = TestExpenseEvent(
            id: Self.eventID,
            dueAt: originalDue,
            amountMinor: Self.eventAmount,
            processedAt: originalProcessed
        )
        #expect(processedSnapshot.hasConsistentTestEvent)

        let exportedAt = date(Self.dueSeconds + 60)
        let backupURL = try BackupFolderWriter().write(
            BackupFile(exportedAt: exportedAt, snapshot: processedSnapshot),
            to: exportDir
        )

        let fileStore = FileAppStateStore(directoryURL: stateDir)
        let otherBase = makeBaseSnapshot(label: "other-target-label", initialBalanceMinor: 222_000)
        try fileStore.saveSnapshot(otherBase)
        let targetSpy = RecordingStore(base: fileStore)
        let targetURL = stateDir.appendingPathComponent("app-state.json")
        let targetBytesBefore = try Data(contentsOf: targetURL)

        var outcomes: [BackupImportOutcome] = []
        let flow = BackupImportFlow(onFinish: { outcomes.append($0) })
        flow.filePicked([backupURL])

        #expect(outcomes.count == 1)
        guard case .previewed(let summary)? = outcomes.first else {
            Issue.record("Expected .previewed outcome")
            return
        }
        #expect(summary.expenseCount == processedSnapshot.expenses.count)
        #expect(summary.exportedAt == exportedAt)
        #expect(targetSpy.saveAttemptCount == 0)
        #expect(targetSpy.events.isEmpty)
        #expect(try Data(contentsOf: targetURL) == targetBytesBefore)
        #expect(try requireSnapshot(from: fileStore) == otherBase)

        flow.restoreConfirmed(persisting: targetSpy)
        #expect(outcomes.count == 2)
        guard case .restored(let restored)? = outcomes.last else {
            Issue.record("Expected .restored outcome")
            return
        }
        #expect(restored == processedSnapshot)
        #expect(targetSpy.saveAttemptCount == 1)
        #expect(targetSpy.saveSuccessCount == 1)
        #expect(targetSpy.savesOutsideLock == 0)
        #expect(targetSpy.lockDepth == 0)
        if let saveIndex = targetSpy.events.firstIndex(of: .saveSuccess),
           let exitIndex = targetSpy.events.lastIndex(of: .lockExit) {
            #expect(saveIndex < exitIndex)
        } else {
            Issue.record("Expected saveSuccess inside lock with subsequent lockExit")
        }
        #expect(try requireSnapshot(from: fileStore) == processedSnapshot)

        let restoredBytes = try Data(contentsOf: targetURL)
        targetSpy.events.removeAll()
        targetSpy.commits.removeAll()

        let firstCheck = try MissedEventProcessor.run(
            .check,
            now: date(Self.dueSeconds + 100),
            persisting: targetSpy,
            onCommit: targetSpy.recordCommit
        )
        #expect(firstCheck == processedSnapshot)
        #expect(targetSpy.events == [.lockEnter, .load, .lockExit])
        #expect(targetSpy.commits.isEmpty)

        targetSpy.events.removeAll()
        let secondCheck = try MissedEventProcessor.run(
            .check,
            now: date(Self.dueSeconds + 500),
            persisting: targetSpy,
            onCommit: targetSpy.recordCommit
        )
        #expect(secondCheck == processedSnapshot)
        #expect(secondCheck.testEvent?.processedAt == originalProcessed)
        #expect(secondCheck.testEvent?.dueAt == originalDue)
        #expect(secondCheck.expenses.filter { $0.id == Self.eventID }.count == 1)
        #expect(secondCheck.expenses.first { $0.id == Self.eventID }?.createdAt == originalDue)
        #expect(targetSpy.events == [.lockEnter, .load, .lockExit])
        #expect(targetSpy.commits.isEmpty)
        #expect(targetSpy.saveAttemptCount == 1)
        #expect(try Data(contentsOf: targetURL) == restoredBytes)
    }

    @Test func restoredPendingEventKeepsDeadline() throws {
        let exportDir = try makeTemporaryDirectory()
        let stateDir = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: exportDir)
            try? FileManager.default.removeItem(at: stateDir)
        }

        let pendingSnapshot = makePendingSnapshot(
            base: makeBaseSnapshot(label: "pending-backup-label", initialBalanceMinor: 300_000)
        )
        #expect(pendingSnapshot.hasConsistentTestEvent)
        let exportedAt = date(Self.tSeconds + 30)
        let backupURL = try BackupFolderWriter().write(
            BackupFile(exportedAt: exportedAt, snapshot: pendingSnapshot),
            to: exportDir
        )

        let fileStore = FileAppStateStore(directoryURL: stateDir)
        let otherBase = makeBaseSnapshot(label: "pending-target-before", initialBalanceMinor: 100_000)
        try fileStore.saveSnapshot(otherBase)

        var outcomes: [BackupImportOutcome] = []
        let flow = BackupImportFlow(onFinish: { outcomes.append($0) })
        flow.filePicked([backupURL])
        guard case .previewed? = outcomes.last else {
            Issue.record("Expected previewed for pending backup")
            return
        }
        #expect(try requireSnapshot(from: fileStore) == otherBase)

        flow.restoreConfirmed(persisting: fileStore)
        #expect(outcomes.count == 2)
        guard case .restored(let restored)? = outcomes.last else {
            Issue.record("Expected restored for pending backup")
            return
        }
        #expect(restored == pendingSnapshot)
        #expect(try requireSnapshot(from: fileStore) == pendingSnapshot)

        let spy = RecordingStore(base: fileStore)
        let beforeDeadline = try MissedEventProcessor.run(
            .check,
            now: Date(timeIntervalSince1970: TimeInterval(Self.dueSeconds) - 0.5),
            persisting: spy,
            onCommit: spy.recordCommit
        )
        #expect(beforeDeadline == pendingSnapshot)
        #expect(beforeDeadline.expenses.filter { $0.id == Self.eventID }.isEmpty)
        #expect(spy.events == [.lockEnter, .load, .lockExit])
        #expect(spy.commits.isEmpty)

        spy.events.removeAll()
        let afterNow = date(Self.dueSeconds + 30)
        let afterDeadline = try MissedEventProcessor.run(
            .check,
            now: afterNow,
            persisting: spy,
            onCommit: spy.recordCommit
        )
        var expected = pendingSnapshot
        expected.testEvent?.processedAt = afterNow
        expected.expenses.append(
            Expense(id: Self.eventID, amountMinor: Self.eventAmount, createdAt: dueDate)
        )
        #expect(afterDeadline == expected)
        #expect(afterDeadline.testEvent?.dueAt == dueDate)
        #expect(afterDeadline.testEvent?.processedAt == afterNow)
        #expect(afterDeadline.expenses.filter { $0.id == Self.eventID }.count == 1)
        #expect(afterDeadline.expenses.last?.id == Self.eventID)
        #expect(afterDeadline.expenses.last?.createdAt == dueDate)
        #expect(balance(of: afterDeadline) == balance(of: pendingSnapshot) - Self.eventAmount)
        #expect(spy.events == [.lockEnter, .load, .saveAttempt, .saveSuccess, .lockExit, .commit])
        #expect(spy.commits == [expected])
        #expect(try requireSnapshot(from: fileStore) == expected)
    }

    @Test func rejectsInconsistentEvent() throws {
        let rootDir = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: rootDir) }

        let unrelated = Expense(id: UUID(), amountMinor: 2_000, createdAt: date(Self.tSeconds - 400))
        let goodSnapshot = makeBaseSnapshot(
            label: "valid-before-invalid",
            initialBalanceMinor: 800_000,
            expenses: [unrelated]
        )
        let baseForInvalid = makeBaseSnapshot(
            label: "invalid-event",
            initialBalanceMinor: 800_000,
            expenses: [unrelated]
        )

        var invalidSnapshots: [AppStateSnapshot] = []

        var pendingWithRecord = baseForInvalid
        pendingWithRecord.testEvent = TestExpenseEvent(
            id: Self.eventID, dueAt: dueDate, amountMinor: Self.eventAmount, processedAt: nil
        )
        pendingWithRecord.expenses.append(
            Expense(id: Self.eventID, amountMinor: Self.eventAmount, createdAt: dueDate)
        )
        invalidSnapshots.append(pendingWithRecord)

        var processedWithoutRecord = baseForInvalid
        processedWithoutRecord.testEvent = TestExpenseEvent(
            id: Self.eventID, dueAt: dueDate, amountMinor: Self.eventAmount, processedAt: dueDate
        )
        invalidSnapshots.append(processedWithoutRecord)

        var processedWrongAmount = baseForInvalid
        processedWrongAmount.testEvent = TestExpenseEvent(
            id: Self.eventID, dueAt: dueDate, amountMinor: Self.eventAmount, processedAt: dueDate
        )
        processedWrongAmount.expenses.append(
            Expense(id: Self.eventID, amountMinor: Self.eventAmount + 100, createdAt: dueDate)
        )
        invalidSnapshots.append(processedWrongAmount)

        var processedWrongDate = baseForInvalid
        processedWrongDate.testEvent = TestExpenseEvent(
            id: Self.eventID,
            dueAt: dueDate,
            amountMinor: Self.eventAmount,
            processedAt: date(Self.dueSeconds + 120)
        )
        processedWrongDate.expenses.append(
            Expense(id: Self.eventID, amountMinor: Self.eventAmount, createdAt: date(Self.dueSeconds + 60))
        )
        invalidSnapshots.append(processedWrongDate)

        var processedBeforeDue = baseForInvalid
        processedBeforeDue.testEvent = TestExpenseEvent(
            id: Self.eventID,
            dueAt: dueDate,
            amountMinor: Self.eventAmount,
            processedAt: date(Self.dueSeconds - 60)
        )
        processedBeforeDue.expenses.append(
            Expense(id: Self.eventID, amountMinor: Self.eventAmount, createdAt: dueDate)
        )
        invalidSnapshots.append(processedBeforeDue)

        var zeroAmount = baseForInvalid
        zeroAmount.testEvent = TestExpenseEvent(
            id: Self.eventID, dueAt: dueDate, amountMinor: 0, processedAt: nil
        )
        invalidSnapshots.append(zeroAmount)

        #expect(invalidSnapshots.count == 6)
        for snapshot in invalidSnapshots {
            #expect(!snapshot.hasConsistentTestEvent)
        }

        for (index, invalidSnapshot) in invalidSnapshots.enumerated() {
            let caseDir = rootDir.appendingPathComponent("case-\(index)", isDirectory: true)
            try FileManager.default.createDirectory(at: caseDir, withIntermediateDirectories: true)
            let stateURL = caseDir.appendingPathComponent("app-state.json")
            let fileStore = FileAppStateStore(directoryURL: caseDir)

            try fileStore.saveSnapshot(goodSnapshot)
            let goodBytes = try Data(contentsOf: stateURL)

            expectAppStateError(.invalidData) {
                try fileStore.saveSnapshot(invalidSnapshot)
            }
            #expect(try Data(contentsOf: stateURL) == goodBytes)
            #expect(try requireSnapshot(from: fileStore) == goodSnapshot)

            try isoEncoder().encode(invalidSnapshot).write(to: stateURL)
            let invalidBytes = try Data(contentsOf: stateURL)
            guard case .failedRead(let readError) = fileStore.loadSnapshot() else {
                Issue.record("Expected failedRead for invalid case \(index)")
                continue
            }
            #expect(isAppStateInvalidData(readError))
            #expect(try Data(contentsOf: stateURL) == invalidBytes)

            let loadSpy = RecordingStore(base: fileStore)
            expectAppStateError(.invalidData) {
                _ = try MissedEventProcessor.run(
                    .check,
                    now: date(Self.dueSeconds + 10),
                    persisting: loadSpy,
                    onCommit: loadSpy.recordCommit
                )
            }
            #expect(loadSpy.commits.isEmpty)
            #expect(loadSpy.saveAttemptCount == 0)
            #expect(try Data(contentsOf: stateURL) == invalidBytes)

            let backupURL = caseDir.appendingPathComponent("invalid-backup.json")
            let backup = BackupFile(exportedAt: date(Self.tSeconds), snapshot: invalidSnapshot)
            try isoEncoder().encode(backup).write(to: backupURL)

            expectInvalidBackupData {
                _ = try BackupFileReader().readAndValidate(at: backupURL)
            }

            let targetDir = caseDir.appendingPathComponent("target", isDirectory: true)
            let targetFileStore = FileAppStateStore(directoryURL: targetDir)
            try targetFileStore.saveSnapshot(goodSnapshot)
            let targetURL = targetDir.appendingPathComponent("app-state.json")
            let targetBytes = try Data(contentsOf: targetURL)
            let targetSpy = RecordingStore(base: targetFileStore)

            var outcomes: [BackupImportOutcome] = []
            let flow = BackupImportFlow(onFinish: { outcomes.append($0) })
            flow.filePicked([backupURL])

            #expect(outcomes.count == 1)
            guard case .failed(let outcomeError)? = outcomes.first else {
                Issue.record("Expected .failed outcome without preview for case \(index), got \(outcomes)")
                continue
            }
            #expect(isBackupInvalidData(outcomeError))
            #expect(targetSpy.saveAttemptCount == 0)
            #expect(targetSpy.lockDepth == 0)
            #expect(try Data(contentsOf: targetURL) == targetBytes)
            #expect(try requireSnapshot(from: targetFileStore) == goodSnapshot)
        }
    }

    @Test func cancelledRestoreCannotCommit() throws {
        let exportDir = try makeTemporaryDirectory()
        let stateDir = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: exportDir)
            try? FileManager.default.removeItem(at: stateDir)
        }

        var processedSnapshot = makeBaseSnapshot(
            label: "cancelled-processed-backup",
            initialBalanceMinor: 420_000,
            expenses: [
                Expense(id: Self.eventID, amountMinor: Self.eventAmount, createdAt: dueDate)
            ]
        )
        processedSnapshot.testEvent = TestExpenseEvent(
            id: Self.eventID,
            dueAt: dueDate,
            amountMinor: Self.eventAmount,
            processedAt: dueDate
        )
        #expect(processedSnapshot.hasConsistentTestEvent)
        let exportedAt = date(Self.dueSeconds + 90)
        let backupURL = try BackupFolderWriter().write(
            BackupFile(exportedAt: exportedAt, snapshot: processedSnapshot),
            to: exportDir
        )

        let fileStore = FileAppStateStore(directoryURL: stateDir)
        let currentSnapshot = makeBaseSnapshot(
            label: "current-target-label",
            initialBalanceMinor: 980_000,
            expenses: [Expense(id: UUID(), amountMinor: 5_500, createdAt: date(Self.tSeconds - 30))]
        )
        try fileStore.saveSnapshot(currentSnapshot)
        let targetURL = stateDir.appendingPathComponent("app-state.json")
        let currentBytes = try Data(contentsOf: targetURL)
        let targetSpy = RecordingStore(base: fileStore)

        var outcomes: [BackupImportOutcome] = []
        let flow = BackupImportFlow(onFinish: { outcomes.append($0) })
        flow.filePicked([backupURL])
        guard case .previewed? = outcomes.last else {
            Issue.record("Expected previewed before cancellation")
            return
        }
        #expect(try requireSnapshot(from: fileStore) == currentSnapshot)

        flow.confirmationCancelled()
        #expect(outcomes.count == 2)
        #expect(outcomes[1] == .cancelled)
        #expect(try requireSnapshot(from: fileStore) == currentSnapshot)

        flow.restoreConfirmed(persisting: targetSpy)
        #expect(outcomes.count == 3)
        guard case .failed(let failure)? = outcomes.last else {
            Issue.record("Expected failed outcome after cancelled restore")
            return
        }
        #expect(isBackupInvalidData(failure))
        #expect(targetSpy.saveAttemptCount == 0)
        #expect(targetSpy.saveSuccessCount == 0)
        #expect(targetSpy.lockDepth == 0)
        #expect(!targetSpy.events.contains(.commit))
        #expect(try Data(contentsOf: targetURL) == currentBytes)
        #expect(try requireSnapshot(from: fileStore) == currentSnapshot)
    }
}

private enum ExpectedStoreError {
    case busy
    case invalidData
    case unavailableState
}

private enum StubFailure: Error, Equatable {
    case readFailed
    case writeFailed
}

private enum HelperError: Error {
    case expectedSnapshot
}

private enum SpyEvent: Equatable {
    case lockEnter
    case lockExit
    case load
    case saveAttempt
    case saveSuccess
    case commit
}

private final class RecordingStore: AppStatePersisting {
    private let base: any AppStatePersisting
    var events: [SpyEvent] = []
    var commits: [AppStateSnapshot] = []
    var lockError: (any Error)?
    var loadOverride: AppStateLoadResult?
    var saveError: (any Error)?
    private(set) var lockDepth = 0
    private(set) var savesOutsideLock = 0
    private(set) var saveAttemptCount = 0
    private(set) var saveSuccessCount = 0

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
        if let loadOverride {
            return loadOverride
        }
        return base.loadSnapshot()
    }

    func saveSnapshot(_ snapshot: AppStateSnapshot) throws {
        events.append(.saveAttempt)
        saveAttemptCount += 1
        if lockDepth == 0 {
            savesOutsideLock += 1
        }
        if let saveError {
            throw saveError
        }
        try base.saveSnapshot(snapshot)
        events.append(.saveSuccess)
        saveSuccessCount += 1
    }

    func recordCommit(_ snapshot: AppStateSnapshot) {
        events.append(.commit)
        commits.append(snapshot)
    }
}
