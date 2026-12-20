import Foundation

enum WidgetLaunch {
    static let urlScheme = "financepoc"
    static let quickExpenseHost = "quick-expense"

    static var quickExpenseURL: URL {
        URL(string: "\(urlScheme)://\(quickExpenseHost)")!
    }

    static func isQuickExpenseRequest(_ url: URL) -> Bool {
        url.scheme == urlScheme && url.host == quickExpenseHost
    }
}