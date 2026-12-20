import AppIntents
import Foundation
import Testing

@testable import FinancePOC

struct WidgetLaunchURLTests {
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

    @Test func performReturnsResultWithoutThrowing() async throws {
        _ = try await OpenQuickExpenseWidgetIntent().perform()
        let store = WidgetLaunchMarkerStore(containerURL: WidgetSharedStorage.containerURL())
        _ = store.consumeMarker()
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

    @Test func consumeLaunchMarkerOpensFormAndLogsButton() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let markerStore = WidgetLaunchMarkerStore(containerURL: directoryURL)
        try markerStore.writeMarker()
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        let diagnostics = FakeDiagnosticLogStore()
        WidgetLaunchHandling.consumeLaunchMarker(
            diagnostics: diagnostics,
            router: router,
            markerStore: markerStore
        )
        #expect(router.isFormPresented == true)
        #expect(diagnostics.entries.count == 1)
        let entry = diagnostics.entries.first
        #expect(entry?.event == DiagnosticEvent.widgetLaunchRequested)
        #expect(entry?.availability == "виджет-кнопка (интент)")
        #expect(entry?.resultText?.contains("маркер запуска виджета") == true)
    }

    @Test func consumeLaunchMarkerWithoutMarkerIsSilent() throws {
        let directoryURL = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let markerStore = WidgetLaunchMarkerStore(containerURL: directoryURL)
        let router = QuickExpenseRouter()
        router.setUIReady(true)
        let diagnostics = FakeDiagnosticLogStore()
        WidgetLaunchHandling.consumeLaunchMarker(
            diagnostics: diagnostics,
            router: router,
            markerStore: markerStore
        )
        #expect(router.isFormPresented == false)
        #expect(diagnostics.entries.isEmpty)
    }
}