import SwiftUI
import WidgetKit

struct TestWidgetView: View {
    var entry: TestWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(entry.body)
                .font(.footnote)
                .multilineTextAlignment(.leading)
            if let url = WidgetLaunch.expenseShortcutURL {
                Link(destination: url) {
                    Image(systemName: "plus")
                        .font(.headline)
                        .frame(width: 44, height: 36)
                        .background(.tint.opacity(0.15), in: Capsule())
                }
                .accessibilityLabel("Запустить команду «Сохранить быстрый расход»")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding()
        .widgetURL(WidgetLaunch.quickExpenseURL)
        .containerBackground(for: .widget) {
            Color(.systemBackground)
        }
    }
}
