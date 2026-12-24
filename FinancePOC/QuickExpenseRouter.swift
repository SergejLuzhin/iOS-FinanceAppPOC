import LocalAuthentication
import Observation
import SwiftUI

struct QuickExpensePrefill: Equatable {
    var title: String
    var amountMinor: Int
}

@Observable
@MainActor
final class QuickExpenseRouter {
    static let shared: QuickExpenseRouter = QuickExpenseRouter(
        defaults: .standard,
        diagnostics: FileDiagnosticLogStore(
            directoryURL: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        ),
        makeContext: { SystemExpenseAuthenticationContext() }
    )

    private static let protectionDefaultsKey = "quickExpenseProtectionEnabled"
    private static let authenticationEvent = "expense_authentication"
    private static let authenticationExperimentID = "POC-12"
    private static let authenticationReason = "Подтвердите открытие формы быстрого расхода"

    private(set) var isFormPresented: Bool
    private(set) var prefill: QuickExpensePrefill?
    private(set) var isProtectionEnabled: Bool
    private(set) var isAuthenticating: Bool
    private(set) var lastAuthOutcome: ExpenseAuthOutcome?

    private let defaults: UserDefaults?
    private let diagnostics: (any DiagnosticLogPersisting)?
    private let makeContext: @MainActor () -> any ExpenseAuthenticationContext

    private var isUIReady = false
    private var hasPendingRequest = false
    private var scenePhase: ScenePhase = .inactive
    private var hasCurrentSuccess = false
    private var activeContext: (any ExpenseAuthenticationContext)?
    private var activeAttemptID: UUID?
    private var activePolicy: LAPolicy?

    init() {
        defaults = nil
        diagnostics = nil
        makeContext = { SystemExpenseAuthenticationContext() }
        isFormPresented = false
        prefill = nil
        isProtectionEnabled = false
        isAuthenticating = false
        lastAuthOutcome = nil
    }

    init(
        defaults: UserDefaults?,
        diagnostics: (any DiagnosticLogPersisting)?,
        makeContext: @escaping @MainActor () -> any ExpenseAuthenticationContext
    ) {
        self.defaults = defaults
        self.diagnostics = diagnostics
        self.makeContext = makeContext
        isFormPresented = false
        prefill = nil
        isProtectionEnabled = defaults?.bool(forKey: Self.protectionDefaultsKey) ?? false
        isAuthenticating = false
        lastAuthOutcome = nil
    }

    var canAccessForm: Bool {
        guard isUIReady, isFormPresented else { return false }
        guard isProtectionEnabled else { return true }
        return hasCurrentSuccess && scenePhase == .active
    }

    func enableProtection() {
        guard !isProtectionEnabled else { return }
        guard isUIReady, !isFormPresented, scenePhase == .active else { return }
        isProtectionEnabled = true
        defaults?.set(true, forKey: Self.protectionDefaultsKey)
    }

    func disableProtectionAndClose() {
        guard isProtectionEnabled, canAccessForm else { return }
        isProtectionEnabled = false
        defaults?.set(false, forKey: Self.protectionDefaultsKey)
        resetRequest()
    }

    func setUIReady(_ isReady: Bool) {
        isUIReady = isReady
        guard isReady else {
            guard isFormPresented else { return }
            resetRequest()
            return
        }
        guard hasPendingRequest else { return }
        hasPendingRequest = false
        isFormPresented = true
    }

    func setScenePhase(_ phase: ScenePhase) {
        scenePhase = phase
        guard phase == .background else { return }
        hasCurrentSuccess = false
        interruptActiveAttempt()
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
        guard !hasPendingRequest else { return }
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
        resetRequest()
    }

    func authenticate(using policy: LAPolicy) {
        guard isFormPresented else { return }
        guard scenePhase == .active else { return }
        guard !isAuthenticating else { return }
        guard !canAccessForm else { return }
        let context = makeContext()
        let attemptID = UUID()
        activeContext = context
        activeAttemptID = attemptID
        activePolicy = policy
        isAuthenticating = true
        lastAuthOutcome = nil
        var availabilityError: NSError?
        guard context.canEvaluate(policy, error: &availabilityError) else {
            completeAttempt(
                id: attemptID,
                policy: policy,
                outcome: outcome(replySuccess: false, replyError: availabilityError)
            )
            return
        }
        context.evaluate(policy, reason: Self.authenticationReason) { [weak self] success, error in
            self?.handleReply(id: attemptID, policy: policy, success: success, error: error)
        }
    }

    private func handleReply(id: UUID, policy: LAPolicy, success: Bool, error: (any Error)?) {
        guard id == activeAttemptID else { return }
        completeAttempt(
            id: id,
            policy: policy,
            outcome: outcome(replySuccess: success, replyError: error)
        )
    }

    private func completeAttempt(id: UUID, policy: LAPolicy, outcome: ExpenseAuthOutcome) {
        guard id == activeAttemptID else { return }
        activeAttemptID = nil
        activeContext = nil
        activePolicy = nil
        isAuthenticating = false
        lastAuthOutcome = outcome
        if outcome == .success {
            hasCurrentSuccess = true
        }
        appendAuthenticationDiagnostic(policy: policy, outcome: outcome)
    }

    private func interruptActiveAttempt() {
        guard isAuthenticating, let context = activeContext, let policy = activePolicy else { return }
        activeAttemptID = nil
        activeContext = nil
        activePolicy = nil
        isAuthenticating = false
        lastAuthOutcome = .interrupted
        appendAuthenticationDiagnostic(policy: policy, outcome: .interrupted)
        context.invalidate()
    }

    private func resetRequest() {
        interruptActiveAttempt()
        isFormPresented = false
        prefill = nil
        hasCurrentSuccess = false
        lastAuthOutcome = nil
        hasPendingRequest = false
    }

    private func outcome(replySuccess: Bool, replyError: (any Error)?) -> ExpenseAuthOutcome {
        guard !replySuccess else {
            return replyError == nil ? .success : .failed
        }
        guard let replyError else { return .failed }
        return mapAuthenticationError(replyError)
    }

    private func mapAuthenticationError(_ error: any Error) -> ExpenseAuthOutcome {
        let nsError = error as NSError
        guard nsError.domain == LAErrorDomain else { return .failed }
        switch nsError.code {
        case LAError.Code.userCancel.rawValue: return .cancelled
        case LAError.Code.authenticationFailed.rawValue: return .denied
        case LAError.Code.biometryNotAvailable.rawValue: return .unavailable
        case LAError.Code.biometryNotEnrolled.rawValue: return .notEnrolled
        case LAError.Code.biometryLockout.rawValue: return .lockedOut
        case LAError.Code.passcodeNotSet.rawValue: return .noPasscode
        case LAError.Code.userFallback.rawValue: return .fallbackRequested
        case LAError.Code.systemCancel.rawValue, LAError.Code.appCancel.rawValue: return .interrupted
        default: return .failed
        }
    }

    private func appendAuthenticationDiagnostic(policy: LAPolicy, outcome: ExpenseAuthOutcome) {
        guard let diagnostics else { return }
        _ = DiagnosticEntryAppender.append(
            event: Self.authenticationEvent,
            experimentId: Self.authenticationExperimentID,
            source: DiagnosticLaunchSourceDetector.detect(),
            availability: availabilityText(for: policy),
            resultText: outcome.rawValue,
            persisting: diagnostics
        )
    }

    private func availabilityText(for policy: LAPolicy) -> String {
        policy.rawValue == LAPolicy.deviceOwnerAuthenticationWithBiometrics.rawValue ? "biometrics" : "deviceOwner"
    }
}