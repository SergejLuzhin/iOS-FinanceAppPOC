import Foundation
import Testing
@testable import FinancePOC

struct LocalNotificationCoordinatorTests {
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func loadedEntries(from store: FileDiagnosticLogStore) -> [DiagnosticEntry] {
        guard case .entries(let entries) = store.loadEntries() else { return [] }
        return entries
    }

    @Test func fireIntervalIsSixtySeconds() {
        #expect(TestNotificationTemplate.fireInterval == 60)
    }

    @Test func scheduleRequestsAuthorizationThenAddsOneRequest() async throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let scheduling = MockNotificationScheduling()
        scheduling.authorizationToReturn = .notDetermined
        scheduling.grantedOnRequest = true
        let diagnostics = FileDiagnosticLogStore(directoryURL: directoryURL)
        let coordinator = LocalNotificationCoordinator(scheduling: scheduling, diagnostics: diagnostics)
        let before = Date()
        let outcome = await coordinator.scheduleTestNotification()
        let after = Date()
        #expect(scheduling.requestAuthorizationCallCount == 1)
        #expect(scheduling.addCalls.count == 1)
        guard case .scheduled(let fireDate) = outcome else {
            Issue.record("Expected .scheduled outcome")
            return
        }
        #expect(fireDate >= before.addingTimeInterval(TestNotificationTemplate.fireInterval - 1))
        #expect(fireDate <= after.addingTimeInterval(TestNotificationTemplate.fireInterval + 1))
        let call = scheduling.addCalls[0]
        #expect(call.identifier == TestNotificationTemplate.identifier)
        #expect(call.userInfo["eventId"] == "POC-10")
        #expect(call.userInfo["eventType"] == "poc10")
        #expect(coordinator.authorization == .authorized)
    }

    @Test func alreadyAuthorizedSkipsRequestAndAdds() async throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let scheduling = MockNotificationScheduling()
        scheduling.authorizationToReturn = .authorized
        let diagnostics = FileDiagnosticLogStore(directoryURL: directoryURL)
        let coordinator = LocalNotificationCoordinator(scheduling: scheduling, diagnostics: diagnostics)
        let outcome = await coordinator.scheduleTestNotification()
        #expect(scheduling.requestAuthorizationCallCount == 0)
        #expect(scheduling.addCalls.count == 1)
        guard case .scheduled = outcome else {
            Issue.record("Expected .scheduled outcome")
            return
        }
    }

    @Test func permissionDeniedSkipsAddAndLogsDenial() async throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let scheduling = MockNotificationScheduling()
        scheduling.authorizationToReturn = .denied
        let diagnostics = FileDiagnosticLogStore(directoryURL: directoryURL)
        let coordinator = LocalNotificationCoordinator(scheduling: scheduling, diagnostics: diagnostics)
        let outcome = await coordinator.scheduleTestNotification()
        #expect(scheduling.requestAuthorizationCallCount == 0)
        #expect(scheduling.addCalls.isEmpty)
        guard case .permissionDenied = outcome else {
            Issue.record("Expected .permissionDenied outcome")
            return
        }
        let entries = loadedEntries(from: diagnostics)
        #expect(entries.count == 1)
        #expect(entries[0].event == DiagnosticEvent.notificationPermissionDenied)
    }

    @Test func deniedAfterRequestSkipsAddAndLogsDenial() async throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let scheduling = MockNotificationScheduling()
        scheduling.authorizationToReturn = .notDetermined
        scheduling.grantedOnRequest = false
        let diagnostics = FileDiagnosticLogStore(directoryURL: directoryURL)
        let coordinator = LocalNotificationCoordinator(scheduling: scheduling, diagnostics: diagnostics)
        let outcome = await coordinator.scheduleTestNotification()
        #expect(scheduling.requestAuthorizationCallCount == 1)
        #expect(scheduling.addCalls.isEmpty)
        guard case .permissionDenied = outcome else {
            Issue.record("Expected .permissionDenied outcome")
            return
        }
    }

    @Test func scheduleCancelsPendingRequestBeforeAdding() async throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let scheduling = MockNotificationScheduling()
        scheduling.authorizationToReturn = .authorized
        scheduling.pendingIds = [TestNotificationTemplate.identifier, "other-notification"]
        let diagnostics = FileDiagnosticLogStore(directoryURL: directoryURL)
        let coordinator = LocalNotificationCoordinator(scheduling: scheduling, diagnostics: diagnostics)
        let outcome = await coordinator.scheduleTestNotification()
        guard case .scheduled = outcome else {
            Issue.record("Expected .scheduled outcome")
            return
        }
        #expect(scheduling.removeCalls == [[TestNotificationTemplate.identifier]])
        let removeIndex = try #require(scheduling.callOrder.firstIndex(of: "removePendingNotifications"))
        let addIndex = try #require(scheduling.callOrder.firstIndex(of: "add"))
        #expect(removeIndex < addIndex)
        #expect(scheduling.addCalls.count == 1)
    }

    @Test func scheduleWithoutPendingRequestsDoesNotRemove() async throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let scheduling = MockNotificationScheduling()
        scheduling.authorizationToReturn = .authorized
        let diagnostics = FileDiagnosticLogStore(directoryURL: directoryURL)
        let coordinator = LocalNotificationCoordinator(scheduling: scheduling, diagnostics: diagnostics)
        _ = await coordinator.scheduleTestNotification()
        #expect(scheduling.removeCalls.isEmpty)
    }

    @Test func addFailureIsReportedAndLogged() async throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let scheduling = MockNotificationScheduling()
        scheduling.authorizationToReturn = .authorized
        scheduling.addError = MockNotificationError.addFailed
        let diagnostics = FileDiagnosticLogStore(directoryURL: directoryURL)
        let coordinator = LocalNotificationCoordinator(scheduling: scheduling, diagnostics: diagnostics)
        let outcome = await coordinator.scheduleTestNotification()
        guard case .failed(let reason) = outcome else {
            Issue.record("Expected .failed outcome")
            return
        }
        #expect(reason.contains("addFailed"))
        let entries = loadedEntries(from: diagnostics)
        #expect(entries.count == 1)
        #expect(entries[0].event == DiagnosticEvent.notificationScheduleFailed)
    }

    @Test func successLogsScheduledEntryWithEventIdAndPreservesHistory() async throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let diagnostics = FileDiagnosticLogStore(directoryURL: directoryURL)
        let existing = DiagnosticEntry(
            timestamp: Date(timeIntervalSince1970: 1_700_000_000),
            source: .icon,
            event: DiagnosticEvent.appLaunch,
            availability: "состояние загружено",
            resultText: "метка A"
        )
        try diagnostics.saveEntries([existing])
        let scheduling = MockNotificationScheduling()
        scheduling.authorizationToReturn = .authorized
        let coordinator = LocalNotificationCoordinator(scheduling: scheduling, diagnostics: diagnostics)
        _ = await coordinator.scheduleTestNotification()
        let entries = loadedEntries(from: diagnostics)
        #expect(entries.count == 2)
        #expect(entries[0] == existing)
        let scheduled = entries[1]
        #expect(scheduled.event == DiagnosticEvent.notificationScheduled)
        #expect(scheduled.experimentId == "POC-10")
        #expect(scheduled.resultText?.contains("плановое время") == true)
    }

    @Test func notificationTemplateHasNoAmount() {
        let body = TestNotificationTemplate.body()
        #expect(!body.contains("₽"))
        #expect(!body.contains("руб"))
        #expect(!body.contains("коп"))
        #expect(body.contains("POC-10"))
    }

    @Test func scheduleDoesNotWriteExpenseEntries() async throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let scheduling = MockNotificationScheduling()
        scheduling.authorizationToReturn = .authorized
        let diagnostics = FileDiagnosticLogStore(directoryURL: directoryURL)
        let coordinator = LocalNotificationCoordinator(scheduling: scheduling, diagnostics: diagnostics)
        _ = await coordinator.scheduleTestNotification()
        let entries = loadedEntries(from: diagnostics)
        #expect(entries.contains { $0.event == DiagnosticEvent.expenseSaved } == false)
        #expect(entries.contains { $0.event == DiagnosticEvent.notificationScheduled })
    }

    @Test func refreshAuthorizationStatusUpdatesCoordinator() async throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let scheduling = MockNotificationScheduling()
        scheduling.authorizationToReturn = .denied
        let diagnostics = FileDiagnosticLogStore(directoryURL: directoryURL)
        let coordinator = LocalNotificationCoordinator(scheduling: scheduling, diagnostics: diagnostics)
        await coordinator.refreshAuthorizationStatus()
        #expect(coordinator.authorization == .denied)
    }
}

private final class MockNotificationScheduling: TestNotificationScheduling {
    struct AddCall {
        let identifier: String
        let body: String
        let userInfo: [String: String]
        let fireDate: Date
    }

    var authorizationToReturn: TestNotificationAuthorization = .notDetermined
    var grantedOnRequest = true
    var addError: Error?
    var pendingIds: [String] = []
    private(set) var requestAuthorizationCallCount = 0
    private(set) var addCalls: [AddCall] = []
    private(set) var removeCalls: [[String]] = []
    private(set) var callOrder: [String] = []

    func requestAuthorization() async -> Bool {
        requestAuthorizationCallCount += 1
        callOrder.append("requestAuthorization")
        return grantedOnRequest
    }

    func authorizationStatus() async -> TestNotificationAuthorization {
        callOrder.append("authorizationStatus")
        return authorizationToReturn
    }

    func pendingIdentifiers() async throws -> [String] {
        callOrder.append("pendingIdentifiers")
        return pendingIds
    }

    func removePendingNotifications(identifiers: [String]) async throws {
        callOrder.append("removePendingNotifications")
        removeCalls.append(identifiers)
    }

    func add(
        identifier: String,
        body: String,
        userInfo: [String: String],
        fireDate: Date
    ) async throws {
        callOrder.append("add")
        if let addError {
            throw addError
        }
        addCalls.append(
            AddCall(identifier: identifier, body: body, userInfo: userInfo, fireDate: fireDate)
        )
    }
}

private enum MockNotificationError: Error {
    case addFailed
}
