import Observation
import SwiftUI

struct QuickExpensePrefill: Equatable {
    var title: String
    var amountMinor: Int
}

@Observable
final class QuickExpenseRouter {
    static let shared = QuickExpenseRouter()

    var isFormPresented = false
    private(set) var prefill: QuickExpensePrefill?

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

    func openQuickExpense(prefill: QuickExpensePrefill) {
        guard !isFormPresented else { return }
        self.prefill = prefill
        openQuickExpense()
    }

    func isFormPresentedBinding() -> Binding<Bool> {
        Binding(
            get: { self.isFormPresented },
            set: { presented in
                if presented {
                    self.openQuickExpense()
                } else {
                    self.closeForm()
                }
            }
        )
    }

    func closeForm() {
        isFormPresented = false
        prefill = nil
    }
}