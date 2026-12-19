import Foundation
import Testing
@testable import FinancePOC

struct BackupExportTests {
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

    private func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    @Test func backupFileCarriesFormatVersionDateAndSnapshot() throws {
        let expenses = [
            Expense(amountMinor: 85_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000)),
            Expense(amountMinor: 1_250, createdAt: Date(timeIntervalSince1970: 1_700_000_060))
        ]
        let snapshot = makeSnapshot(expenses: expenses)
        let exportedAt = Date(timeIntervalSince1970: 1_700_100_000)
        let file = BackupFile(exportedAt: exportedAt, snapshot: snapshot)
        #expect(file.formatVersion == BackupFile.currentFormatVersion)
        #expect(file.formatVersion == 1)
        #expect(file.snapshot == snapshot)
        #expect(file.snapshot.controlLabel == snapshot.controlLabel)
        #expect(file.snapshot.expenses == expenses)
        #expect(file.exportedAt == exportedAt)
    }

    @Test func backupFileRoundTripsThroughEncodeDecode() throws {
        let expenses = [Expense(amountMinor: 12_50, createdAt: Date(timeIntervalSince1970: 1_700_000_060))]
        let original = BackupFile(
            exportedAt: Date(timeIntervalSince1970: 1_700_000_000),
            snapshot: makeSnapshot(expenses: expenses)
        )
        let data = try encoder().encode(original)
        let decoded = try decoder().decode(BackupFile.self, from: data)
        #expect(decoded == original)
    }

    @Test func backupFileRoundTripsWithEmptyExpenses() throws {
        let original = BackupFile(
            exportedAt: Date(timeIntervalSince1970: 1_700_000_000),
            snapshot: makeSnapshot()
        )
        let data = try encoder().encode(original)
        let decoded = try decoder().decode(BackupFile.self, from: data)
        #expect(decoded.snapshot.expenses == [])
        #expect(decoded == original)
    }

    @Test func encodedBackupHasStage08ContractStructure() throws {
        let snapshot = makeSnapshot(
            expenses: [Expense(amountMinor: 85_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000))]
        )
        let data = try encoder().encode(BackupFile(snapshot: snapshot))
        let object = try JSONSerialization.jsonObject(with: data)
        guard let document = object as? [String: Any] else {
            Issue.record("Expected a top-level JSON object")
            return
        }
        #expect(document["formatVersion"] as? Int == 1)
        #expect(document["exportedAt"] is String)
        guard let snapshotObject = document["snapshot"] as? [String: Any] else {
            Issue.record("Expected a nested snapshot object")
            return
        }
        #expect(snapshotObject["version"] as? Int == AppStateSnapshot.currentVersion)
        #expect(snapshotObject["controlLabel"] as? String == snapshot.controlLabel)
        #expect(snapshotObject["initialBalanceMinor"] as? Int == snapshot.initialBalanceMinor)
        let snapshotData = try JSONSerialization.data(withJSONObject: snapshotObject)
        let decodedSnapshot = try decoder().decode(AppStateSnapshot.self, from: snapshotData)
        #expect(decodedSnapshot == snapshot)
    }

    @Test func backupFileNameIsDeterministic() throws {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let exportedAt = try #require(formatter.date(from: "20261219-143005"))
        let name = BackupFileNameFormatter.fileName(exportedAt: exportedAt)
        #expect(name == "financepoc-backup-20261219-143005.json")
        #expect(BackupFileNameFormatter.fileName(exportedAt: exportedAt) == name)
    }

    @Test func differentDatesProduceDifferentNames() throws {
        let first = BackupFileNameFormatter.fileName(
            exportedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let second = BackupFileNameFormatter.fileName(
            exportedAt: Date(timeIntervalSince1970: 1_700_000_061)
        )
        #expect(first != second)
    }

    @Test func writerStoresDecodableFileWithoutTemporaryResidues() throws {
        let folderURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folderURL) }
        let expenses = [
            Expense(amountMinor: 85_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000)),
            Expense(amountMinor: 1_250, createdAt: Date(timeIntervalSince1970: 1_700_000_060))
        ]
        let snapshot = makeSnapshot(expenses: expenses)
        let file = BackupFile(snapshot: snapshot)
        let writer = BackupFolderWriter()
        let fileURL = try writer.write(file, to: folderURL)
        #expect(fileURL.lastPathComponent == BackupFileNameFormatter.fileName(exportedAt: file.exportedAt))
        #expect(FileManager.default.fileExists(atPath: fileURL.path))
        let data = try Data(contentsOf: fileURL)
        let decoded = try decoder().decode(BackupFile.self, from: data)
        #expect(decoded.snapshot == snapshot)
        #expect(decoded.snapshot.expenses == expenses)
        let entries = try FileManager.default.contentsOfDirectory(atPath: folderURL.path)
        #expect(entries.allSatisfy { !$0.contains(".tmp") })
    }

    @Test func writerSucceedsWithoutSecurityScope() throws {
        let folderURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folderURL) }
        let file = BackupFile(snapshot: makeSnapshot())
        let fileURL = try BackupFolderWriter().write(file, to: folderURL)
        #expect(FileManager.default.fileExists(atPath: fileURL.path))
        let data = try Data(contentsOf: fileURL)
        let decoded = try decoder().decode(BackupFile.self, from: data)
        #expect(decoded.snapshot.controlLabel == file.snapshot.controlLabel)
    }

    @Test func writeToMissingDirectoryThrows() throws {
        let missingURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let file = BackupFile(snapshot: makeSnapshot())
        #expect(throws: (any Error).self) {
            _ = try BackupFolderWriter().write(file, to: missingURL)
        }
    }

    @Test func cancelledFlowProducesNoFileAndNoSuccess() throws {
        let folderURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folderURL) }
        var outcome: BackupExportOutcome?
        let flow = BackupExportFlow(onFinish: { outcome = $0 })
        flow.pickerCancelled()
        #expect(outcome == .cancelled)
        let entries = try FileManager.default.contentsOfDirectory(atPath: folderURL.path)
        #expect(entries.isEmpty)
    }

    @Test func flowSavesFileAndReportsSavedOutcome() throws {
        let folderURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folderURL) }
        let expenses = [Expense(amountMinor: 85_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000))]
        let snapshot = makeSnapshot(expenses: expenses)
        var outcome: BackupExportOutcome?
        let flow = BackupExportFlow(onFinish: { outcome = $0 })
        flow.folderPicked([folderURL], snapshot: snapshot)
        guard case .saved(let fileURL)? = outcome else {
            Issue.record("Expected .saved outcome")
            return
        }
        let data = try Data(contentsOf: fileURL)
        let decoded = try decoder().decode(BackupFile.self, from: data)
        #expect(decoded.snapshot == snapshot)
        #expect(decoded.formatVersion == 1)
    }

    @Test func flowReportsFailedOutcomeWhenWriteImpossible() throws {
        let missingURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        var outcome: BackupExportOutcome?
        let flow = BackupExportFlow(onFinish: { outcome = $0 })
        flow.folderPicked([missingURL], snapshot: makeSnapshot())
        guard case .failed? = outcome else {
            Issue.record("Expected .failed outcome")
            return
        }
    }

    @Test func flowReportsFailedOutcomeWithoutPickedFolder() throws {
        var outcome: BackupExportOutcome?
        let flow = BackupExportFlow(onFinish: { outcome = $0 })
        flow.folderPicked([], snapshot: makeSnapshot())
        guard case .failed? = outcome else {
            Issue.record("Expected .failed outcome for empty urls")
            return
        }
    }

    @Test func exportDoesNotMutateSourceStore() throws {
        let folderURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folderURL) }
        var store = ExpenseStore(controlLabel: UUID().uuidString, initialBalanceMinor: 1_000_000)
        store.add(Expense(amountMinor: 85_000))
        store.add(Expense(amountMinor: 1_250))
        let before = store.appStateSnapshot()
        var outcome: BackupExportOutcome?
        let flow = BackupExportFlow(onFinish: { outcome = $0 })
        flow.folderPicked([folderURL], snapshot: before)
        guard case .saved? = outcome else {
            Issue.record("Expected .saved outcome")
            return
        }
        let after = store.appStateSnapshot()
        #expect(after == before)
        #expect(store.balanceMinor == 913_750)
        #expect(store.controlLabel == before.controlLabel)
        #expect(store.expenses.map(\.id) == before.expenses.map(\.id))
    }

    @Test func emptyExpenseSnapshotExportsValidFile() throws {
        let folderURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folderURL) }
        let snapshot = makeSnapshot()
        var outcome: BackupExportOutcome?
        let flow = BackupExportFlow(onFinish: { outcome = $0 })
        flow.folderPicked([folderURL], snapshot: snapshot)
        guard case .saved(let fileURL)? = outcome else {
            Issue.record("Expected .saved outcome")
            return
        }
        let data = try Data(contentsOf: fileURL)
        let decoded = try decoder().decode(BackupFile.self, from: data)
        #expect(decoded.snapshot.expenses == [])
        #expect(decoded.snapshot.controlLabel == snapshot.controlLabel)
        #expect(decoded.snapshot.initialBalanceMinor == snapshot.initialBalanceMinor)
    }
}