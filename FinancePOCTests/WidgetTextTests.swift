import Foundation
import Testing
@testable import FinancePOC

struct WidgetTextTests {
    @Test func bodyTextContainsMarketingVersionAndBuild() {
        let text = WidgetText.bodyText(marketing: "1.0", build: "9")
        #expect(text.contains("Тестовый виджет FinancePOC"))
        #expect(text.contains("1.0"))
        #expect(text.contains("(9)"))
    }

    @Test func bodyTextWithoutAmountSymbols() {
        let text = WidgetText.bodyText(marketing: "1.0", build: "9")
        #expect(!text.contains("₽"))
        #expect(!text.contains("руб"))
        #expect(!text.contains("RUB"))
    }

    @Test func bodyTextHandlesMissingVersion() {
        let text = WidgetText.bodyText(marketing: nil, build: nil)
        #expect(text == "Тестовый виджет FinancePOC\nсборка неизвестно (неизвестно)")
    }
}