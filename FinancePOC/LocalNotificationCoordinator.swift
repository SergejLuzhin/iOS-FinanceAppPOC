import Foundation
import Observation
import UserNotifications

enum TestNotificationAuthorization: String, Sendable {
    case notDetermined
    case denied
    case authorized
}

protocol TestNotificationScheduling: Sendable {
    func requestAuthorization() async -> Bool
    func authorizationStatus() async -> TestNotificationAuthorization
    func pendingIdentifiers() async throws -> [String]
    func removePendingNotifications(identifiers: [String]) async throws
    func add(
        identifier: String,
        body: String,
        userInfo: [String: String],
        fireDate: Date
    ) async throws
}

enum TestNotificationTemplate {
    static let identifier = "poc10-test"
    static let eventId = "POC-10"
    static let eventType = "poc10"
    static let title = "FinancePOC"
    static let fireInterval: TimeInterval = 60

    static func body() -> String {
        "Тестовое уведомление FinancePOC · событие \(eventId) · проверьте переход в журнал"
    }

    static func userInfo() -> [String: String] {
        ["eventId": eventId, "eventType": eventType]
    }
}

enum TestNotificationScheduleOutcome: Equatable {
    case scheduled(fireDate: Date)
    case permissionDenied
    case failed(String)
}

@Observable
final class LocalNotificationCoordinator {
    private let scheduling: any TestNotificationScheduling
    private let diagnostics: any DiagnosticLogPersisting
    private(set) var authorization: TestNotificationAuthorization?
    private(set) var resultText: String?

    init(
        scheduling: any TestNotificationScheduling,
        diagnostics: any DiagnosticLogPersisting
    ) {
        self.scheduling = scheduling
        self.diagnostics = diagnostics
    }

    func refreshAuthorizationStatus() async {
        authorization = await scheduling.authorizationStatus()
    }

    func scheduleTestNotification() async -> TestNotificationScheduleOutcome {
        var status = await scheduling.authorizationStatus()
        if status == .notDetermined {
            let granted = await scheduling.requestAuthorization()
            status = granted ? .authorized : .denied
        }
        authorization = status
        guard status == .authorized else {
            appendEntry(
                event: DiagnosticEvent.notificationPermissionDenied,
                availability: "уведомления запрещены",
                resultText: "разрешение не получено, уведомление не запланировано"
            )
            resultText = "Уведомления запрещены"
            return .permissionDenied
        }
        let fireDate = Date().addingTimeInterval(TestNotificationTemplate.fireInterval)
        do {
            let pending = try await scheduling.pendingIdentifiers()
            let stale = pending.filter { $0 == TestNotificationTemplate.identifier }
            if !stale.isEmpty {
                try await scheduling.removePendingNotifications(identifiers: stale)
            }
            try await scheduling.add(
                identifier: TestNotificationTemplate.identifier,
                body: TestNotificationTemplate.body(),
                userInfo: TestNotificationTemplate.userInfo(),
                fireDate: fireDate
            )
            appendEntry(
                event: DiagnosticEvent.notificationScheduled,
                experimentId: TestNotificationTemplate.eventId,
                availability: "уведомление запланировано",
                resultText: "плановое время \(Self.fireTimeText(from: fireDate))"
            )
            resultText = "Уведомление запланировано на \(Self.fireTimeText(from: fireDate))"
            return .scheduled(fireDate: fireDate)
        } catch {
            appendEntry(
                event: DiagnosticEvent.notificationScheduleFailed,
                experimentId: TestNotificationTemplate.eventId,
                availability: "уведомление не запланировано",
                resultText: String(describing: error)
            )
            resultText = "Не удалось запланировать уведомление: \(String(describing: error))"
            return .failed(String(describing: error))
        }
    }

    private func appendEntry(
        event: String,
        experimentId: String? = nil,
        availability: String?,
        resultText: String?
    ) {
        let entry = DiagnosticEntry(
            experimentId: experimentId,
            source: DiagnosticLaunchSourceDetector.detect(),
            event: event,
            availability: availability,
            resultText: resultText
        )
        let existing: [DiagnosticEntry]
        switch diagnostics.loadEntries() {
        case .empty:
            existing = []
        case .entries(let entries):
            existing = entries
        case .failedRead:
            existing = []
        }
        let updated = Array((existing + [entry]).suffix(FileDiagnosticLogStore.retentionLimit))
        try? diagnostics.saveEntries(updated)
    }

    private static let fireTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    static func fireTimeText(from date: Date) -> String {
        fireTimeFormatter.string(from: date)
    }
}

final class UNUserNotificationCenterAdapter: TestNotificationScheduling {
    func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func authorizationStatus() async -> TestNotificationAuthorization {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return .notDetermined
        case .denied, .ephemeral, .provisional:
            return .denied
        case .authorized:
            return .authorized
        @unknown default:
            return .denied
        }
    }

    func pendingIdentifiers() async throws -> [String] {
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        return requests.map(\.identifier)
    }

    func removePendingNotifications(identifiers: [String]) async throws {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    func add(
        identifier: String,
        body: String,
        userInfo: [String: String],
        fireDate: Date
    ) async throws {
        let content = UNMutableNotificationContent()
        content.title = TestNotificationTemplate.title
        content.body = body
        content.userInfo = userInfo
        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: fireDate
        )
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        let request = UNNotificationRequest(
            identifier: identifier,
            content: content,
            trigger: trigger
        )
        try await UNUserNotificationCenter.current().add(request)
    }
}
