import Testing
@testable import FinancePOC

struct QuickExpenseRouterTests {
    @Test
    func routerStartsWithClosedForm() {
        let router = QuickExpenseRouter()
        #expect(router.isFormPresented == false)
    }

    @Test
    func openQuickExpenseWhenUIReadyOpensForm() {
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        router.openQuickExpense()
        #expect(router.isFormPresented == true)
    }

    @Test
    func openQuickExpenseBeforeUIReadyIsDeferred() {
        let router = QuickExpenseRouter()
        router.openQuickExpense()
        #expect(router.isFormPresented == false)
        router.setUIReady(true)
        #expect(router.isFormPresented == true)
    }

    @Test
    func deferredRequestExecutesOnlyOnceOnRepeatedUIReady() {
        let router = QuickExpenseRouter()
        router.openQuickExpense()
        router.setUIReady(true)
        #expect(router.isFormPresented == true)
        router.closeForm()
        router.setUIReady(true)
        #expect(router.isFormPresented == false)
    }

    @Test
    func multiplePendingRequestsOpenFormOnlyOnce() {
        let router = QuickExpenseRouter()
        router.openQuickExpense()
        router.openQuickExpense()
        router.openQuickExpense()
        router.setUIReady(true)
        #expect(router.isFormPresented == true)
        router.closeForm()
        router.setUIReady(true)
        #expect(router.isFormPresented == false)
    }

    @Test
    func openQuickExpenseIsIgnoredWhenFormAlreadyOpen() {
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        router.openQuickExpense()
        #expect(router.isFormPresented == true)
        router.openQuickExpense()
        #expect(router.isFormPresented == true)
    }

    @Test
    func closeFormAllowsReopenWithReadyUI() {
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        router.openQuickExpense()
        router.closeForm()
        #expect(router.isFormPresented == false)
        router.openQuickExpense()
        #expect(router.isFormPresented == true)
    }

    @Test
    func pendingRequestDoesNotReviveAfterCloseAndReactivate() {
        let router = QuickExpenseRouter()
        router.openQuickExpense()
        router.setUIReady(true)
        router.closeForm()
        router.setUIReady(true)
        router.setUIReady(true)
        #expect(router.isFormPresented == false)
    }
}