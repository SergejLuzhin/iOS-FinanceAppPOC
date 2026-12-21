import Foundation

enum WidgetLaunch {
    static let urlScheme = "financepoc"
    static let quickExpenseHost = "quick-expense"
    static let expenseShortcutURL = shortcutURL(named: "Сохранить быстрый расход")

    static func shortcutURL(named name: String) -> URL? {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "shortcuts"
        components.host = "run-shortcut"
        components.queryItems = [URLQueryItem(name: "name", value: name)]
        return components.url
    }

    static var quickExpenseURL: URL {
        URL(string: "\(urlScheme)://\(quickExpenseHost)")!
    }

    static func isQuickExpenseRequest(_ url: URL) -> Bool {
        url.scheme == urlScheme && url.host == quickExpenseHost
    }
}

struct WidgetLaunchMarker: Codable, Equatable, Sendable {
    var writtenAt: Date
}

enum WidgetLaunchMarkerError: Error {
    case missingContainer
}

final class WidgetLaunchMarkerStore {
    private let containerURL: URL?
    private let fileName: String

    init(containerURL: URL?, fileName: String = "widget-launch-marker-v2.json") {
        self.containerURL = containerURL
        self.fileName = fileName
    }

    func writeMarker(writtenAt: Date = Date()) throws {
        guard let containerURL else {
            throw WidgetLaunchMarkerError.missingContainer
        }
        let data = try JSONEncoder().encode(WidgetLaunchMarker(writtenAt: writtenAt))
        try FileManager.default.createDirectory(at: containerURL, withIntermediateDirectories: true)
        try data.write(to: containerURL.appendingPathComponent(fileName), options: .atomic)
    }

    func consumeMarker() -> Date? {
        guard let containerURL else { return nil }
        let fileURL = containerURL.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return nil }
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        do {
            try FileManager.default.removeItem(at: fileURL)
            return try JSONDecoder().decode(WidgetLaunchMarker.self, from: data).writtenAt
        } catch {
            return nil
        }
    }
}
