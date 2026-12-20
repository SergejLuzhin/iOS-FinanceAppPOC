import SwiftUI
import WidgetKit

struct TestWidgetView: View {
    var entry: TestWidgetEntry

    var body: some View {
        Text(entry.body)
            .font(.footnote)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding()
            .containerBackground(for: .widget) {
                Color(.systemBackground)
            }
    }
}