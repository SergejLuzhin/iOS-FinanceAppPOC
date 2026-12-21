import Foundation
import Testing
@testable import FinancePOC

struct BackupImportTests {
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeSnapshot(
        controlLabel: String = UUID().uuidString,
        initialBalanceMinor: Int = 1_000_000,
        expenses: [Expense] = []
    ) -> AppStateSnapshot {
        AppStateSnapshot(
            controlLabel: controlLabel,
            initialBalanceMinor: initialBalanceMinor,
            expenses: expenses
        )
    }

    private func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private func writeBackupFile(_ file: BackupFile, in directory: URL, name: String = "backup.json") throws -> URL {
        let data = try encoder().encode(file)
        let url = directory.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }

    @Test func readerReturnsFileWrittenByExportWriter() throws {
        let folderURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folderURL) }
        let expenses = [
            Expense(amountMinor: 85_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000)),
            Expense(amountMinor: 1_250, createdAt: Date(timeIntervalSince1970: 1_700_000_060))
        ]
        let snapshot = makeSnapshot(controlLabel: "label-round-trip", expenses: expenses)
        let file = BackupFile(exportedAt: Date(timeIntervalSince1970: 1_700_100_000), snapshot: snapshot)
        let fileURL = try BackupFolderWriter().write(file, to: folderURL)
        let read = try BackupFileReader().readAndValidate(at: fileURL)
        #expect(read == file)
        #expect(read.formatVersion == BackupFile.currentFormatVersion)
        #expect(read.snapshot.controlLabel == "label-round-trip")
        #expect(read.snapshot.initialBalanceMinor == 1_000_000)
        #expect(read.snapshot.expenses == expenses)
        #expect(read.snapshot.expenses.map(\.id) == expenses.map(\.id))
    }

    @Test func readerRejectsUnknownFormatVersion() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let exportedAt = Date(timeIntervalSince1970: 1_700_000_000)
        for version in [2, 0] {
            let url = try writeBackupFile(
                BackupFile(formatVersion: version, exportedAt: exportedAt, snapshot: makeSnapshot()),
                in: directoryURL,
                name: "backup-v\(version).json"
            )
            do {
                _ = try BackupFileReader().readAndValidate(at: url)
                Issue.record("Expected unknownFormatVersion for formatVersion \(version)")
            } catch let error as BackupImportError {
                guard case .unknownFormatVersion(let rejected) = error else {
                    Issue.record("Expected unknownFormatVersion, got \(error)")
                    return
                }
                #expect(rejected == version)
            }
        }
    }

    @Test func readerRejectsUnknownSnapshotVersion() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let snapshot = AppStateSnapshot(
            version: 2,
            controlLabel: "label-snapshot-v2",
            initialBalanceMinor: 1_000_000
        )
        let url = try writeBackupFile(
            BackupFile(exportedAt: Date(timeIntervalSince1970: 1_700_000_000), snapshot: snapshot),
            in: directoryURL
        )
        do {
            _ = try BackupFileReader().readAndValidate(at: url)
            Issue.record("Expected unknownSnapshotVersion")
        } catch let error as BackupImportError {
            guard case .unknownSnapshotVersion(let rejected) = error else {
                Issue.record("Expected unknownSnapshotVersion, got \(error)")
                return
            }
            #expect(rejected == 2)
        }
    }

    @Test func readerRejectsCorruptedJSON() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let validData = try encoder().encode(BackupFile(snapshot: makeSnapshot()))
        let truncatedURL = directoryURL.appendingPathComponent("truncated.json")
        try Data(validData.prefix(validData.count / 2)).write(to: truncatedURL)
        let textURL = directoryURL.appendingPathComponent("plain-text.json")
        try Data("not a backup file".utf8).write(to: textURL)
        for url in [truncatedURL, textURL] {
            do {
                _ = try BackupFileReader().readAndValidate(at: url)
                Issue.record("Expected invalidData for \(url.lastPathComponent)")
            } catch let error as BackupImportError {
                guard case .invalidData = error else {
                    Issue.record("Expected invalidData, got \(error)")
                    return
                }
            }
        }
    }

    @Test func readerRejectsEmptyFile() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let url = directoryURL.appendingPathComponent("empty.json")
        try Data().write(to: url)
        do {
            _ = try BackupFileReader().readAndValidate(at: url)
            Issue.record("Expected invalidData for empty file")
        } catch let error as BackupImportError {
            guard case .invalidData = error else {
                Issue.record("Expected invalidData, got \(error)")
                return
            }
        }
    }

    @Test func readerRejectsFileWithoutRequiredFields() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let missingSnapshotJSON = #"{"formatVersion":1,"exportedAt":"2026-12-19T10:00:00Z"}"#
        let missingLabelJSON = #"{"formatVersion":1,"exportedAt":"2026-12-19T10:00:00Z","snapshot":{"version":1,"initialBalanceMinor":1000000,"expenses":[]}}"#
        let missingSnapshotURL = directoryURL.appendingPathComponent("missing-snapshot.json")
        try Data(missingSnapshotJSON.utf8).write(to: missingSnapshotURL)
        let missingLabelURL = directoryURL.appendingPathComponent("missing-label.json")
        try Data(missingLabelJSON.utf8).write(to: missingLabelURL)
        for url in [missingSnapshotURL, missingLabelURL] {
            do {
                _ = try BackupFileReader().readAndValidate(at: url)
                Issue.record("Expected invalidData for \(url.lastPathComponent)")
            } catch let error as BackupImportError {
                guard case .invalidData = error else {
                    Issue.record("Expected invalidData, got \(error)")
                    return
                }
            }
        }
    }

    @Test func readerRejectsDuplicateExpenseIDs() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let sharedID = UUID()
        let expenses = [
            Expense(id: sharedID, amountMinor: 10_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000)),
            Expense(id: sharedID, amountMinor: 20_000, createdAt: Date(timeIntervalSince1970: 1_700_000_060))
        ]
        let url = try writeBackupFile(
            BackupFile(exportedAt: Date(timeIntervalSince1970: 1_700_100_000), snapshot: makeSnapshot(expenses: expenses)),
            in: directoryURL
        )
        do {
            _ = try BackupFileReader().readAndValidate(at: url)
            Issue.record("Expected duplicateExpenseID")
        } catch let error as BackupImportError {
            guard case .duplicateExpenseID(let duplicated) = error else {
                Issue.record("Expected duplicateExpenseID, got \(error)")
                return
            }
            #expect(duplicated == sharedID)
        }
    }

    @Test func readerAndFlowAcceptFileWithoutExpenses() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let exportedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let snapshot = makeSnapshot(controlLabel: "label-empty")
        let url = try writeBackupFile(BackupFile(exportedAt: exportedAt, snapshot: snapshot), in: directoryURL)
        let read = try BackupFileReader().readAndValidate(at: url)
        #expect(read.snapshot.expenses == [])
        var outcome: BackupImportOutcome?
        let flow = BackupImportFlow(onFinish: { outcome = $0 })
        flow.filePicked([url])
        guard case .previewed(let summary)? = outcome else {
            Issue.record("Expected .previewed outcome")
            return
        }
        #expect(summary.expenseCount == 0)
        #expect(summary.exportedAt == exportedAt)
    }

    @Test func readerThrowsForMissingPath() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let missingURL = directoryURL.appendingPathComponent("missing.json")
        #expect(throws: (any Error).self) {
            _ = try BackupFileReader().readAndValidate(at: missingURL)
        }
    }

    @Test func summaryFormatterIsDeterministicAndIncludesDateAndCount() throws {
        let exportedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let expectedFormatter = DateFormatter()
        expectedFormatter.locale = Locale(identifier: "ru_RU")
        expectedFormatter.dateFormat = "dd.MM.yyyy HH:mm"
        let expectedDateText = expectedFormatter.string(from: exportedAt)
        let first = BackupImportSummaryFormatter.detailsText(exportedAt: exportedAt, expenseCount: 3)
        let second = BackupImportSummaryFormatter.detailsText(exportedAt: exportedAt, expenseCount: 3)
        #expect(first == second)
        #expect(first.contains(expectedDateText))
        #expect(first.contains("3"))
    }

    @Test func flowPreviewDoesNotWriteState() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let persisting = FileAppStateStore(directoryURL: directoryURL)
        let expenses = [Expense(amountMinor: 85_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000))]
        let snapshot = makeSnapshot(expenses: expenses)
        let exportedAt = Date(timeIntervalSince1970: 1_700_100_000)
        let url = try writeBackupFile(BackupFile(exportedAt: exportedAt, snapshot: snapshot), in: directoryURL)
        var outcome: BackupImportOutcome?
        let flow = BackupImportFlow(onFinish: { outcome = $0 })
        flow.filePicked([url])
        guard case .previewed(let summary)? = outcome else {
            Issue.record("Expected .previewed outcome")
            return
        }
        #expect(summary.expenseCount == 1)
        #expect(summary.exportedAt == exportedAt)
        let stateFileURL = directoryURL.appendingPathComponent("app-state.json")
        #expect(!FileManager.default.fileExists(atPath: stateFileURL.path))
        guard case .empty = persisting.loadSnapshot() else {
            Issue.record("Expected no state written before confirmation")
            return
        }
    }

    @Test func flowPickerCancelledProducesNoStateWrite() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let persisting = FileAppStateStore(directoryURL: directoryURL)
        var outcome: BackupImportOutcome?
        let flow = BackupImportFlow(onFinish: { outcome = $0 })
        flow.pickerCancelled()
        #expect(outcome == .cancelled)
        let stateFileURL = directoryURL.appendingPathComponent("app-state.json")
        #expect(!FileManager.default.fileExists(atPath: stateFileURL.path))
        guard case .empty = persisting.loadSnapshot() else {
            Issue.record("Expected no state written after picker cancellation")
            return
        }
    }

    @Test func flowReportsFailedOutcomeForCorruptFile() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let persisting = FileAppStateStore(directoryURL: directoryURL)
        let oldSnapshot = makeSnapshot(
            controlLabel: "old-label",
            expenses: [Expense(amountMinor: 85_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000))]
        )
        try persisting.saveSnapshot(oldSnapshot)
        let corruptURL = directoryURL.appendingPathComponent("corrupt.json")
        try Data("{broken".utf8).write(to: corruptURL)
        var outcome: BackupImportOutcome?
        let flow = BackupImportFlow(onFinish: { outcome = $0 })
        flow.filePicked([corruptURL])
        guard case .failed? = outcome else {
            Issue.record("Expected .failed outcome")
            return
        }
        guard case .snapshot(let loaded) = persisting.loadSnapshot() else {
            Issue.record("Expected old snapshot to remain")
            return
        }
        #expect(loaded == oldSnapshot)
    }

    @Test func flowReportsFailedOutcomeWhenReplaceFails() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let persisting = FileAppStateStore(directoryURL: directoryURL)
        let oldSnapshot = makeSnapshot(
            controlLabel: "old-label",
            expenses: [Expense(amountMinor: 85_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000))]
        )
        try persisting.saveSnapshot(oldSnapshot)
        let incomingSnapshot = makeSnapshot(controlLabel: "incoming-label")
        let url = try writeBackupFile(
            BackupFile(exportedAt: Date(timeIntervalSince1970: 1_700_100_000), snapshot: incomingSnapshot),
            in: directoryURL
        )
        var outcome: BackupImportOutcome?
        let flow = BackupImportFlow(onFinish: { outcome = $0 })
        flow.filePicked([url])
        guard case .previewed? = outcome else {
            Issue.record("Expected .previewed outcome")
            return
        }
        flow.restoreConfirmed(persisting: FailingPersisting())
        guard case .failed? = outcome else {
            Issue.record("Expected .failed outcome when save fails")
            return
        }
        guard case .snapshot(let loaded) = persisting.loadSnapshot() else {
            Issue.record("Expected old snapshot to remain after failed replace")
            return
        }
        #expect(loaded == oldSnapshot)
    }

    @Test func flowRestoresWholeSnapshotFromValidFile() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let persisting = FileAppStateStore(directoryURL: directoryURL)
        let extraExpense = Expense(
            id: UUID(),
            amountMinor: 85_000,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let oldSnapshot = makeSnapshot(controlLabel: "old-label", expenses: [extraExpense])
        try persisting.saveSnapshot(oldSnapshot)
        let backupExpenses = [
            Expense(amountMinor: 85_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000)),
            Expense(amountMinor: 1_250, createdAt: Date(timeIntervalSince1970: 1_700_000_060))
        ]
        let backupSnapshot = makeSnapshot(
            controlLabel: "backup-label",
            initialBalanceMinor: 500_000,
            expenses: backupExpenses
        )
        let exportedAt = Date(timeIntervalSince1970: 1_700_100_000)
        let url = try writeBackupFile(BackupFile(exportedAt: exportedAt, snapshot: backupSnapshot), in: directoryURL)
        var outcome: BackupImportOutcome?
        let flow = BackupImportFlow(onFinish: { outcome = $0 })
        flow.filePicked([url])
        guard case .previewed(let summary)? = outcome else {
            Issue.record("Expected .previewed outcome")
            return
        }
        #expect(summary.expenseCount == 2)
        flow.restoreConfirmed(persisting: persisting)
        guard case .restored(let restored)? = outcome else {
            Issue.record("Expected .restored outcome")
            return
        }
        #expect(restored == backupSnapshot)
        guard case .snapshot(let loaded) = persisting.loadSnapshot() else {
            Issue.record("Expected restored snapshot on disk")
            return
        }
        #expect(loaded == backupSnapshot)
        #expect(loaded.controlLabel == "backup-label")
        #expect(loaded.initialBalanceMinor == 500_000)
        #expect(loaded.expenses.map(\.id) == backupExpenses.map(\.id))
        #expect(!loaded.expenses.contains { $0.id == extraExpense.id })
        let restoredStore = ExpenseStore(snapshot: loaded)
        #expect(restoredStore.balanceMinor == 500_000 - 85_000 - 1_250)
    }

    @Test func importDoesNotMutateDiagnosticLog() throws {
        let stateDirectoryURL = try makeTemporaryDirectory()
        let logDirectoryURL = try makeTemporaryDirectory()
        defer {
            try? FileManager.default.removeItem(at: stateDirectoryURL)
            try? FileManager.default.removeItem(at: logDirectoryURL)
        }
        let logPersisting = FileDiagnosticLogStore(directoryURL: logDirectoryURL)
        let fixedTimestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let entries = [
            DiagnosticEntry(
                id: UUID(),
                timestamp: fixedTimestamp,
                source: .icon,
                event: DiagnosticEvent.appLaunch,
                availability: "журнал до импорта"
            ),
            DiagnosticEntry(
                id: UUID(),
                timestamp: fixedTimestamp,
                source: .icon,
                event: DiagnosticEvent.expenseSaved,
                resultText: "существующая запись"
            )
        ]
        try logPersisting.saveEntries(entries)
        let persisting = FileAppStateStore(directoryURL: stateDirectoryURL)
        let url = try writeBackupFile(
            BackupFile(exportedAt: Date(timeIntervalSince1970: 1_700_100_000), snapshot: makeSnapshot()),
            in: stateDirectoryURL
        )
        let flow = BackupImportFlow(onFinish: { _ in })
        flow.filePicked([url])
        flow.restoreConfirmed(persisting: persisting)
        guard case .entries(let loaded) = logPersisting.loadEntries() else {
            Issue.record("Expected diagnostic log to remain")
            return
        }
        #expect(loaded == entries)
    }

    @Test func flowReportsFailedOutcomeWithoutPickedFile() throws {
        var outcome: BackupImportOutcome?
        let flow = BackupImportFlow(onFinish: { outcome = $0 })
        flow.filePicked([])
        guard case .failed? = outcome else {
            Issue.record("Expected .failed outcome for empty urls")
            return
        }
    }
}

private struct FailingPersisting: AppStatePersisting {
    func loadSnapshot() -> AppStateLoadResult {
        .empty
    }

    func saveSnapshot(_ snapshot: AppStateSnapshot) throws {
        throw FakePersistingError.writeFailed
    }

    func withLock<T>(_ body: () throws -> T) throws -> T { try body() }
}

private enum FakePersistingError: Error {
    case writeFailed
}
