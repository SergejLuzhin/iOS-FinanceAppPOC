import Foundation

enum WidgetLaunchHandling {
    static let widgetButtonShortcutType = "OpenQuickExpenseWidgetIntent"

    static func handleURL(
        _ url: URL,
        diagnostics: any DiagnosticLogPersisting,
        router: QuickExpenseRouter = .shared
    ) {
        guard WidgetLaunch.isQuickExpenseRequest(url) else { return }
        appendEntry(
            event: DiagnosticEvent.widgetLaunchRequested,
            availability: "виджет-ссылка",
            resultText: url.absoluteString,
            diagnostics: diagnostics
        )
        router.openQuickExpense()
    }

    static func handleShortcutType(
        _ type: String,
        diagnostics: any DiagnosticLogPersisting,
        router: QuickExpenseRouter = .shared
    ) {
        let recognized = type == widgetButtonShortcutType
        appendEntry(
            event: DiagnosticEvent.widgetLaunchRequested,
            availability: "виджет-кнопка (интент)",
            resultText: recognized ? type : "неизвестный тип \(type)",
            diagnostics: diagnostics
        )
        if recognized {
            router.openQuickExpense()
        }
    }

    static func handleButton(
        diagnostics: any DiagnosticLogPersisting,
        router: QuickExpenseRouter,
        resultText: String = "perform: app"
    ) {
        appendEntry(
            event: DiagnosticEvent.widgetLaunchRequested,
            availability: "виджет-кнопка (интент)",
            resultText: resultText,
            diagnostics: diagnostics
        )
        router.openQuickExpense()
    }

    static func checkLaunchMarker(
        diagnostics: any DiagnosticLogPersisting,
        router: QuickExpenseRouter,
        markerStore: WidgetLaunchMarkerStore,
        now: () -> Date = { Date() },
        wait: () async throws -> Void = { try await Task.sleep(for: .milliseconds(250)) }
    ) async {
        for attempt in 0...4 {
            if attempt > 0 {
                do {
                    try await wait()
                } catch {
                    return
                }
            }
            guard !Task.isCancelled else { return }
            guard let writtenAt = markerStore.consumeMarker(),
                  (0...10).contains(now().timeIntervalSince(writtenAt)) else { continue }
            handleButton(
                diagnostics: diagnostics,
                router: router,
                resultText: "маркер запуска виджета \(markerDateFormatter.string(from: writtenAt))"
            )
            return
        }
    }

    private static let markerDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    private static func appendEntry(
        event: String,
        availability: String,
        resultText: String,
        diagnostics: any DiagnosticLogPersisting
    ) {
        let existing: [DiagnosticEntry]
        switch diagnostics.loadEntries() {
        case .empty:
            existing = []
        case .entries(let entries):
            existing = entries
        case .failedRead:
            existing = []
        }
        let entry = DiagnosticEntry(
            source: .unknown,
            event: event,
            availability: availability,
            resultText: resultText
        )
        let updated = Array((existing + [entry]).suffix(FileDiagnosticLogStore.retentionLimit))
        try? diagnostics.saveEntries(updated)
    }
}
