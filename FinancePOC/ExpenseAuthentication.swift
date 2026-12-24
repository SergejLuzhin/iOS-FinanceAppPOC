import Foundation
import LocalAuthentication

enum ExpenseAuthOutcome: String, Equatable, Sendable {
    case success, cancelled, denied, unavailable, notEnrolled, lockedOut
    case noPasscode, fallbackRequested, interrupted, failed
}

@MainActor
protocol ExpenseAuthenticationContext: AnyObject {
    func canEvaluate(_ policy: LAPolicy, error: inout NSError?) -> Bool
    func evaluate(_ policy: LAPolicy, reason: String, reply: @escaping @MainActor (Bool, (any Error)?) -> Void) -> Void
    func invalidate() -> Void
}

@MainActor
final class SystemExpenseAuthenticationContext: ExpenseAuthenticationContext {
    private let context = LAContext()

    init() {}

    func canEvaluate(_ policy: LAPolicy, error: inout NSError?) -> Bool {
        var systemError: NSError?
        let available = context.canEvaluatePolicy(policy, error: &systemError)
        error = systemError
        return available
    }

    func evaluate(_ policy: LAPolicy, reason: String, reply: @escaping @MainActor (Bool, (any Error)?) -> Void) -> Void {
        Task {
            do {
                let success = try await context.evaluatePolicy(policy, localizedReason: reason)
                reply(success, nil)
            } catch {
                reply(false, error)
            }
        }
    }

    func invalidate() {
        context.invalidate()
    }
}