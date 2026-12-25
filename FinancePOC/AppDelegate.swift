import BackgroundTasks
import Foundation
import UIKit
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static let missedEventTaskIdentifier = "com.sergeyluzhinpersonalteam.FinancePOC.missed-event"

    @MainActor private static var missedEventTaskRegistered: Bool = false

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        Self.registerMissedEventTask()
        return true
    }

    func application(
        _ application: UIApplication,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        Self.handleWidgetShortcut(shortcutItem)
        completionHandler(true)
    }

    private static func handleWidgetShortcut(_ shortcutItem: UIApplicationShortcutItem) {
        let documentDirectoryURL = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first
        WidgetLaunchHandling.handleShortcutType(
            shortcutItem.type,
            diagnostics: FileDiagnosticLogStore(directoryURL: documentDirectoryURL)
        )
    }

    private static func registerMissedEventTask() {
        missedEventTaskRegistered = BGTaskScheduler.shared.register(
            forTaskWithIdentifier: missedEventTaskIdentifier,
            using: nil
        ) { task in
            Task { @MainActor in
                Self.handleMissedEventTask(task)
            }
        }
    }

    private enum MissedEventRequestError: Error {
        case registrationFailed
    }

    @MainActor
    static func submitMissedEvent(
        dueAt: Date,
        registered: Bool,
        submit: (BGAppRefreshTaskRequest) throws -> Void
    ) throws {
        guard registered else {
            throw MissedEventRequestError.registrationFailed
        }
        let request = BGAppRefreshTaskRequest(identifier: missedEventTaskIdentifier)
        request.earliestBeginDate = dueAt
        try submit(request)
    }

    @MainActor
    private static func handleMissedEventTask(_ task: BGTask) {
        guard let refreshTask = task as? BGAppRefreshTask else {
            task.setTaskCompleted(success: false)
            return
        }
        let coordinator = Self.makeMissedEventCoordinator(publishSource: .unknown)
        let run = coordinator.startBackground(runID: UUID()) { success in
            refreshTask.setTaskCompleted(success: success)
        }
        refreshTask.expirationHandler = {
            Task { @MainActor in
                run.expire()
            }
        }
        run.perform(now: Date())
    }

    @MainActor
    static func makeMissedEventCoordinator(
        publishSource: DiagnosticLaunchSource
    ) -> BackgroundEventCoordinator {
        let documentDirectoryURL = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first
        let containerURL = WidgetSharedStorage.containerURL()
        let diagnostics = FileDiagnosticLogStore(directoryURL: documentDirectoryURL)
        let publisher = WidgetSnapshotPublisher(
            snapshotStore: WidgetSnapshotStore(containerURL: containerURL),
            timelineReloading: WidgetCenterTimelineReloader()
        )
        return BackgroundEventCoordinator(
            persisting: FileAppStateStore(directoryURL: containerURL),
            diagnostics: diagnostics,
            submit: { dueDate in
                try Self.submitMissedEvent(
                    dueAt: dueDate,
                    registered: missedEventTaskRegistered,
                    submit: { request in
                        try BGTaskScheduler.shared.submit(request)
                    }
                )
            },
            cancel: {
                BGTaskScheduler.shared.cancel(
                    taskRequestWithIdentifier: missedEventTaskIdentifier
                )
            },
            publish: { snapshot in
                _ = try? publisher.publish(
                    balanceMinor: ExpenseStore(snapshot: snapshot).balanceMinor,
                    sourceText: "тестовое событие"
                ) { event, availability, resultText in
                    _ = DiagnosticEntryAppender.append(
                        event: event,
                        experimentId: nil,
                        source: publishSource,
                        availability: availability,
                        resultText: resultText,
                        persisting: diagnostics
                    )
                }
            }
        )
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        if let eventId = Self.eventId(from: response.notification.request.content.userInfo) {
            NotificationEventRouter.shared.requestOpen(eventId: eventId)
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    static func eventId(from userInfo: [AnyHashable: Any]) -> String? {
        userInfo["eventId"] as? String
    }
}
