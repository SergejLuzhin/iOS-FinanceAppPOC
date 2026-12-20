import Foundation
import Testing
@testable import FinancePOC

struct WidgetSnapshotTests {
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func fileURL(in directoryURL: URL) -> URL {
        directoryURL.appendingPathComponent("widget-snapshot.json")
    }

    private func makeSnapshot(
        label: String = "TESTLABEL",
        balanceMinor: Int = 913_750,
        updatedAt: Date = Date(timeIntervalSince1970: 1_700_000_000),
        changeNumber: Int = 1
    ) -> WidgetSnapshot {
        WidgetSnapshot(
            label: label,
            balanceMinor: balanceMinor,
            updatedAt: updatedAt,
            changeNumber: changeNumber
        )
    }

    @Test func saveThenLoadReturnsEqualSnapshot() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = WidgetSnapshotStore(containerURL: directoryURL)
        let snapshot = makeSnapshot()
        try store.saveSnapshot(snapshot)
        guard case .snapshot(let loaded) = store.loadSnapshot() else {
            Issue.record("Expected .snapshot after save")
            return
        }
        #expect(loaded == snapshot)
    }

    @Test func consecutiveWritesIncrementChangeNumber() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = WidgetSnapshotStore(containerURL: directoryURL)
        let first = try store.writeCurrentState(balanceMinor: 913_750)
        let second = try store.writeCurrentState(balanceMinor: 913_750)
        let third = try store.writeCurrentState(balanceMinor: 913_750)
        #expect(first.changeNumber == 1)
        #expect(second.changeNumber == 2)
        #expect(third.changeNumber == 3)
        #expect(Set([first.label, second.label, third.label]).count == 3)
    }

    @Test func corruptBytesFailRead() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        try Data("not json".utf8).write(to: fileURL(in: directoryURL))
        let store = WidgetSnapshotStore(containerURL: directoryURL)
        guard case .failedRead = store.loadSnapshot() else {
            Issue.record("Expected .failedRead for corrupt bytes")
            return
        }
    }

    @Test func emptyFileFailsRead() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        try Data().write(to: fileURL(in: directoryURL))
        let store = WidgetSnapshotStore(containerURL: directoryURL)
        guard case .failedRead = store.loadSnapshot() else {
            Issue.record("Expected .failedRead for empty file")
            return
        }
    }

    @Test func unknownVersionFailsRead() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let snapshot = WidgetSnapshot(
            version: 999,
            label: "TESTLABEL",
            balanceMinor: 913_750,
            updatedAt: Date(timeIntervalSince1970: 1_700_000_000),
            changeNumber: 1
        )
        try WidgetSnapshotStore(containerURL: directoryURL).saveSnapshot(snapshot)
        let store = WidgetSnapshotStore(containerURL: directoryURL)
        guard case .failedRead(let error) = store.loadSnapshot(),
              let storeError = error as? WidgetSnapshotStoreError,
              case .unknownVersion(999) = storeError else {
            Issue.record("Expected .failedRead(.unknownVersion(999))")
            return
        }
    }

    @Test func nilContainerReportsUnavailable() {
        let store = WidgetSnapshotStore(containerURL: nil)
        guard case .containerUnavailable = store.loadSnapshot() else {
            Issue.record("Expected .containerUnavailable without a container")
            return
        }
    }

    @Test func missingFileReportsEmpty() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = WidgetSnapshotStore(containerURL: directoryURL)
        guard case .empty = store.loadSnapshot() else {
            Issue.record("Expected .empty when the snapshot file is missing")
            return
        }
    }

    @Test func deleteSnapshotReportsEmpty() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = WidgetSnapshotStore(containerURL: directoryURL)
        try store.saveSnapshot(makeSnapshot())
        try store.deleteSnapshot()
        guard case .empty = store.loadSnapshot() else {
            Issue.record("Expected .empty after delete")
            return
        }
    }

    @Test func corruptPreviousResetsChangeNumber() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        try Data("not json".utf8).write(to: fileURL(in: directoryURL))
        let store = WidgetSnapshotStore(containerURL: directoryURL)
        let snapshot = try store.writeCurrentState(balanceMinor: 1_000_000)
        #expect(snapshot.changeNumber == 1)
        guard case .snapshot(let loaded) = store.loadSnapshot() else {
            Issue.record("Expected .snapshot after rewrite")
            return
        }
        #expect(loaded.version == snapshot.version)
        #expect(loaded.label == snapshot.label)
        #expect(loaded.balanceMinor == snapshot.balanceMinor)
        #expect(loaded.changeNumber == snapshot.changeNumber)
        #expect(abs(loaded.updatedAt.timeIntervalSince(snapshot.updatedAt)) < 1)
    }

    @Test func leavesNoTemporaryFilesAfterWrites() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = WidgetSnapshotStore(containerURL: directoryURL)
        try store.writeCurrentState(balanceMinor: 913_750)
        try store.writeCurrentState(balanceMinor: 913_750)
        try store.writeCorruptedSnapshot()
        let entries = try FileManager.default.contentsOfDirectory(atPath: directoryURL.path)
        #expect(entries == ["widget-snapshot.json"])
    }

    @Test func writeCurrentStateUsesProvidedBalance() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = WidgetSnapshotStore(containerURL: directoryURL)
        let zero = try store.writeCurrentState(balanceMinor: 0)
        #expect(zero.balanceMinor == 0)
        let negative = try store.writeCurrentState(balanceMinor: -5_000)
        #expect(negative.balanceMinor == -5_000)
        guard case .snapshot(let loaded) = store.loadSnapshot() else {
            Issue.record("Expected .snapshot after writes")
            return
        }
        #expect(loaded.balanceMinor == -5_000)
    }

    @Test func writeCorruptedSnapshotFailsRead() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = WidgetSnapshotStore(containerURL: directoryURL)
        try store.saveSnapshot(makeSnapshot())
        try store.writeCorruptedSnapshot()
        guard case .failedRead = store.loadSnapshot() else {
            Issue.record("Expected .failedRead after corrupted write")
            return
        }
    }
}