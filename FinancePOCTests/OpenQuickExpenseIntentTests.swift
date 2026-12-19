import AppIntents
import Testing

@testable import FinancePOC

struct OpenQuickExpenseIntentContractTests {
    @Test func openAppWhenRunIsTrue() {
        #expect(OpenQuickExpenseIntent.openAppWhenRun)
    }

    @Test func titleIsExpected() {
        #expect(OpenQuickExpenseIntent.title == LocalizedStringResource("Быстрый расход"))
    }
}

@Suite(.serialized)
struct OpenQuickExpenseIntentRoutingTests {
    @Test func requestBeforeUIReadyOpensFormOnceReady() async {
        let router = QuickExpenseRouter()
        OpenQuickExpenseIntent.requestOpen(router: router)
        #expect(router.isFormPresented == false)
        router.setUIReady(true)
        #expect(router.isFormPresented == true)
    }

    @Test func requestWithReadyUIOpensForm() async {
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        OpenQuickExpenseIntent.requestOpen(router: router)
        #expect(router.isFormPresented == true)
    }

    @Test func repeatedRequestKeepsOpenForm() async {
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        OpenQuickExpenseIntent.requestOpen(router: router)
        OpenQuickExpenseIntent.requestOpen(router: router)
        #expect(router.isFormPresented == true)
    }

    @Test func performOpensSharedRouterForm() async throws {
        let shared = QuickExpenseRouter.shared
        shared.closeForm()
        shared.setUIReady(true)
        _ = try await OpenQuickExpenseIntent().perform()
        #expect(shared.isFormPresented == true)
        shared.closeForm()
    }
}