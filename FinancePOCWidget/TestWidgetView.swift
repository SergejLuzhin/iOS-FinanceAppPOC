import SwiftUI
import WidgetKit

struct TestWidgetView: View {
    var entry: TestWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(entry.body)
                .font(.footnote)
                .multilineTextAlignment(.leading)
            Button(intent: OpenQuickExpenseWidgetIntent()) {
                Text("Быстрый расход")
                    .font(.caption)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding()
        .widgetURL(WidgetLaunch.quickExpenseURL)
        .containerBackground(for: .widget) {
            Color(.systemBackground)
        }
    }
}