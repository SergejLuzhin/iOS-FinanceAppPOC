import Foundation
import Testing
@testable import FinancePOC

final class FakeTimelineReloader: WidgetTimelineReloading {
    private(set) var requestedKinds: [String] = []
    private let onReload: () -> Void

    init(onReload: @escaping () -> Void = {}) {
        self.onReload = onReload
    }

    func reloadTimelines(ofKind kind: String) {
        onReload()
        requestedKinds.append(kind)
    }
}

struct WidgetSnapshotPublisherTests {
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func publishWritesSnapshotWithIncrementingChangeNumber() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let publisher = WidgetSnapshotPublisher(
            snapshotStore: WidgetSnapshotStore(containerURL: directoryURL),
            timelineReloading: FakeTimelineReloader()
        )
        let first = try publisher.publish(balanceMinor: 913_750, sourceText: "тест") { _, _, _ in }
        let second = try publisher.publish(balanceMinor: 900_000, sourceText: "тест") { _, _, _ in }
        #expect(first.changeNumber == 1)
        #expect(second.changeNumber == 2)
        #expect(first.balanceMinor == 913_750)
        #expect(second.balanceMinor == 900_000)
        #expect(first.label != second.label)
    }

    @Test func publishLogsSavedThenReloadRequested() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let publisher = WidgetSnapshotPublisher(
            snapshotStore: WidgetSnapshotStore(containerURL: directoryURL),
            timelineReloading: FakeTimelineReloader()
        )
        var events: [String] = []
        var savedResultText: String?
        let snapshot = try publisher.publish(balanceMinor: 913_750, sourceText: "форма") { event, _, resultText in
            events.append(event)
            if event == DiagnosticEvent.widgetSnapshotSaved {
                savedResultText = resultText
            }
        }
        #expect(events == [
            DiagnosticEvent.widgetSnapshotSaved,
            DiagnosticEvent.widgetTimelineReloadRequested,
        ])
        #expect(savedResultText?.contains("источник форма") == true)
        #expect(savedResultText?.contains("изменение \(snapshot.changeNumber)") == true)
    }

    @Test func publishRequestsReloadForBothWidgets() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let reloader = FakeTimelineReloader()
        let publisher = WidgetSnapshotPublisher(
            snapshotStore: WidgetSnapshotStore(containerURL: directoryURL),
            timelineReloading: reloader
        )
        var reloadText: String?
        _ = try publisher.publish(balanceMinor: 913_750, sourceText: "тест") { event, _, text in
            if event == DiagnosticEvent.widgetTimelineReloadRequested { reloadText = text }
        }
        #expect(reloader.requestedKinds == [WidgetKind.test, WidgetKind.keypad])
        #expect(reloadText == "запрошен reload timelines kind FinancePOCWidgetTest, FinancePOCKeypad")
        #expect(WidgetKind.test == "FinancePOCWidgetTest")
    }

    @Test func publishWithUnavailableContainerLogsFailureWithoutReload() {
        let reloader = FakeTimelineReloader()
        let publisher = WidgetSnapshotPublisher(
            snapshotStore: WidgetSnapshotStore(containerURL: nil),
            timelineReloading: reloader
        )
        var events: [String] = []
        #expect(throws: (any Error).self) {
            _ = try publisher.publish(balanceMinor: 913_750, sourceText: "тест") { event, _, _ in
                events.append(event)
            }
        }
        #expect(events == [DiagnosticEvent.saveFailed])
        #expect(reloader.requestedKinds.isEmpty)
    }

    @Test func publishWritesSnapshotBeforeReloadRequest() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = WidgetSnapshotStore(containerURL: directoryURL)
        var stateAtReload: WidgetSnapshotLoadResult?
        let reloader = FakeTimelineReloader(onReload: {
            stateAtReload = store.loadSnapshot()
        })
        let publisher = WidgetSnapshotPublisher(snapshotStore: store, timelineReloading: reloader)
        let published = try publisher.publish(balanceMinor: 913_750, sourceText: "тест") { _, _, _ in }
        guard case .snapshot(let loadedAtReload) = stateAtReload else {
            Issue.record("Expected .snapshot at reload time")
            return
        }
        #expect(loadedAtReload.version == published.version)
        #expect(loadedAtReload.label == published.label)
        #expect(loadedAtReload.balanceMinor == published.balanceMinor)
        #expect(loadedAtReload.changeNumber == published.changeNumber)
        #expect(abs(loadedAtReload.updatedAt.timeIntervalSince(published.updatedAt)) < 1)
    }

    @Test func publishUsesBalanceFromCaller() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let publisher = WidgetSnapshotPublisher(
            snapshotStore: WidgetSnapshotStore(containerURL: directoryURL),
            timelineReloading: FakeTimelineReloader()
        )
        let zero = try publisher.publish(balanceMinor: 0, sourceText: "тест") { _, _, _ in }
        #expect(zero.balanceMinor == 0)
        let negative = try publisher.publish(balanceMinor: -5_000, sourceText: "тест") { _, _, _ in }
        #expect(negative.balanceMinor == -5_000)
        guard case .snapshot(let loaded) = WidgetSnapshotStore(containerURL: directoryURL).loadSnapshot() else {
            Issue.record("Expected .snapshot after publishes")
            return
        }
        #expect(loaded.balanceMinor == -5_000)
    }
}
