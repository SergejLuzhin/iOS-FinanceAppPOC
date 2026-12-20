import Foundation
import WidgetKit

struct TestWidgetEntry: TimelineEntry {
    let date: Date
    let body: String
}

struct TestWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> TestWidgetEntry {
        makeEntry()
    }

    func getSnapshot(in context: Context, completion: @escaping (TestWidgetEntry) -> Void) {
        completion(makeEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TestWidgetEntry>) -> Void) {
        let entry = makeEntry()
        completion(Timeline(entries: [entry], policy: .never))
    }

    private func makeEntry() -> TestWidgetEntry {
        TestWidgetEntry(
            date: .now,
            body: WidgetText.bodyText(
                marketing: bundleValue(forKey: "CFBundleShortVersionString"),
                build: bundleValue(forKey: "CFBundleVersion")
            )
        )
    }

    private func bundleValue(forKey key: String) -> String? {
        Bundle.main.object(forInfoDictionaryKey: key) as? String
    }
}