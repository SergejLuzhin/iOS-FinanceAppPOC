import Foundation

enum WidgetText {
    static func bodyText(marketing: String?, build: String?) -> String {
        let marketingPart = marketing ?? "неизвестно"
        let buildPart = build ?? "неизвестно"
        return "Тестовый виджет FinancePOC\nсборка \(marketingPart) (\(buildPart))"
    }

    static func bodyText(snapshotState: WidgetSnapshotLoadResult) -> String {
        switch snapshotState {
        case let .snapshot(snapshot):
            return [
                balanceText(fromMinor: snapshot.balanceMinor),
                "Изм. №\(snapshot.changeNumber) · \(timestampText(from: snapshot.updatedAt))",
                "Метка: \(snapshot.label)"
            ].joined(separator: "\n")
        case .containerUnavailable:
            return "App Group недоступен\nснимок не читается"
        case .empty:
            return "Снимок не записан\nзапишите снимок в приложении"
        case .failedRead:
            return "Ошибка чтения снимка"
        }
    }

    private static func balanceText(fromMinor minor: Int) -> String {
        let sign = minor < 0 ? "-" : ""
        let absoluteMinor = abs(minor)
        let rubles = absoluteMinor / 100
        let kopecks = absoluteMinor % 100
        let kopecksText = kopecks < 10 ? "0\(kopecks)" : "\(kopecks)"
        return "\(sign)\(rubles),\(kopecksText) ₽"
    }

    private static func timestampText(from date: Date) -> String {
        Self.timestampFormatter.string(from: date)
    }

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "dd.MM HH:mm"
        return formatter
    }()
}