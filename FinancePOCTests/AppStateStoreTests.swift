import Foundation
import Testing
@testable import FinancePOC

struct AppStateStoreTests {
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeSnapshot(
        controlLabel: String = UUID().uuidString,
        expenses: [Expense] = []
    ) -> AppStateSnapshot {
        AppStateSnapshot(
            controlLabel: controlLabel,
            initialBalanceMinor: 1_000_000,
            expenses: expenses
        )
    }

    private func fileURL(in directoryURL: URL) -> URL {
        directoryURL.appendingPathComponent("app-state.json")
    }

    @Test func emptyDirectoryReportsFirstLaunch() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = FileAppStateStore(directoryURL: directoryURL)
        guard case .empty = store.loadSnapshot() else {
            Issue.record("Expected .empty for an empty directory")
            return
        }
    }

    @Test func saveThenLoadReturnsEqualSnapshot() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = FileAppStateStore(directoryURL: directoryURL)
        let snapshot = makeSnapshot()
        try store.saveSnapshot(snapshot)
        guard case .snapshot(let loaded) = store.loadSnapshot() else {
            Issue.record("Expected .snapshot after save")
            return
        }
        #expect(loaded == snapshot)
    }

    @Test func reloadsDemoExpensesWithAcceptanceBalance() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let expenses = [
            Expense(amountMinor: 85_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000)),
            Expense(amountMinor: 1_250, createdAt: Date(timeIntervalSince1970: 1_700_000_060))
        ]
        try FileAppStateStore(directoryURL: directoryURL).saveSnapshot(makeSnapshot(expenses: expenses))
        let reloaded = FileAppStateStore(directoryURL: directoryURL)
        guard case .snapshot(let snapshot) = reloaded.loadSnapshot() else {
            Issue.record("Expected .snapshot after reload")
            return
        }
        #expect(snapshot.expenses.map(\.id) == expenses.map(\.id))
        #expect(snapshot.expenses == expenses)
        let store = ExpenseStore(snapshot: snapshot)
        #expect(store.balanceMinor == 913_750)
    }

    @Test func keepsControlLabelStableAcrossSaves() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let label = UUID().uuidString
        let store = FileAppStateStore(directoryURL: directoryURL)
        try store.saveSnapshot(makeSnapshot(controlLabel: label))
        guard case .snapshot(let first) = store.loadSnapshot() else {
            Issue.record("Expected .snapshot after first save")
            return
        }
        try store.saveSnapshot(first)
        guard case .snapshot(let second) = store.loadSnapshot() else {
            Issue.record("Expected .snapshot after second save")
            return
        }
        #expect(first.controlLabel == label)
        #expect(second.controlLabel == label)
    }

    @Test func leavesNoTemporaryFilesAfterSaves() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = FileAppStateStore(directoryURL: directoryURL)
        try store.saveSnapshot(makeSnapshot())
        try store.saveSnapshot(makeSnapshot())
        let entries = try FileManager.default.contentsOfDirectory(atPath: directoryURL.path)
        #expect(entries == ["app-state.json"])
    }

    @Test func corruptBytesFailRead() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        try Data("not json".utf8).write(to: fileURL(in: directoryURL))
        let store = FileAppStateStore(directoryURL: directoryURL)
        guard case .failedRead = store.loadSnapshot() else {
            Issue.record("Expected .failedRead for corrupt bytes")
            return
        }
    }

    @Test func repeatedCorruptReadsDoNotModifyFile() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let fileURL = fileURL(in: directoryURL)
        let garbage = Data("not json".utf8)
        try garbage.write(to: fileURL)
        let store = FileAppStateStore(directoryURL: directoryURL)
        guard case .failedRead = store.loadSnapshot() else {
            Issue.record("Expected .failedRead for corrupt bytes")
            return
        }
        guard case .failedRead = store.loadSnapshot() else {
            Issue.record("Expected .failedRead on repeated read")
            return
        }
        let after = try Data(contentsOf: fileURL)
        #expect(after == garbage)
    }

    @Test func incompleteJsonFailsRead() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        try Data("{\"version\": 1}".utf8).write(to: fileURL(in: directoryURL))
        let store = FileAppStateStore(directoryURL: directoryURL)
        guard case .failedRead = store.loadSnapshot() else {
            Issue.record("Expected .failedRead for incomplete JSON")
            return
        }
    }

    @Test func unknownVersionFailsRead() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let snapshot = AppStateSnapshot(
            version: 999,
            controlLabel: UUID().uuidString,
            initialBalanceMinor: 1_000_000
        )
        try FileAppStateStore(directoryURL: directoryURL).saveSnapshot(snapshot)
        let store = FileAppStateStore(directoryURL: directoryURL)
        guard case .failedRead(let error) = store.loadSnapshot(),
              let storeError = error as? AppStateStoreError,
              case .unknownVersion(999) = storeError else {
            Issue.record("Expected .failedRead(.unknownVersion(999))")
            return
        }
    }

    @Test func emptyFileFailsRead() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        try Data().write(to: fileURL(in: directoryURL))
        let store = FileAppStateStore(directoryURL: directoryURL)
        guard case .failedRead = store.loadSnapshot() else {
            Issue.record("Expected .failedRead for empty file")
            return
        }
    }

    @Test func missingDirectoryFailsRead() {
        let store = FileAppStateStore(directoryURL: nil)
        guard case .failedRead(let error) = store.loadSnapshot(),
              let storeError = error as? AppStateStoreError,
              case .missingDirectory = storeError else {
            Issue.record("Expected .failedRead(.missingDirectory) without a directory")
            return
        }
    }
}
