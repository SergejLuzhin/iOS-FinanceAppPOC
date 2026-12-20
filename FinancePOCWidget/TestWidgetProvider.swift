import Foundation
import WidgetKit

struct TestWidgetEntry: TimelineEntry {
    let date: Date
    let body: String
}

struct TestWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> TestWidgetEntry {
        TestWidgetEntry(date: .now, body: WidgetText.bodyText(snapshotState: .empty))
    }

    func snapshot(for configuration: TestWidgetConfigurationIntent, in context: Context) async -> TestWidgetEntry {
        makeEntry()
    }

    func timeline(for configuration: TestWidgetConfigurationIntent, in context: Context) async -> Timeline<TestWidgetEntry> {
        Timeline(entries: [makeEntry()], policy: .never)
    }

    private func makeEntry() -> TestWidgetEntry {
        let store = WidgetSnapshotStore(containerURL: WidgetSharedStorage.containerURL())
        return TestWidgetEntry(
            date: .now,
            body: WidgetText.bodyText(snapshotState: store.loadSnapshot())
        )
    }
}