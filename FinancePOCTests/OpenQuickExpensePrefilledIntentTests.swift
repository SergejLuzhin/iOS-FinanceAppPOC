import AppIntents
import Testing

@testable import FinancePOC

struct OpenQuickExpensePrefilledIntentContractTests {
    @Test func openAppWhenRunIsTrue() {
        #expect(OpenQuickExpensePrefilledIntent.openAppWhenRun)
    }

    @Test func titleIsExpected() {
        #expect(OpenQuickExpensePrefilledIntent.title == LocalizedStringResource("Быстрый расход (форма)"))
    }
}

struct OpenQuickExpensePrefilledIntentRoutingTests {
    @Test func requestWithPrefillBeforeUIReadyIsDeferred() {
        let router = QuickExpenseRouter()
        OpenQuickExpensePrefilledIntent.requestOpen(
            router: router,
            prefill: QuickExpensePrefill(title: "кофе", amountMinor: 85_000)
        )
        #expect(router.isFormPresented == false)
        #expect(router.prefill == QuickExpensePrefill(title: "кофе", amountMinor: 85_000))
        router.setUIReady(true)
        #expect(router.isFormPresented == true)
        #expect(router.prefill == QuickExpensePrefill(title: "кофе", amountMinor: 85_000))
    }

    @Test func requestWithPrefillWhenUIReadyOpensForm() {
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        OpenQuickExpensePrefilledIntent.requestOpen(
            router: router,
            prefill: QuickExpensePrefill(title: "кофе", amountMinor: 85_050)
        )
        #expect(router.isFormPresented == true)
        #expect(router.prefill == QuickExpensePrefill(title: "кофе", amountMinor: 85_050))
    }

    @Test func repeatedPrefillRequestKeepsSingleOpenForm() {
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        OpenQuickExpensePrefilledIntent.requestOpen(
            router: router,
            prefill: QuickExpensePrefill(title: "кофе", amountMinor: 85_000)
        )
        OpenQuickExpensePrefilledIntent.requestOpen(
            router: router,
            prefill: QuickExpensePrefill(title: "такси", amountMinor: 90_000)
        )
        #expect(router.isFormPresented == true)
        #expect(router.prefill == QuickExpensePrefill(title: "кофе", amountMinor: 85_000))
    }

    @Test func closeFormClearsPrefillAndAllowsNewPayload() {
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        router.openQuickExpense(prefill: QuickExpensePrefill(title: "кофе", amountMinor: 85_000))
        router.closeForm()
        #expect(router.isFormPresented == false)
        #expect(router.prefill == nil)
        router.openQuickExpense(prefill: QuickExpensePrefill(title: "такси", amountMinor: 90_000))
        #expect(router.isFormPresented == true)
        #expect(router.prefill == QuickExpensePrefill(title: "такси", amountMinor: 90_000))
    }

    @Test func plainOpenQuickExpenseLeavesPrefillNil() {
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        router.openQuickExpense()
        #expect(router.isFormPresented == true)
        #expect(router.prefill == nil)
    }

    @Test func pendingPrefillRequestExecutesOnlyOnceOnRepeatedUIReady() {
        let router = QuickExpenseRouter()
        router.openQuickExpense(prefill: QuickExpensePrefill(title: "кофе", amountMinor: 85_000))
        router.setUIReady(true)
        #expect(router.isFormPresented == true)
        router.closeForm()
        router.setUIReady(true)
        #expect(router.isFormPresented == false)
    }
}

struct QuickExpenseRouterPresentationBindingTests {
    @Test func dismissingThroughBindingClearsPrefill() {
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        router.openQuickExpense(prefill: QuickExpensePrefill(title: "кофе", amountMinor: 85_000))
        let binding = router.isFormPresentedBinding()
        binding.wrappedValue = false
        #expect(router.isFormPresented == false)
        #expect(router.prefill == nil)
    }

    @Test func reopeningAfterBindingDismissOpensEmptyForm() {
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        router.openQuickExpense(prefill: QuickExpensePrefill(title: "кофе", amountMinor: 85_000))
        router.isFormPresentedBinding().wrappedValue = false
        router.openQuickExpense()
        #expect(router.isFormPresented == true)
        #expect(router.prefill == nil)
    }

    @Test func settingBindingTrueOpensEmptyForm() {
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        router.isFormPresentedBinding().wrappedValue = true
        #expect(router.isFormPresented == true)
        #expect(router.prefill == nil)
    }
}

struct AmountTextFormattingTests {
    @Test func formatsMinorUnitsToText() {
        #expect(AmountParsing.amountText(fromMinor: 85_000) == "850")
        #expect(AmountParsing.amountText(fromMinor: 85_050) == "850,50")
        #expect(AmountParsing.amountText(fromMinor: 1_250) == "12,50")
        #expect(AmountParsing.amountText(fromMinor: 100) == "1")
        #expect(AmountParsing.amountText(fromMinor: 5) == "0,05")
    }

    @Test func rejectsNonPositiveMinorUnits() {
        #expect(AmountParsing.amountText(fromMinor: 0) == nil)
        #expect(AmountParsing.amountText(fromMinor: -100) == nil)
    }

    @Test(arguments: [1, 5, 50, 100, 125, 85_000, 85_005, 85_050, 1_000_000])
    func roundTripWithParseMinor(minor: Int) {
        let text = AmountParsing.amountText(fromMinor: minor)
        #expect(text != nil)
        #expect(AmountParsing.parseMinor(from: text ?? "") == minor)
    }
}

struct PrefilledFormModelTests {
    @Test func formModelInitializedWithPrefilledAmountCanSave() {
        let amountText = AmountParsing.amountText(fromMinor: 85_000)
        let formModel = ExpenseFormModel(amountText: amountText ?? "")
        #expect(formModel.parsedAmountMinor == 85_000)
        #expect(formModel.canSave)
    }

    @Test func formModelWithoutPrefillCannotSave() {
        let amountText = AmountParsing.amountText(fromMinor: 0)
        let formModel = ExpenseFormModel(amountText: amountText ?? "")
        #expect(formModel.amountText.isEmpty)
        #expect(formModel.canSave == false)
    }

    @Test func diagnosticResultTextIncludesNonEmptyTitle() {
        let expense = Expense(amountMinor: 85_000)
        let result = AddExpenseSheetView.diagnosticResultText(expense: expense, titleText: "  кофе  ")
        #expect(result == "id \(expense.id.uuidString), сумма 85000 коп., название кофе")
    }

    @Test func diagnosticResultTextOmitsEmptyTitle() {
        let expense = Expense(amountMinor: 85_000)
        let result = AddExpenseSheetView.diagnosticResultText(expense: expense, titleText: "   ")
        #expect(result == "id \(expense.id.uuidString), сумма 85000 коп.")
    }
}
