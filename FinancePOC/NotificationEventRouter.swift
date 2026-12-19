import Observation

@Observable
final class NotificationEventRouter {
    static let shared = NotificationEventRouter()

    private(set) var pendingEventId: String?
    private(set) var diagnosticsRequestID = 0

    private var isUIReady = false
    private var hasPendingRequest = false

    func setUIReady(_ isReady: Bool) {
        isUIReady = isReady
        guard isReady, hasPendingRequest else { return }
        hasPendingRequest = false
        diagnosticsRequestID += 1
    }

    func requestOpen(eventId: String) {
        pendingEventId = eventId
        guard isUIReady else {
            hasPendingRequest = true
            return
        }
        diagnosticsRequestID += 1
    }

    func closeDiagnostics() {
        pendingEventId = nil
    }
}
