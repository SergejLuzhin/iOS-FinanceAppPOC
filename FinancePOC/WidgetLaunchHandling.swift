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

    static func consumeLaunchMarker(
        diagnostics: any DiagnosticLogPersisting,
        router: QuickExpenseRouter = .shared,
        markerStore: WidgetLaunchMarkerStore = WidgetLaunchMarkerStore(
            containerURL: WidgetSharedStorage.containerURL()
        )
    ) {
        guard let writtenAt = markerStore.consumeMarker() else { return }
        appendEntry(
            event: DiagnosticEvent.widgetLaunchRequested,
            availability: "виджет-кнопка (интент)",
            resultText: "маркер запуска виджета \(Self.markerDateFormatter.string(from: writtenAt))",
            diagnostics: diagnostics
        )
        router.openQuickExpense()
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