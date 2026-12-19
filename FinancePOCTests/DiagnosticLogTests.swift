import Foundation
import Testing
@testable import FinancePOC

struct DiagnosticLogTests {
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeEntry(
        event: String = "app_launch",
        experimentId: String? = nil,
        source: DiagnosticLaunchSource = .icon,
        availability: String? = nil,
        resultText: String? = nil,
        timestamp: Date = Date(timeIntervalSince1970: 1_700_000_000)
    ) -> DiagnosticEntry {
        DiagnosticEntry(
            timestamp: timestamp,
            experimentId: experimentId,
            source: source,
            event: event,
            availability: availability,
            resultText: resultText
        )
    }

    private func fileURL(in directoryURL: URL) -> URL {
        directoryURL.appendingPathComponent("diagnostics-log.json")
    }

    private func expectedTimestampText(from date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: date)
    }

    @Test func emptyDirectoryReportsFirstLaunch() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = FileDiagnosticLogStore(directoryURL: directoryURL)
        guard case .empty = store.loadEntries() else {
            Issue.record("Expected .empty for an empty directory")
            return
        }
    }

    @Test func saveThenLoadReturnsEqualEntries() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = FileDiagnosticLogStore(directoryURL: directoryURL)
        let entries = [
            makeEntry(event: "app_launch", availability: "состояние загружено", resultText: "метка A"),
            makeEntry(event: "expense_saved", availability: "сохранено на диск", resultText: "id 1")
        ]
        try store.saveEntries(entries)
        guard case .entries(let loaded) = store.loadEntries() else {
            Issue.record("Expected .entries after save")
            return
        }
        #expect(loaded == entries)
    }

    @Test func launchSaveRelaunchSequenceIsRestored() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let firstLaunch = makeEntry(event: "app_launch", source: .xcode, resultText: "запуск 1")
        let expenseSaved = makeEntry(
            event: "expense_saved",
            source: .xcode,
            resultText: "id 1, сумма 85000 коп.",
            timestamp: Date(timeIntervalSince1970: 1_700_000_060)
        )
        try FileDiagnosticLogStore(directoryURL: directoryURL).saveEntries([firstLaunch, expenseSaved])

        let secondLaunch = makeEntry(event: "app_launch", source: .icon, resultText: "запуск 2")
        let relaunchedStore = FileDiagnosticLogStore(directoryURL: directoryURL)
        var existing: [DiagnosticEntry] = []
        if case .entries(let loaded) = relaunchedStore.loadEntries() {
            existing = loaded
        }
        try relaunchedStore.saveEntries(existing + [secondLaunch])

        guard case .entries(let loaded) = FileDiagnosticLogStore(directoryURL: directoryURL).loadEntries() else {
            Issue.record("Expected .entries after relaunch")
            return
        }
        #expect(loaded.count == 3)
        #expect(loaded[0] == firstLaunch)
        #expect(loaded[1] == expenseSaved)
        #expect(loaded[2] == secondLaunch)
        #expect(loaded.map(\.event) == ["app_launch", "expense_saved", "app_launch"])
    }

    @Test func retentionLimitTrimsOldestEntries() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let entries = (0..<250).map { index in
            makeEntry(
                resultText: "запись \(index)",
                timestamp: Date(timeIntervalSince1970: 1_700_000_000 + Double(index))
            )
        }
        try FileDiagnosticLogStore(directoryURL: directoryURL).saveEntries(entries)
        guard case .entries(let loaded) = FileDiagnosticLogStore(directoryURL: directoryURL).loadEntries() else {
            Issue.record("Expected .entries after save")
            return
        }
        #expect(loaded.count == 200)
        #expect(loaded.first?.resultText == "запись 50")
        #expect(loaded.last?.resultText == "запись 249")
        #expect(loaded.map(\.resultText) == (50..<250).map { "запись \($0)" })
    }

    @Test func leavesNoTemporaryFilesAfterSaves() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = FileDiagnosticLogStore(directoryURL: directoryURL)
        try store.saveEntries([makeEntry()])
        try store.saveEntries([makeEntry(), makeEntry()])
        let entries = try FileManager.default.contentsOfDirectory(atPath: directoryURL.path)
        #expect(entries == ["diagnostics-log.json"])
    }

    @Test func loadDoesNotWriteToDirectory() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = FileDiagnosticLogStore(directoryURL: directoryURL)
        guard case .empty = store.loadEntries() else {
            Issue.record("Expected .empty before any save")
            return
        }
        let contents = try FileManager.default.contentsOfDirectory(atPath: directoryURL.path)
        #expect(contents.isEmpty)
    }

    @Test func corruptBytesFailReadAndDoNotModifyFile() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let fileURL = fileURL(in: directoryURL)
        let garbage = Data("not json".utf8)
        try garbage.write(to: fileURL)
        let store = FileDiagnosticLogStore(directoryURL: directoryURL)
        guard case .failedRead = store.loadEntries() else {
            Issue.record("Expected .failedRead for corrupt bytes")
            return
        }
        let after = try Data(contentsOf: fileURL)
        #expect(after == garbage)
    }

    @Test func foreignJsonFailsRead() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        try Data("{\"version\": 1}".utf8).write(to: fileURL(in: directoryURL))
        let store = FileDiagnosticLogStore(directoryURL: directoryURL)
        guard case .failedRead = store.loadEntries() else {
            Issue.record("Expected .failedRead for foreign JSON object")
            return
        }
    }

    @Test func missingDirectoryFailsReadAndSaveThrows() throws {
        let store = FileDiagnosticLogStore(directoryURL: nil)
        guard case .failedRead(let error) = store.loadEntries(),
              let storeError = error as? DiagnosticLogStoreError,
              case .missingDirectory = storeError else {
            Issue.record("Expected .failedRead(.missingDirectory) without a directory")
            return
        }
        #expect(throws: DiagnosticLogStoreError.self) {
            try store.saveEntries([makeEntry()])
        }
    }

    @Test func nilFieldsRoundTrip() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let entry = DiagnosticEntry(
            timestamp: Date(timeIntervalSince1970: 1_700_000_000),
            source: .unknown,
            event: "app_launch"
        )
        try FileDiagnosticLogStore(directoryURL: directoryURL).saveEntries([entry])
        guard case .entries(let loaded) = FileDiagnosticLogStore(directoryURL: directoryURL).loadEntries() else {
            Issue.record("Expected .entries after save")
            return
        }
        #expect(loaded == [entry])
        #expect(loaded.first?.experimentId == nil)
        #expect(loaded.first?.availability == nil)
        #expect(loaded.first?.resultText == nil)
    }

    @Test func entryLineFormatsAllFields() throws {
        let entry = makeEntry(
            experimentId: "POC-02",
            source: .xcode,
            availability: "доступно",
            resultText: "ок"
        )
        let line = DiagnosticTextFormatter.entryLine(from: entry)
        #expect(line == "\(expectedTimestampText(from: entry.timestamp)) | xcode | app_launch | POC-02 | доступно | ок")
    }

    @Test func entryLineWithNilFieldsKeepsSixSegments() throws {
        let line = DiagnosticTextFormatter.entryLine(from: makeEntry())
        #expect(!line.contains("nil"))
        #expect(line.components(separatedBy: DiagnosticTextFormatter.fieldSeparator).count == 6)
    }

    @Test func copiedTextPreservesOrder() throws {
        let entries = [
            makeEntry(resultText: "первая", timestamp: Date(timeIntervalSince1970: 1_700_000_000)),
            makeEntry(resultText: "вторая", timestamp: Date(timeIntervalSince1970: 1_700_000_060))
        ]
        let text = DiagnosticTextFormatter.copiedText(for: entries)
        let lines = text.components(separatedBy: "\n")
        #expect(lines.count == 2)
        #expect(lines[0].hasSuffix("первая"))
        #expect(lines[1].hasSuffix("вторая"))
    }

    @Test func copiedTextOfEmptyArrayIsEmpty() throws {
        #expect(DiagnosticTextFormatter.copiedText(for: []) == "")
    }

    @Test func copiedTextContainsOnlyEntryFields() throws {
        let entry = makeEntry(experimentId: "POC-01", resultText: "id 123")
        let expected = [
            expectedTimestampText(from: entry.timestamp),
            "icon",
            "app_launch",
            "POC-01",
            "",
            "id 123"
        ].joined(separator: DiagnosticTextFormatter.fieldSeparator)
        #expect(DiagnosticTextFormatter.entryLine(from: entry) == expected)
    }

    @Test func launchSourceDetectorUsesEnvironment() throws {
        #expect(
            DiagnosticLaunchSourceDetector.detect(
                environment: ["__XCODE_BUILT_PRODUCTS_DIR_PATHS": "/tmp/products"]
            ) == .xcode
        )
        #expect(DiagnosticLaunchSourceDetector.detect(environment: ["PATH": "/usr/bin"]) == .icon)
        #expect(DiagnosticLaunchSourceDetector.detect(environment: [:]) == .icon)
    }

    @Test func diagnosticLogDoesNotAffectAppState() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let appStateStore = FileAppStateStore(directoryURL: directoryURL)
        let snapshot = AppStateSnapshot(
            controlLabel: UUID().uuidString,
            initialBalanceMinor: 1_000_000,
            expenses: [Expense(amountMinor: 85_000, createdAt: Date(timeIntervalSince1970: 1_700_000_000))]
        )
        try appStateStore.saveSnapshot(snapshot)
        try FileDiagnosticLogStore(directoryURL: directoryURL).saveEntries([makeEntry()])
        guard case .snapshot(let loaded) = appStateStore.loadSnapshot() else {
            Issue.record("Expected .snapshot after parallel diagnostic writes")
            return
        }
        #expect(loaded == snapshot)
        #expect(ExpenseStore(snapshot: loaded).balanceMinor == 915_000)
    }
}