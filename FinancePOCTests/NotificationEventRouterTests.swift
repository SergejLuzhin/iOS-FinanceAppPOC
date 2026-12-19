import Foundation
import Testing
@testable import FinancePOC

struct NotificationEventRouterTests {
    @Test func routerStartsWithoutRequest() {
        let router = NotificationEventRouter()
        #expect(router.diagnosticsRequestID == 0)
        #expect(router.pendingEventId == nil)
    }

    @Test func tapRequestBeforeUIReadyIsDeferred() {
        let router = NotificationEventRouter()
        router.requestOpen(eventId: "POC-10")
        #expect(router.diagnosticsRequestID == 0)
        #expect(router.pendingEventId == "POC-10")
        router.setUIReady(true)
        #expect(router.diagnosticsRequestID == 1)
        #expect(router.pendingEventId == "POC-10")
    }

    @Test func deferredTapRequestPresentsDiagnosticsOnlyOnce() {
        let router = NotificationEventRouter()
        router.requestOpen(eventId: "POC-10")
        router.setUIReady(true)
        #expect(router.diagnosticsRequestID == 1)
        router.closeDiagnostics()
        router.setUIReady(true)
        #expect(router.diagnosticsRequestID == 1)
    }

    @Test func tapRequestWithReadyUIPresentsImmediately() {
        let router = NotificationEventRouter()
        router.setUIReady(true)
        router.requestOpen(eventId: "POC-10")
        #expect(router.diagnosticsRequestID == 1)
        #expect(router.pendingEventId == "POC-10")
    }

    @Test func closeDiagnosticsClearsPendingEventId() {
        let router = NotificationEventRouter()
        router.setUIReady(true)
        router.requestOpen(eventId: "POC-10")
        router.closeDiagnostics()
        #expect(router.pendingEventId == nil)
        router.setUIReady(true)
        #expect(router.diagnosticsRequestID == 1)
    }

    @Test func repeatedRequestsKeepSinglePendingEventId() {
        let router = NotificationEventRouter()
        router.requestOpen(eventId: "first")
        router.requestOpen(eventId: "second")
        router.setUIReady(true)
        #expect(router.pendingEventId == "second")
        #expect(router.diagnosticsRequestID == 1)
    }

    @Test func repeatedTapsWithReadyUIIncrementRequestEveryTime() {
        let router = NotificationEventRouter()
        router.setUIReady(true)
        router.requestOpen(eventId: "POC-10")
        router.requestOpen(eventId: "POC-10")
        #expect(router.diagnosticsRequestID == 2)
        #expect(router.pendingEventId == "POC-10")
    }

    @Test func eventIdExtractionFromUserInfo() {
        let valid: [AnyHashable: Any] = ["eventId": "POC-10", "eventType": "poc10"]
        #expect(AppDelegate.eventId(from: valid) == "POC-10")
        #expect(AppDelegate.eventId(from: [:]) == nil)
        #expect(AppDelegate.eventId(from: ["eventId": 42]) == nil)
    }
}
