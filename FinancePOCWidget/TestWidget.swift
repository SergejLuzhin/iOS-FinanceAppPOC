import SwiftUI
import WidgetKit

struct TestWidget: Widget {
    let kind = "FinancePOCWidgetTest"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: TestWidgetProvider()) { entry in
            TestWidgetView(entry: entry)
        }
        .configurationDisplayName("Тестовый виджет FinancePOC")
        .description("Этап 15 PoC: чтение снимка данных приложения.")
        .supportedFamilies([.systemSmall])
    }
}