import Foundation

enum WidgetText {
    static func bodyText(marketing: String?, build: String?) -> String {
        let marketingPart = marketing ?? "неизвестно"
        let buildPart = build ?? "неизвестно"
        return "Тестовый виджет FinancePOC\nсборка \(marketingPart) (\(buildPart))"
    }
}