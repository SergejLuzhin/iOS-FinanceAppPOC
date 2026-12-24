import Foundation
import LocalAuthentication
import SwiftUI
import Testing

@testable import FinancePOC

@MainActor
struct QuickExpenseAuthenticationTests {
    private static let policyB = LAPolicy.deviceOwnerAuthenticationWithBiometrics
    private static let policyD = LAPolicy.deviceOwnerAuthentication

    enum AmbiguousScenario: CaseIterable, Sendable {
        case canEvaluateFalseWithoutError
        case replyFalseWithoutError
        case foreignDomainWithLACode
        case unknownLADomainCode
        case successTrueWithError
    }

    enum DismissalKind: CaseIterable, Sendable {
        case closeForm
        case bindingFalse
        case uiNotReady
    }

    @Test
    func modeSurvivesRestartWithoutAccess() throws {
        let suiteName = UUID().uuidString
        let defaults = try makeCleanDefaults(suiteName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store1 = FakeDiagnosticLogStore()
        let factory1 = ContextFactory()
        let router1 = makeRouter(
            defaults: defaults,
            diagnostics: store1,
            factory: factory1,
            prepareDefaultState: false
        )
        router1.setScenePhase(.active)
        router1.setUIReady(true)

        #expect(router1.isProtectionEnabled == false)
        router1.openQuickExpense()
        #expect(router1.isFormPresented == true)
        #expect(router1.canAccessForm == true)
        #expect(factory1.contexts.isEmpty)

        router1.closeForm()
        #expect(router1.isFormPresented == false)

        router1.enableProtection()
        router1.enableProtection()
        #expect(router1.isProtectionEnabled == true)
        #expect(router1.isFormPresented == false)
        #expect(router1.canAccessForm == false)
        #expect(router1.isAuthenticating == false)
        #expect(factory1.contexts.isEmpty)
        #expect(store1.entries.isEmpty)

        let store2 = FakeDiagnosticLogStore()
        let factory2 = ContextFactory()
        let router2 = makeRouter(
            defaults: defaults,
            diagnostics: store2,
            factory: factory2,
            prepareDefaultState: false
        )
        #expect(router2.isProtectionEnabled == true)
        #expect(router2.canAccessForm == false)
        #expect(router2.isFormPresented == false)
        #expect(router2.isAuthenticating == false)
        #expect(router2.lastAuthOutcome == nil)

        router2.setScenePhase(.active)
        router2.setUIReady(true)
        router2.openQuickExpense()
        #expect(router2.isFormPresented == true)
        #expect(router2.canAccessForm == false)
        #expect(router2.isAuthenticating == false)
        #expect(factory2.contexts.isEmpty)
        #expect(store2.entries.isEmpty)
    }

    @Test
    func coldIntentWaitsForExplicitAuthentication() throws {
        let suiteName = UUID().uuidString
        let defaults = try makeCleanDefaults(suiteName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store1 = FakeDiagnosticLogStore()
        let factory1 = ContextFactory()
        let enablingRouter = makeRouter(
            defaults: defaults,
            diagnostics: store1,
            factory: factory1,
            prepareDefaultState: true
        )
        #expect(enablingRouter.isProtectionEnabled == true)
        #expect(store1.entries.isEmpty)

        let store = FakeDiagnosticLogStore()
        let factory = ContextFactory()
        let router = makeRouter(
            defaults: defaults,
            diagnostics: store,
            factory: factory,
            prepareDefaultState: false
        )
        #expect(router.isProtectionEnabled == true)
        #expect(router.isFormPresented == false)
        #expect(router.canAccessForm == false)
        #expect(router.lastAuthOutcome == nil)

        OpenQuickExpenseIntent.requestOpen(router: router)
        OpenQuickExpenseIntent.requestOpen(router: router)
        #expect(router.isFormPresented == false)
        #expect(router.canAccessForm == false)
        #expect(factory.contexts.isEmpty)
        #expect(store.entries.isEmpty)

        router.authenticate(using: Self.policyB)
        #expect(router.isAuthenticating == false)
        #expect(router.lastAuthOutcome == nil)
        #expect(factory.contexts.isEmpty)
        #expect(store.entries.isEmpty)

        router.setUIReady(true)
        router.setUIReady(true)
        #expect(router.isFormPresented == true)
        #expect(router.canAccessForm == false)
        #expect(factory.contexts.isEmpty)
        #expect(store.entries.isEmpty)

        router.authenticate(using: Self.policyB)
        #expect(router.isAuthenticating == false)
        #expect(router.lastAuthOutcome == nil)
        #expect(factory.contexts.isEmpty)
        #expect(store.entries.isEmpty)

        router.setScenePhase(.active)
        #expect(router.isFormPresented == true)
        #expect(router.canAccessForm == false)
        #expect(router.isAuthenticating == false)
        #expect(factory.contexts.isEmpty)
        #expect(store.entries.isEmpty)
    }

    @Test
    func onlyCurrentSuccessGrantsAccessOnce() throws {
        let context = try makePreparedContext()
        defer { context.cleanup() }
        context.router.openQuickExpense()

        context.router.authenticate(using: Self.policyB)
        #expect(context.factory.contexts.count == 1)
        #expect(context.router.isAuthenticating == true)
        #expect(context.router.lastAuthOutcome == nil)
        #expect(context.router.canAccessForm == false)
        #expect(context.store.entries.isEmpty)

        let first = context.factory.contexts[0]
        #expect(rawPolicies(first.canEvaluatePolicies) == [Self.policyB.rawValue])
        #expect(rawPolicies(first.evaluatedPolicies) == [Self.policyB.rawValue])
        #expect(first.callOrder == ["canEvaluate", "evaluate"])
        #expect(first.invalidateCount == 0)
        expectRussianReason(first.reasons.first ?? "")

        context.router.authenticate(using: Self.policyB)
        context.router.authenticate(using: Self.policyD)
        #expect(context.factory.contexts.count == 1)
        #expect(first.canEvaluatePolicies.count == 1)
        #expect(first.evaluatedPolicies.count == 1)
        #expect(first.invalidateCount == 0)
        #expect(context.router.isAuthenticating == true)
        #expect(context.router.canAccessForm == false)
        #expect(context.store.entries.isEmpty)

        first.deliver(true)
        #expect(context.router.isAuthenticating == false)
        #expect(context.router.lastAuthOutcome == .success)
        #expect(context.router.canAccessForm == true)
        expectJournal(context.store.entries, [(Self.policyB, .success)])

        first.deliver(true)
        context.router.authenticate(using: Self.policyB)
        #expect(context.factory.contexts.count == 1)
        #expect(first.evaluatedPolicies.count == 1)
        #expect(context.router.canAccessForm == true)
        #expect(context.router.isAuthenticating == false)
        #expect(context.router.lastAuthOutcome == .success)
        expectJournal(context.store.entries, [(Self.policyB, .success)])
    }

    @Test(arguments: [
        LAError.Code.userCancel,
        .authenticationFailed,
        .userFallback,
        .systemCancel,
        .appCancel,
    ])
    func rejectedRepliesKeepFormLocked(code: LAError.Code) throws {
        let prefill = QuickExpensePrefill(title: "Test", amountMinor: 85_000)
        let context = try makePreparedContext(prefill: prefill)
        defer { context.cleanup() }
        context.factory.configure = { item in
            item.canEvaluateResult = true
        }

        context.router.authenticate(using: Self.policyB)
        #expect(context.factory.contexts.count == 1)
        #expect(context.router.isAuthenticating == true)
        #expect(context.router.lastAuthOutcome == nil)
        #expect(context.router.canAccessForm == false)
        #expect(context.store.entries.isEmpty)

        let attempt = context.factory.contexts[0]
        #expect(rawPolicies(attempt.canEvaluatePolicies) == [Self.policyB.rawValue])
        #expect(rawPolicies(attempt.evaluatedPolicies) == [Self.policyB.rawValue])
        #expect(attempt.evaluatedPolicies.count == 1)
        expectRussianReason(attempt.reasons.first ?? "", prefill: prefill)

        let expected: ExpenseAuthOutcome
        switch code {
        case .userCancel:
            expected = .cancelled
        case .authenticationFailed:
            expected = .denied
        case .userFallback:
            expected = .fallbackRequested
        case .systemCancel, .appCancel:
            expected = .interrupted
        default:
            Issue.record("Unexpected LAError code in test arguments")
            expected = .failed
        }

        attempt.deliver(false, laError(code))
        #expect(context.router.isAuthenticating == false)
        #expect(context.router.lastAuthOutcome == expected)
        #expect(context.router.canAccessForm == false)
        #expect(context.router.isFormPresented == true)
        #expect(context.router.prefill == prefill)
        #expect(attempt.invalidateCount == 0)
        #expect(context.factory.contexts.count == 1)
        #expect(rawPolicies(attempt.evaluatedPolicies) == [Self.policyB.rawValue])
        expectJournal(context.store.entries, [(Self.policyB, expected)])
        #expect(context.store.entries.allSatisfy { !($0.resultText ?? "").contains(prefill.title) })
    }

    @Test(arguments: [
        LAError.Code.biometryNotAvailable,
        .biometryNotEnrolled,
        .biometryLockout,
    ])
    func unavailableBiometryDoesNotEvaluate(code: LAError.Code) throws {
        let context = try makePreparedContext()
        defer { context.cleanup() }
        context.factory.configure = { item in
            item.canEvaluateResult = false
            item.canEvaluateError = laError(code)
        }
        context.router.openQuickExpense()
        #expect(context.router.isFormPresented == true)

        context.router.authenticate(using: Self.policyB)
        let expected: ExpenseAuthOutcome
        switch code {
        case .biometryNotAvailable:
            expected = .unavailable
        case .biometryNotEnrolled:
            expected = .notEnrolled
        case .biometryLockout:
            expected = .lockedOut
        default:
            Issue.record("Unexpected availability code in test arguments")
            expected = .failed
        }

        #expect(context.factory.contexts.count == 1)
        let attempt = context.factory.contexts[0]
        #expect(rawPolicies(attempt.canEvaluatePolicies) == [Self.policyB.rawValue])
        #expect(attempt.evaluatedPolicies.isEmpty)
        #expect(attempt.reasons.isEmpty)
        #expect(attempt.invalidateCount == 0)
        #expect(context.router.isAuthenticating == false)
        #expect(context.router.lastAuthOutcome == expected)
        #expect(context.router.canAccessForm == false)
        expectJournal(context.store.entries, [(Self.policyB, expected)])
    }

    @Test
    func deviceOwnerNeedsSeparateSuccess() throws {
        let context = try makePreparedContext()
        defer { context.cleanup() }
        context.router.openQuickExpense()

        context.router.authenticate(using: Self.policyB)
        #expect(context.factory.contexts.count == 1)
        let bioContext = context.factory.contexts[0]
        bioContext.deliver(false, laError(.authenticationFailed))
        #expect(context.router.lastAuthOutcome == .denied)
        #expect(context.router.canAccessForm == false)
        expectJournal(context.store.entries, [(Self.policyB, .denied)])

        context.router.authenticate(using: Self.policyD)
        #expect(context.factory.contexts.count == 2)
        let fallbackContext = context.factory.contexts[1]
        #expect(fallbackContext !== bioContext)
        #expect(rawPolicies(fallbackContext.canEvaluatePolicies) == [Self.policyD.rawValue])
        #expect(rawPolicies(fallbackContext.evaluatedPolicies) == [Self.policyD.rawValue])
        #expect(fallbackContext.evaluatedPolicies.count == 1)
        #expect(fallbackContext.callOrder == ["canEvaluate", "evaluate"])
        expectRussianReason(fallbackContext.reasons.first ?? "")
        #expect(bioContext.evaluatedPolicies.count == 1)
        #expect(context.router.isAuthenticating == true)
        #expect(context.router.canAccessForm == false)
        #expect(context.store.entries.count == 1)

        fallbackContext.deliver(true)
        #expect(context.router.isAuthenticating == false)
        #expect(context.router.lastAuthOutcome == .success)
        #expect(context.router.canAccessForm == true)
        #expect(context.router.isFormPresented == true)
        #expect(fallbackContext.invalidateCount == 0)
        expectJournal(context.store.entries, [
            (Self.policyB, .denied),
            (Self.policyD, .success),
        ])
    }

    @Test(arguments: [false, true])
    func deviceOwnerFailureNeverUnlocks(canEvaluatePasses: Bool) throws {
        let context = try makePreparedContext()
        defer { context.cleanup() }
        context.router.openQuickExpense()

        context.factory.configure = { item in
            item.canEvaluateResult = canEvaluatePasses
            item.canEvaluateError = canEvaluatePasses ? nil : laError(.passcodeNotSet)
        }

        context.router.authenticate(using: Self.policyD)
        #expect(context.factory.contexts.count == 1)
        let attempt = context.factory.contexts[0]
        #expect(rawPolicies(attempt.canEvaluatePolicies) == [Self.policyD.rawValue])

        if canEvaluatePasses {
            #expect(rawPolicies(attempt.evaluatedPolicies) == [Self.policyD.rawValue])
            #expect(attempt.evaluatedPolicies.count == 1)
            expectRussianReason(attempt.reasons.first ?? "")
            #expect(context.router.isAuthenticating == true)
            #expect(context.router.canAccessForm == false)
            attempt.deliver(false, laError(.userCancel))
            #expect(context.router.lastAuthOutcome == .cancelled)
            expectJournal(context.store.entries, [(Self.policyD, .cancelled)])
        } else {
            #expect(attempt.evaluatedPolicies.isEmpty)
            #expect(attempt.reasons.isEmpty)
            #expect(context.router.lastAuthOutcome == .noPasscode)
            expectJournal(context.store.entries, [(Self.policyD, .noPasscode)])
        }

        #expect(context.router.isAuthenticating == false)
        #expect(context.router.canAccessForm == false)
        #expect(context.router.isFormPresented == true)
        #expect(attempt.invalidateCount == 0)
        #expect(context.factory.contexts.count == 1)
    }

    @Test(arguments: AmbiguousScenario.allCases)
    func ambiguousResultsFailClosed(scenario: AmbiguousScenario) throws {
        let context = try makePreparedContext()
        defer { context.cleanup() }
        context.router.openQuickExpense()

        switch scenario {
        case .canEvaluateFalseWithoutError:
            context.factory.configure = { item in
                item.canEvaluateResult = false
                item.canEvaluateError = nil
            }
        case .replyFalseWithoutError, .foreignDomainWithLACode, .unknownLADomainCode, .successTrueWithError:
            context.factory.configure = { item in
                item.canEvaluateResult = true
                item.canEvaluateError = nil
            }
        }

        context.router.authenticate(using: Self.policyB)
        #expect(context.factory.contexts.count == 1)
        let first = context.factory.contexts[0]

        switch scenario {
        case .canEvaluateFalseWithoutError:
            #expect(first.evaluatedPolicies.isEmpty)
        case .replyFalseWithoutError:
            first.deliver(false, nil)
        case .foreignDomainWithLACode:
            first.deliver(false, NSError(
                domain: "com.example.foreign",
                code: LAError.Code.userCancel.rawValue,
                userInfo: nil
            ))
        case .unknownLADomainCode:
            first.deliver(false, NSError(domain: LAErrorDomain, code: -98_765, userInfo: nil))
        case .successTrueWithError:
            first.deliver(true, laError(.authenticationFailed))
        }

        #expect(context.router.isAuthenticating == false)
        #expect(context.router.lastAuthOutcome == .failed)
        #expect(context.router.canAccessForm == false)
        #expect(context.router.isFormPresented == true)
        #expect(first.invalidateCount == 0)
        #expect(context.factory.contexts.count == 1)
        expectJournal(context.store.entries, [(Self.policyB, .failed)])

        context.factory.configure = { item in
            item.canEvaluateResult = true
            item.canEvaluateError = nil
        }
        context.router.authenticate(using: Self.policyB)
        #expect(context.factory.contexts.count == 2)
        let retryContext = context.factory.contexts[1]
        #expect(context.router.isAuthenticating == true)
        #expect(context.router.lastAuthOutcome == nil)
        #expect(context.router.canAccessForm == false)
        #expect(context.store.entries.count == 1)

        retryContext.deliver(true)
        #expect(context.router.isAuthenticating == false)
        #expect(context.router.lastAuthOutcome == .success)
        #expect(context.router.canAccessForm == true)
        expectJournal(context.store.entries, [
            (Self.policyB, .failed),
            (Self.policyB, .success),
        ])
    }

    @Test
    func prefillBelongsToOneProtectedRequest() throws {
        let prefill = QuickExpensePrefill(title: "Test", amountMinor: 85_000)
        let other = QuickExpensePrefill(title: "Other", amountMinor: 12_300)
        let context = try makePreparedContext()
        defer { context.cleanup() }
        let router = context.router
        router.setUIReady(false)

        OpenQuickExpensePrefilledIntent.requestOpen(router: router, prefill: prefill)
        #expect(router.isFormPresented == false)
        #expect(router.prefill == prefill)

        OpenQuickExpensePrefilledIntent.requestOpen(router: router, prefill: other)
        #expect(router.isFormPresented == false)
        #expect(router.prefill == prefill)
        #expect(context.factory.contexts.isEmpty)
        #expect(context.store.entries.isEmpty)

        router.setUIReady(true)
        #expect(router.isFormPresented == true)
        #expect(router.prefill == prefill)
        #expect(router.canAccessForm == false)

        router.authenticate(using: Self.policyB)
        #expect(context.factory.contexts.count == 1)
        OpenQuickExpensePrefilledIntent.requestOpen(router: router, prefill: other)
        #expect(router.prefill == prefill)
        #expect(router.canAccessForm == false)
        #expect(context.factory.contexts.count == 1)

        context.factory.contexts[0].deliver(true)
        #expect(router.canAccessForm == true)
        #expect(router.prefill == prefill)

        OpenQuickExpensePrefilledIntent.requestOpen(router: router, prefill: other)
        router.openQuickExpense(prefill: other)
        #expect(router.prefill == prefill)
        #expect(router.isFormPresented == true)
        #expect(router.canAccessForm == true)
        #expect(context.factory.contexts.count == 1)
        expectJournal(context.store.entries, [(Self.policyB, .success)])

        let binding = router.isFormPresentedBinding()
        binding.wrappedValue = false
        #expect(router.isFormPresented == false)
        #expect(router.prefill == nil)
        #expect(router.canAccessForm == false)
        #expect(router.isAuthenticating == false)
        #expect(router.lastAuthOutcome == nil)

        binding.wrappedValue = true
        #expect(router.isFormPresented == true)
        #expect(router.prefill == nil)
        #expect(router.canAccessForm == false)
        #expect(router.isAuthenticating == false)
        #expect(context.factory.contexts.count == 1)
        expectJournal(context.store.entries, [(Self.policyB, .success)])
    }

    @Test
    func widgetLinkCannotBypassAuthentication() throws {
        let context = try makePreparedContext()
        defer { context.cleanup() }
        let router = context.router
        let url = WidgetLaunch.quickExpenseURL

        WidgetLaunchHandling.handleURL(url, diagnostics: context.store, router: router)
        #expect(router.isFormPresented == true)
        #expect(router.canAccessForm == false)
        #expect(context.factory.contexts.isEmpty)
        #expect(context.store.entries.count == 1)
        #expect(context.store.entries[0].event == DiagnosticEvent.widgetLaunchRequested)
        #expect(context.store.entries[0].event == "widget_launch_requested")
        #expect(context.store.entries[0].availability == "виджет-ссылка")
        #expect(context.store.entries[0].resultText == url.absoluteString)

        router.authenticate(using: Self.policyB)
        #expect(context.factory.contexts.count == 1)
        #expect(router.canAccessForm == false)
        context.factory.contexts[0].deliver(false, laError(.userCancel))

        #expect(router.lastAuthOutcome == .cancelled)
        #expect(router.canAccessForm == false)
        #expect(context.store.entries.count == 2)
        #expect(context.store.entries[0].event == "widget_launch_requested")
        expectJournal(Array(context.store.entries.dropFirst()), [(Self.policyB, .cancelled)])

        router.closeForm()
        #expect(router.isFormPresented == false)
        #expect(router.prefill == nil)
        #expect(router.lastAuthOutcome == nil)
        #expect(router.canAccessForm == false)

        router.setUIReady(true)
        #expect(router.isFormPresented == false)
        #expect(router.canAccessForm == false)
        #expect(context.store.entries.count == 2)
    }

    @Test
    func inactiveDefersAccessWithoutRestart() throws {
        let context = try makePreparedContext()
        defer { context.cleanup() }
        let router = context.router
        router.openQuickExpense()

        router.authenticate(using: Self.policyB)
        #expect(context.factory.contexts.count == 1)
        let attempt = context.factory.contexts[0]
        #expect(router.isAuthenticating == true)

        router.setScenePhase(.inactive)
        #expect(router.canAccessForm == false)
        #expect(router.isAuthenticating == true)
        #expect(attempt.invalidateCount == 0)
        #expect(context.store.entries.isEmpty)

        attempt.deliver(true)
        #expect(router.canAccessForm == false)
        #expect(router.isAuthenticating == false)
        #expect(attempt.invalidateCount == 0)
        #expect(context.factory.contexts.count == 1)
        expectJournal(context.store.entries, [(Self.policyB, .success)])

        router.setScenePhase(.active)
        #expect(router.canAccessForm == true)
        #expect(router.isFormPresented == true)
        #expect(context.factory.contexts.count == 1)
        #expect(attempt.invalidateCount == 0)
        expectJournal(context.store.entries, [(Self.policyB, .success)])

        router.setScenePhase(.active)
        #expect(router.canAccessForm == true)
        #expect(router.isAuthenticating == false)
        #expect(context.factory.contexts.count == 1)
        expectJournal(context.store.entries, [(Self.policyB, .success)])
    }

    @Test
    func backgroundRevokesGrantUntilNewSuccess() throws {
        let prefill = QuickExpensePrefill(title: "Test", amountMinor: 85_000)
        let context = try makePreparedContext(prefill: prefill)
        defer { context.cleanup() }
        let router = context.router

        router.authenticate(using: Self.policyB)
        context.factory.contexts[0].deliver(true)
        #expect(router.canAccessForm == true)
        #expect(router.prefill == prefill)
        expectJournal(context.store.entries, [(Self.policyB, .success)])

        router.setScenePhase(.inactive)
        #expect(router.canAccessForm == false)

        router.setScenePhase(.background)
        #expect(router.canAccessForm == false)
        #expect(router.isAuthenticating == false)
        #expect(context.factory.contexts[0].invalidateCount == 0)

        router.setScenePhase(.active)
        #expect(router.isFormPresented == true)
        #expect(router.canAccessForm == false)
        #expect(router.prefill == prefill)
        #expect(router.isAuthenticating == false)
        #expect(context.factory.contexts.count == 1)
        expectJournal(context.store.entries, [(Self.policyB, .success)])

        router.authenticate(using: Self.policyB)
        #expect(context.factory.contexts.count == 2)
        #expect(router.isAuthenticating == true)
        #expect(router.canAccessForm == false)
        let secondAttempt = context.factory.contexts[1]
        secondAttempt.deliver(true)

        #expect(router.canAccessForm == true)
        #expect(router.prefill == prefill)
        #expect(router.isAuthenticating == false)
        #expect(router.lastAuthOutcome == .success)
        expectJournal(context.store.entries, [
            (Self.policyB, .success),
            (Self.policyB, .success),
        ])
    }

    @Test
    func lateSuccessCannotCompleteNextAttempt() throws {
        let context = try makePreparedContext()
        defer { context.cleanup() }
        let router = context.router
        router.openQuickExpense()

        router.authenticate(using: Self.policyB)
        #expect(context.factory.contexts.count == 1)
        let bioContext = context.factory.contexts[0]

        router.setScenePhase(.background)
        #expect(router.isAuthenticating == false)
        #expect(router.canAccessForm == false)
        #expect(bioContext.invalidateCount == 1)
        expectJournal(context.store.entries, [(Self.policyB, .interrupted)])

        router.setScenePhase(.background)
        #expect(bioContext.invalidateCount == 1)
        #expect(router.isAuthenticating == false)
        #expect(context.store.entries.count == 1)

        router.setScenePhase(.active)
        #expect(router.isFormPresented == true)
        #expect(router.canAccessForm == false)
        #expect(router.isAuthenticating == false)
        #expect(context.factory.contexts.count == 1)

        router.authenticate(using: Self.policyD)
        #expect(context.factory.contexts.count == 2)
        let deviceOwnerContext = context.factory.contexts[1]
        #expect(rawPolicies(deviceOwnerContext.canEvaluatePolicies) == [Self.policyD.rawValue])
        #expect(rawPolicies(deviceOwnerContext.evaluatedPolicies) == [Self.policyD.rawValue])
        #expect(deviceOwnerContext.evaluatedPolicies.count == 1)
        #expect(router.isAuthenticating == true)
        #expect(router.lastAuthOutcome == nil)
        #expect(router.canAccessForm == false)
        #expect(context.store.entries.count == 1)

        bioContext.deliver(true)
        #expect(router.isAuthenticating == true)
        #expect(router.lastAuthOutcome == nil)
        #expect(router.canAccessForm == false)
        #expect(router.isFormPresented == true)
        #expect(deviceOwnerContext.invalidateCount == 0)
        #expect(context.store.entries.count == 1)

        deviceOwnerContext.deliver(false, laError(.userCancel))
        #expect(router.isAuthenticating == false)
        #expect(router.lastAuthOutcome == .cancelled)
        #expect(router.canAccessForm == false)
        expectJournal(context.store.entries, [
            (Self.policyB, .interrupted),
            (Self.policyD, .cancelled),
        ])
    }

    @Test(arguments: DismissalKind.allCases)
    func dismissalInvalidatesBeforeCallback(kind: DismissalKind) throws {
        let prefill = QuickExpensePrefill(title: "Test", amountMinor: 85_000)
        let context = try makePreparedContext(prefill: prefill)
        defer { context.cleanup() }
        let router = context.router
        #expect(router.prefill == prefill)
        #expect(router.isFormPresented == true)

        router.authenticate(using: Self.policyB)
        #expect(context.factory.contexts.count == 1)
        let attempt = context.factory.contexts[0]
        #expect(router.isAuthenticating == true)
        attempt.replyOnInvalidate = (false, laError(.appCancel))

        switch kind {
        case .closeForm:
            router.closeForm()
        case .bindingFalse:
            router.isFormPresentedBinding().wrappedValue = false
        case .uiNotReady:
            router.setUIReady(false)
        }

        #expect(router.isFormPresented == false)
        #expect(router.prefill == nil)
        #expect(router.lastAuthOutcome == nil)
        #expect(router.isAuthenticating == false)
        #expect(router.canAccessForm == false)
        #expect(attempt.invalidateCount == 1)
        #expect(context.factory.contexts.count == 1)
        expectJournal(context.store.entries, [(Self.policyB, .interrupted)])

        attempt.deliver(true)
        #expect(router.isFormPresented == false)
        #expect(router.prefill == nil)
        #expect(router.lastAuthOutcome == nil)
        #expect(router.isAuthenticating == false)
        #expect(router.canAccessForm == false)
        #expect(attempt.invalidateCount == 1)
        #expect(context.factory.contexts.count == 1)
        expectJournal(context.store.entries, [(Self.policyB, .interrupted)])

        router.setUIReady(false)
        router.setUIReady(true)
        #expect(router.isFormPresented == false)
        #expect(router.prefill == nil)
        #expect(router.canAccessForm == false)
        #expect(context.store.entries.count == 1)
    }

    @Test
    func onlyAuthorizedFormCanDisableProtection() throws {
        let suiteName = UUID().uuidString
        let defaults = try makeCleanDefaults(suiteName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = FakeDiagnosticLogStore()
        let factory = ContextFactory()
        let router = makeRouter(
            defaults: defaults,
            diagnostics: store,
            factory: factory,
            prepareDefaultState: true
        )
        #expect(router.isProtectionEnabled == true)

        router.disableProtectionAndClose()
        #expect(router.isProtectionEnabled == true)
        #expect(router.isFormPresented == false)
        #expect(router.canAccessForm == false)

        let prefill = QuickExpensePrefill(title: "Test", amountMinor: 85_000)
        router.openQuickExpense(prefill: prefill)
        #expect(router.isFormPresented == true)
        #expect(router.canAccessForm == false)

        router.disableProtectionAndClose()
        #expect(router.isProtectionEnabled == true)
        #expect(router.isFormPresented == true)
        #expect(router.prefill == prefill)
        #expect(router.canAccessForm == false)
        #expect(store.entries.isEmpty)

        router.authenticate(using: Self.policyB)
        #expect(router.isAuthenticating == true)
        router.disableProtectionAndClose()
        #expect(router.isProtectionEnabled == true)
        #expect(router.isAuthenticating == true)
        #expect(router.isFormPresented == true)
        #expect(router.canAccessForm == false)
        #expect(factory.contexts.count == 1)
        #expect(factory.contexts[0].invalidateCount == 0)
        #expect(store.entries.isEmpty)

        factory.contexts[0].deliver(true)
        #expect(router.canAccessForm == true)
        #expect(router.lastAuthOutcome == .success)
        expectJournal(store.entries, [(Self.policyB, .success)])

        router.setScenePhase(.inactive)
        #expect(router.canAccessForm == false)
        router.disableProtectionAndClose()
        #expect(router.isProtectionEnabled == true)
        #expect(router.isFormPresented == true)
        #expect(router.prefill == prefill)

        router.setScenePhase(.active)
        #expect(router.isFormPresented == true)
        #expect(router.canAccessForm == true)
        #expect(router.isProtectionEnabled == true)

        router.disableProtectionAndClose()
        #expect(router.isProtectionEnabled == false)
        #expect(router.isFormPresented == false)
        #expect(router.prefill == nil)
        #expect(router.canAccessForm == false)
        #expect(router.isAuthenticating == false)
        expectJournal(store.entries, [(Self.policyB, .success)])

        let restartedStore = FakeDiagnosticLogStore()
        let restartedFactory = ContextFactory()
        let restarted = makeRouter(
            defaults: defaults,
            diagnostics: restartedStore,
            factory: restartedFactory,
            prepareDefaultState: false
        )
        #expect(restarted.isProtectionEnabled == false)
        #expect(restarted.canAccessForm == false)
        restarted.setScenePhase(.active)
        restarted.setUIReady(true)
        restarted.openQuickExpense()
        #expect(restarted.isFormPresented == true)
        #expect(restarted.canAccessForm == true)
        #expect(restartedFactory.contexts.isEmpty)
    }

    @Test
    func diagnosticFailureDoesNotDecideAccess() throws {
        let suiteName = UUID().uuidString
        let defaults = try makeCleanDefaults(suiteName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = ThrowingDiagnosticLogStore()
        let factory = ContextFactory()
        let router = QuickExpenseRouter(
            defaults: defaults,
            diagnostics: store,
            makeContext: { factory.makeContext() }
        )
        router.setScenePhase(.active)
        router.setUIReady(true)
        router.enableProtection()
        router.openQuickExpense()

        router.authenticate(using: Self.policyB)
        #expect(router.isAuthenticating == true)
        #expect(router.canAccessForm == false)
        #expect(store.saveCallCount == 0)

        let bioContext = factory.contexts[0]
        bioContext.deliver(false, laError(.authenticationFailed))
        #expect(router.lastAuthOutcome == .denied)
        #expect(router.isAuthenticating == false)
        #expect(router.canAccessForm == false)
        #expect(router.isFormPresented == true)
        #expect(store.saveCallCount == 1)
        #expect(factory.contexts.count == 1)

        router.authenticate(using: Self.policyD)
        #expect(factory.contexts.count == 2)
        #expect(router.canAccessForm == false)
        #expect(router.isAuthenticating == true)
        #expect(store.saveCallCount == 1)

        factory.contexts[1].deliver(true)
        #expect(router.lastAuthOutcome == .success)
        #expect(router.isAuthenticating == false)
        #expect(router.canAccessForm == true)
        #expect(store.saveCallCount == 2)

        let batches = store.savedBatches
        #expect(batches.count == 2)
        #expect(batches.first?.last != nil)
        #expect(batches.last?.last != nil)
        if let firstEntry = batches.first?.last, let lastEntry = batches.last?.last {
            expectJournal([firstEntry], [(Self.policyB, .denied)])
            expectJournal([lastEntry], [(Self.policyD, .success)])
        }
    }

    private func makeCleanDefaults(suiteName: String) throws -> UserDefaults {
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    private func makeRouter(
        defaults: UserDefaults?,
        diagnostics: (any DiagnosticLogPersisting)?,
        factory: ContextFactory,
        prepareDefaultState: Bool
    ) -> QuickExpenseRouter {
        let router = QuickExpenseRouter(
            defaults: defaults,
            diagnostics: diagnostics,
            makeContext: { factory.makeContext() }
        )
        if prepareDefaultState {
            router.setScenePhase(.active)
            router.setUIReady(true)
            router.enableProtection()
        }
        return router
    }

    private func makePreparedContext(prefill: QuickExpensePrefill? = nil) throws -> PreparedContext {
        let suiteName = UUID().uuidString
        let defaults = try makeCleanDefaults(suiteName: suiteName)
        let store = FakeDiagnosticLogStore()
        let factory = ContextFactory()
        let router = makeRouter(
            defaults: defaults,
            diagnostics: store,
            factory: factory,
            prepareDefaultState: true
        )
        if let prefill {
            router.openQuickExpense(prefill: prefill)
        }
        return PreparedContext(
            suiteName: suiteName,
            defaults: defaults,
            store: store,
            factory: factory,
            router: router
        )
    }

    private func laError(_ code: LAError.Code) -> NSError {
        NSError(domain: LAErrorDomain, code: code.rawValue, userInfo: nil)
    }

    private func rawPolicies(_ policies: [LAPolicy]) -> [Int] {
        policies.map(\.rawValue)
    }

    private func expectRussianReason(_ reason: String, prefill: QuickExpensePrefill? = nil) {
        #expect(!reason.isEmpty)
        #expect(reason.unicodeScalars.contains { $0.value >= 0x0400 && $0.value <= 0x04FF })
        #expect(!reason.contains("850"))
        #expect(!reason.contains("85 000"))
        if let prefill {
            #expect(!reason.contains(prefill.title))
        }
    }

    private func expectJournal(
        _ entries: [DiagnosticEntry],
        _ expected: [(LAPolicy, ExpenseAuthOutcome)]
    ) {
        #expect(entries.count == expected.count)
        for (index, pair) in expected.enumerated() where entries.indices.contains(index) {
            let entry = entries[index]
            let expectedAvailability = pair.0.rawValue == Self.policyB.rawValue ? "biometrics" : "deviceOwner"
            #expect(entry.experimentId == "POC-12")
            #expect(entry.event == "expense_authentication")
            #expect(entry.source == DiagnosticLaunchSourceDetector.detect())
            #expect(entry.availability == expectedAvailability)
            #expect(entry.resultText == pair.1.rawValue)
            #expect(entry.timestamp.timeIntervalSince1970 > 0)
        }
    }
}

@MainActor
private final class PreparedContext {
    let suiteName: String
    let defaults: UserDefaults
    let store: FakeDiagnosticLogStore
    let factory: ContextFactory
    let router: QuickExpenseRouter

    init(
        suiteName: String,
        defaults: UserDefaults,
        store: FakeDiagnosticLogStore,
        factory: ContextFactory,
        router: QuickExpenseRouter
    ) {
        self.suiteName = suiteName
        self.defaults = defaults
        self.store = store
        self.factory = factory
        self.router = router
    }

    func cleanup() {
        defaults.removePersistentDomain(forName: suiteName)
    }
}

@MainActor
private final class ControlledAuthenticationContext: ExpenseAuthenticationContext {
    var canEvaluateResult = true
    var canEvaluateError: NSError?
    var replyOnInvalidate: (Bool, (any Error)?)?

    private(set) var canEvaluatePolicies: [LAPolicy] = []
    private(set) var evaluatedPolicies: [LAPolicy] = []
    private(set) var reasons: [String] = []
    private(set) var callOrder: [String] = []
    private(set) var invalidateCount = 0
    private var replies: [@MainActor (Bool, (any Error)?) -> Void] = []

    func canEvaluate(_ policy: LAPolicy, error: inout NSError?) -> Bool {
        canEvaluatePolicies.append(policy)
        callOrder.append("canEvaluate")
        error = canEvaluateError
        return canEvaluateResult
    }

    func evaluate(
        _ policy: LAPolicy,
        reason: String,
        reply: @escaping @MainActor (Bool, (any Error)?) -> Void
    ) {
        evaluatedPolicies.append(policy)
        reasons.append(reason)
        callOrder.append("evaluate")
        replies.append(reply)
    }

    func invalidate() {
        invalidateCount += 1
        callOrder.append("invalidate")
        if let replyOnInvalidate, let reply = replies.first {
            reply(replyOnInvalidate.0, replyOnInvalidate.1)
        }
    }

    func deliver(_ success: Bool, _ error: (any Error)? = nil, replyIndex: Int = 0) {
        guard replies.indices.contains(replyIndex) else {
            Issue.record("Attempted to deliver reply when evaluate was not called")
            return
        }
        replies[replyIndex](success, error)
    }
}

@MainActor
private final class ContextFactory {
    private(set) var contexts: [ControlledAuthenticationContext] = []
    var configure: (@MainActor (ControlledAuthenticationContext) -> Void)?

    func makeContext() -> any ExpenseAuthenticationContext {
        let context = ControlledAuthenticationContext()
        configure?(context)
        contexts.append(context)
        return context
    }
}

private final class ThrowingDiagnosticLogStore: DiagnosticLogPersisting, @unchecked Sendable {
    private let lock = NSLock()
    private var batches: [[DiagnosticEntry]] = []

    var saveCallCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return batches.count
    }

    var savedBatches: [[DiagnosticEntry]] {
        lock.lock()
        defer { lock.unlock() }
        return batches
    }

    func loadEntries() -> DiagnosticLogLoadResult {
        .empty
    }

    func saveEntries(_ entries: [DiagnosticEntry]) throws {
        lock.lock()
        batches.append(entries)
        lock.unlock()
        throw DiagnosticLogStoreError.invalidData
    }
}
