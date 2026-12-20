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

    @Test func snapshotBodyTextContainsLabelBalanceChangeAndTime() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let snapshot = WidgetSnapshot(
            label: "A1B2C3D4",
            balanceMinor: 913_750,
            updatedAt: date,
            changeNumber: 2
        )
        let text = WidgetText.bodyText(snapshotState: .snapshot(snapshot))
        #expect(text.contains("A1B2C3D4"))
        #expect(text.contains("9137,50 ₽"))
        #expect(text.contains("Изм. №2"))
        #expect(text.contains(Self.expectedTimeText(from: date)))
    }

    @Test func snapshotBodyTextFormatsZeroAndNegativeBalance() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let zeroText = WidgetText.bodyText(snapshotState: .snapshot(
            WidgetSnapshot(label: "ZERO0000", balanceMinor: 0, updatedAt: date, changeNumber: 1)
        ))
        #expect(zeroText.contains("0,00 ₽"))
        let negativeText = WidgetText.bodyText(snapshotState: .snapshot(
            WidgetSnapshot(label: "NEG0NEG0", balanceMinor: -913_750, updatedAt: date, changeNumber: 1)
        ))
        #expect(negativeText.contains("-9137,50 ₽"))
    }

    @Test func absentStateTextHasNoBalance() {
        let text = WidgetText.bodyText(snapshotState: .empty)
        #expect(text.contains("Снимок не записан"))
        #expect(!text.contains("₽"))
        #expect(!text.contains("руб"))
        #expect(!text.contains("RUB"))
    }

    @Test func corruptStateTextHasNoBalance() {
        let text = WidgetText.bodyText(snapshotState: .failedRead(WidgetSnapshotStoreError.invalidData))
        #expect(text.contains("Ошибка чтения снимка"))
        #expect(!text.contains("₽"))
        #expect(!text.contains("руб"))
        #expect(!text.contains("RUB"))
    }

    @Test func containerUnavailableStateTextHasNoBalance() {
        let text = WidgetText.bodyText(snapshotState: .containerUnavailable)
        #expect(text.contains("App Group недоступен"))
        #expect(!text.contains("₽"))
        #expect(!text.contains("руб"))
        #expect(!text.contains("RUB"))
    }

    @Test func snapshotBodyTextFitsSmallWidgetLineBudget() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let text = WidgetText.bodyText(snapshotState: .snapshot(
            WidgetSnapshot(label: "A1B2C3D4", balanceMinor: 913_750, updatedAt: date, changeNumber: 2)
        ))
        #expect(text.components(separatedBy: "\n").count <= 3)
    }

    @Test func snapshotBodyTextPutsBalanceAndChangeInFirstLines() {
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let text = WidgetText.bodyText(snapshotState: .snapshot(
            WidgetSnapshot(label: "A1B2C3D4", balanceMinor: 913_750, updatedAt: date, changeNumber: 2)
        ))
        let lines = text.components(separatedBy: "\n")
        #expect(lines.first?.contains("9137,50 ₽") == true)
        #expect(lines.count > 1)
        #expect(lines[1].contains("Изм. №2"))
    }

    @Test func fallbackStatesHaveCompactText() {
        let texts = [
            WidgetText.bodyText(snapshotState: .empty),
            WidgetText.bodyText(snapshotState: .failedRead(WidgetSnapshotStoreError.invalidData)),
            WidgetText.bodyText(snapshotState: .containerUnavailable),
        ]
        for text in texts {
            #expect(text.components(separatedBy: "\n").count <= 2)
            #expect(!text.contains("₽"))
            #expect(!text.contains("руб"))
            #expect(!text.contains("RUB"))
        }
    }

    private static func expectedTimeText(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "dd.MM HH:mm"
        return formatter.string(from: date)
    }
}