import SwiftUI
import WidgetKit

struct TestWidget: Widget {
    let kind = WidgetKind.test

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: TestWidgetConfigurationIntent.self, provider: TestWidgetProvider()) { entry in
            TestWidgetView(entry: entry)
        }
        .configurationDisplayName("Тестовый виджет FinancePOC")
        .description("Этап 15 PoC: чтение снимка данных приложения.")
        .supportedFamilies([.systemSmall])
    }
}