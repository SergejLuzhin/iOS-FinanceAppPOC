import Foundation
import UIKit
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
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

    func applicationDidBecomeActive(_ application: UIApplication) {
        Self.consumeWidgetLaunchMarker()
    }

    private static func consumeWidgetLaunchMarker() {
        let documentDirectoryURL = FileManager.default.urls(
            for: .documentDirectory,
            in: .userDomainMask
        ).first
        WidgetLaunchHandling.consumeLaunchMarker(
            diagnostics: FileDiagnosticLogStore(directoryURL: documentDirectoryURL)
        )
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
