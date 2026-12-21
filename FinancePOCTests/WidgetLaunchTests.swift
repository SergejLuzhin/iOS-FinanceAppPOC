import AppIntents
import Foundation
import Testing

@testable import FinancePOC

struct WidgetLaunchURLTests {
    @Test func expenseShortcutTargetsBackTapCommand() throws {
        let url = try #require(WidgetLaunch.expenseShortcutURL)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.scheme == "shortcuts")
        #expect(components.host == "run-shortcut")
        #expect(components.path.isEmpty)
        #expect(components.queryItems == [URLQueryItem(name: "name", value: "Сохранить быстрый расход")])
        #expect(components.fragment == nil)
        #expect(!WidgetLaunch.isQuickExpenseRequest(url))
    }

    @Test func shortcutNameRoundTripsAsOneParameter() throws {
        let name = "Расход (фон) & #1 50%"
        let url = try #require(WidgetLaunch.shortcutURL(named: name))
        let components = try #require(URLComponents(string: url.absoluteString))
        #expect(components.queryItems == [URLQueryItem(name: "name", value: name)])
        #expect(components.fragment == nil)
    }

    @Test func shortcutRejectsBlankNames() {
        #expect(WidgetLaunch.shortcutURL(named: "") == nil)
        #expect(WidgetLaunch.shortcutURL(named: " \t\n") == nil)
    }

    @Test func quickExpenseURLIsStableLiteral() {
        #expect(WidgetLaunch.quickExpenseURL.absoluteString == "financepoc://quick-expense")
    }

    @Test func quickExpenseURLRoundTripsAndIsRecognized() throws {
        let url = try #require(URL(string: WidgetLaunch.quickExpenseURL.absoluteString))
        #expect(WidgetLaunch.isQuickExpenseRequest(url) == true)
    }

    @Test func foreignURLsAreIgnored() throws {
        let https = try #require(URL(string: "https://financepoc/quick-expense"))
        let otherScheme = try #require(URL(string: "otherapp://quick-expense"))
        let otherHost = try #require(URL(string: "financepoc://other"))
        let emptyHost = try #require(URL(string: "financepoc:"))
        #expect(WidgetLaunch.isQuickExpenseRequest(https) == false)
        #expect(WidgetLaunch.isQuickExpenseRequest(otherScheme) == false)
        #expect(WidgetLaunch.isQuickExpenseRequest(otherHost) == false)
        #expect(WidgetLaunch.isQuickExpenseRequest(emptyHost) == false)
    }
}

final class FakeDiagnosticLogStore: DiagnosticLogPersisting {
    private(set) var entries: [DiagnosticEntry] = []

    func loadEntries() -> DiagnosticLogLoadResult {
        entries.isEmpty ? .empty : .entries(entries)
    }

    func saveEntries(_ newEntries: [DiagnosticEntry]) throws {
        entries = newEntries
    }
}

struct WidgetLaunchHandlingURLTests {
    @Test func expenseShortcutDoesNotRequestFormOrLogLink() throws {
        let url = try #require(WidgetLaunch.expenseShortcutURL)
        let router = QuickExpenseRouter()
        let diagnostics = FakeDiagnosticLogStore()
        WidgetLaunchHandling.handleURL(url, diagnostics: diagnostics, router: router)
        #expect(!router.isFormPresented)
        router.setUIReady(true)
        #expect(!router.isFormPresented)
        #expect(diagnostics.entries.isEmpty)
    }

    @Test func handleURLOpensFormAndLogsWidgetLink() {
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        let diagnostics = FakeDiagnosticLogStore()
        WidgetLaunchHandling.handleURL(
            WidgetLaunch.quickExpenseURL,
            diagnostics: diagnostics,
            router: router
        )
        #expect(router.isFormPresented == true)
        #expect(diagnostics.entries.count == 1)
        let entry = diagnostics.entries.first
        #expect(entry?.event == DiagnosticEvent.widgetLaunchRequested)
        #expect(entry?.availability == "виджет-ссылка")
        #expect(entry?.resultText == "financepoc://quick-expense")
        #expect(entry?.source == .unknown)
    }

    @Test func handleURLBeforeUIReadyDefersRequest() {
        let router = QuickExpenseRouter()
        let diagnostics = FakeDiagnosticLogStore()
        WidgetLaunchHandling.handleURL(
            WidgetLaunch.quickExpenseURL,
            diagnostics: diagnostics,
            router: router
        )
        #expect(router.isFormPresented == false)
        router.setUIReady(true)
        #expect(router.isFormPresented == true)
    }

    @Test func handleUnknownURLIsSilentlyIgnored() throws {
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        let diagnostics = FakeDiagnosticLogStore()
        let url = try #require(URL(string: "otherapp://quick-expense"))
        WidgetLaunchHandling.handleURL(url, diagnostics: diagnostics, router: router)
        #expect(router.isFormPresented == false)
        #expect(diagnostics.entries.isEmpty)
    }
}

struct WidgetLaunchHandlingShortcutTests {
    @Test func recognizedShortcutOpensFormAndLogsIntent() {
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        let diagnostics = FakeDiagnosticLogStore()
        WidgetLaunchHandling.handleShortcutType(
            WidgetLaunchHandling.widgetButtonShortcutType,
            diagnostics: diagnostics,
            router: router
        )
        #expect(router.isFormPresented == true)
        #expect(diagnostics.entries.count == 1)
        let entry = diagnostics.entries.first
        #expect(entry?.event == DiagnosticEvent.widgetLaunchRequested)
        #expect(entry?.availability == "виджет-кнопка (интент)")
        #expect(entry?.resultText == WidgetLaunchHandling.widgetButtonShortcutType)
    }

    @Test func unknownShortcutTypeIsLoggedWithoutOpeningForm() {
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        let diagnostics = FakeDiagnosticLogStore()
        WidgetLaunchHandling.handleShortcutType(
            "com.example.other",
            diagnostics: diagnostics,
            router: router
        )
        #expect(router.isFormPresented == false)
        #expect(diagnostics.entries.count == 1)
        #expect(diagnostics.entries.first?.resultText == "неизвестный тип com.example.other")
    }
}

struct OpenQuickExpenseWidgetIntentContractTests {
    @Test func openAppWhenRunIsTrue() {
        #expect(OpenQuickExpenseWidgetIntent.openAppWhenRun)
    }

    @Test func titleIsExpected() {
        #expect(OpenQuickExpenseWidgetIntent.title == LocalizedStringResource("Быстрый расход из виджета"))
    }

    @Test(arguments: [true, false])
    func performRequestsExactlyOneForm(ready: Bool) async throws {
        let router = QuickExpenseRouter()
        router.setUIReady(ready)
        let diagnostics = FakeDiagnosticLogStore()
        var intent = OpenQuickExpenseWidgetIntent()
        intent.router = router
        intent.diagnostics = diagnostics
        _ = try await intent.perform()
        #expect(router.isFormPresented == ready)
        router.setUIReady(true)
        #expect(router.isFormPresented)
        router.closeForm()
        router.setUIReady(false)
        router.setUIReady(true)
        #expect(!router.isFormPresented)
        #expect(diagnostics.entries.count == 1)
        #expect(diagnostics.entries.first?.event == DiagnosticEvent.widgetLaunchRequested)
        #expect(diagnostics.entries.first?.availability == "виджет-кнопка (интент)")
        #expect(diagnostics.entries.first?.resultText == "perform: app")
    }
}

struct WidgetLaunchMarkerStoreTests {
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func writeThenConsumeReturnsTimestampOnce() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = WidgetLaunchMarkerStore(containerURL: directoryURL)
        let writtenAt = Date()
        try store.writeMarker(writtenAt: writtenAt)
        #expect(store.consumeMarker() == writtenAt)
        #expect(store.consumeMarker() == nil)
    }

    @Test func consumeWithoutMarkerReturnsNil() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let store = WidgetLaunchMarkerStore(containerURL: directoryURL)
        #expect(store.consumeMarker() == nil)
    }

    @Test func storeWithoutContainerThrowsAndReturnsNil() {
        let store = WidgetLaunchMarkerStore(containerURL: nil)
        #expect(throws: WidgetLaunchMarkerError.self) {
            try store.writeMarker()
        }
        #expect(store.consumeMarker() == nil)
    }
}

struct WidgetLaunchHandlingMarkerTests {
    private func makeTemporaryDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    @Test func consumeLaunchMarkerOpensFormAndLogsButton() async throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let markerStore = WidgetLaunchMarkerStore(containerURL: directoryURL)
        try markerStore.writeMarker()
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        let diagnostics = FakeDiagnosticLogStore()
        await WidgetLaunchHandling.checkLaunchMarker(
            diagnostics: diagnostics,
            router: router,
            markerStore: markerStore,
            wait: { Issue.record("Unexpected retry") }
        )
        #expect(router.isFormPresented == true)
        #expect(diagnostics.entries.count == 1)
        let entry = diagnostics.entries.first
        #expect(entry?.event == DiagnosticEvent.widgetLaunchRequested)
        #expect(entry?.availability == "виджет-кнопка (интент)")
        #expect(entry?.resultText?.contains("маркер запуска виджета") == true)
    }

    @Test func consumeLaunchMarkerWithoutMarkerIsSilent() async throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let markerStore = WidgetLaunchMarkerStore(containerURL: directoryURL)
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        let diagnostics = FakeDiagnosticLogStore()
        var retries = 0
        await WidgetLaunchHandling.checkLaunchMarker(
            diagnostics: diagnostics,
            router: router,
            markerStore: markerStore,
            wait: { retries += 1 }
        )
        #expect(retries == 4)
        #expect(router.isFormPresented == false)
        #expect(diagnostics.entries.isEmpty)
    }

    @Test func ignoresLegacyAndExpiredMarkersThenHandlesLateWrite() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let now = Date(timeIntervalSince1970: 1000)
        let legacy = WidgetLaunchMarkerStore(containerURL: directory, fileName: "widget-launch-marker.json")
        try legacy.writeMarker(writtenAt: now)
        let store = WidgetLaunchMarkerStore(containerURL: directory)
        #expect(store.consumeMarker() == nil)
        try store.writeMarker(writtenAt: now.addingTimeInterval(-60))
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        let diagnostics = FakeDiagnosticLogStore()
        var retries = 0
        await WidgetLaunchHandling.checkLaunchMarker(
            diagnostics: diagnostics, router: router, markerStore: store, now: { now },
            wait: {
                retries += 1
                try store.writeMarker(writtenAt: now)
            }
        )
        #expect(retries == 1)
        #expect(router.isFormPresented)
        #expect(diagnostics.entries.count == 1)
        #expect(store.consumeMarker() == nil)
        #expect(legacy.consumeMarker() == now)
    }

    @Test func cancelledActivationStopsBeforeConsumingLateMarker() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = WidgetLaunchMarkerStore(containerURL: directory)
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        let diagnostics = FakeDiagnosticLogStore()
        await Task { @MainActor in
            await WidgetLaunchHandling.checkLaunchMarker(
                diagnostics: diagnostics, router: router, markerStore: store,
                wait: {
                    try store.writeMarker()
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            )
        }.value
        #expect(store.consumeMarker() != nil)
        #expect(!router.isFormPresented)
        #expect(diagnostics.entries.isEmpty)
    }
}
