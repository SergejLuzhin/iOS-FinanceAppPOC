import Observation

@Observable
final class QuickExpenseRouter {
    static let shared = QuickExpenseRouter()

    var isFormPresented = false

    private var isUIReady = false
    private var hasPendingRequest = false

    func setUIReady(_ isReady: Bool) {
        isUIReady = isReady
        guard isReady, hasPendingRequest else { return }
        hasPendingRequest = false
        isFormPresented = true
    }

    func openQuickExpense() {
        guard !isFormPresented else { return }
        guard isUIReady else {
            hasPendingRequest = true
            return
        }
        isFormPresented = true
    }

    func closeForm() {
        isFormPresented = false
    }
}