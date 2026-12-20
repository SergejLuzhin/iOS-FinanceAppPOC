import Foundation
import WidgetKit

struct TestWidgetEntry: TimelineEntry {
    let date: Date
    let body: String
}

struct TestWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> TestWidgetEntry {
        TestWidgetEntry(date: .now, body: WidgetText.bodyText(snapshotState: .empty))
    }

    func getSnapshot(in context: Context, completion: @escaping (TestWidgetEntry) -> Void) {
        completion(makeEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TestWidgetEntry>) -> Void) {
        let entry = makeEntry()
        completion(Timeline(entries: [entry], policy: .never))
    }

    private func makeEntry() -> TestWidgetEntry {
        let store = WidgetSnapshotStore(containerURL: WidgetSharedStorage.containerURL())
        return TestWidgetEntry(
            date: .now,
            body: WidgetText.bodyText(snapshotState: store.loadSnapshot())
        )
    }
}