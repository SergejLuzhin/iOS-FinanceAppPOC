import SwiftUI
import Playgrounds

struct ContentView: View {
    @State private var quickExpenseRouter = QuickExpenseRouter.shared
    @State private var store: ExpenseStore?
    @State private var loadErrorText: String?
    @State private var saveErrorText: String?
    @State private var diagnosticEntries: [DiagnosticEntry] = []
    @State private var diagnosticLoadFailed = false
    @State private var isDiagnosticLogPresented = false
    @State private var isBackupPickerPresented = false
    @State private var backupSuccessText: String?
    @State private var backupErrorText: String?
    @State private var isBackupImportPickerPresented = false
    @State private var backupImportFlow: BackupImportFlow?
    @State private var importSummary: BackupImportSummary?
    @State private var restoreSuccessText: String?
    @State private var restoreErrorText: String?
    @State private var isTestEventPresented = false
    @State private var missedEventErrorText: String?
    @State private var notificationRouter = NotificationEventRouter.shared
    @State private var notificationCoordinator: LocalNotificationCoordinator?
    @State private var isNotificationScheduling = false
    @State private var widgetSnapshotResultText: String?
    private let persisting: any AppStatePersisting = FileAppStateStore(
        directoryURL: WidgetSharedStorage.containerURL()
    )
    private let diagnosticPersisting: any DiagnosticLogPersisting = FileDiagnosticLogStore(
        directoryURL: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
    )
    private let widgetSnapshotStore = WidgetSnapshotStore(
        containerURL: WidgetSharedStorage.containerURL()
    )
    private let widgetSnapshotPublisher = WidgetSnapshotPublisher(
        snapshotStore: WidgetSnapshotStore(
            containerURL: WidgetSharedStorage.containerURL()
        ),
        timelineReloading: WidgetCenterTimelineReloader()
    )
    private let launchSource: DiagnosticLaunchSource = DiagnosticLaunchSourceDetector.detect()
    @Environment(\.scenePhase) private var scenePhase

    private static let rubleFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    private static let testEventDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "dd.MM.yyyy HH:mm:ss"
        return formatter
    }()

    private func amountText(fromMinor minor: Int) -> String {
        let rubles = Decimal(minor) / 100
        let amount = Self.rubleFormatter.string(from: NSDecimalNumber(decimal: rubles)) ?? "\(minor)"
        return "\(amount) ₽"
    }

    private func balanceText(fromMinor minor: Int) -> String {
        amountText(fromMinor: minor)
    }

    private var notificationAuthorizationText: String {
        switch notificationCoordinator?.authorization {
        case .some(.authorized):
            return "разрешено"
        case .some(.denied):
            return "запрещено"
        case .some(.notDetermined), .none:
            return "не запрошено"
        }
    }

    private func loadDiagnosticEntries() {
        switch diagnosticPersisting.loadEntries() {
        case .empty:
            diagnosticEntries = []
        case .entries(let entries):
            diagnosticEntries = entries
        case .failedRead:
            diagnosticLoadFailed = true
            diagnosticEntries = []
        }
    }

    private func appendDiagnostic(
        event: String,
        experimentId: String? = nil,
        availability: String? = nil,
        resultText: String? = nil
    ) {
        diagnosticEntries = DiagnosticEntryAppender.append(
            event: event,
            experimentId: experimentId,
            source: launchSource,
            availability: availability,
            resultText: resultText,
            persisting: diagnosticPersisting
        )
    }

    private func startBackupExport(folderURLs: [URL]) {
        guard store != nil else { return }
        let snapshot: AppStateSnapshot
        do {
            snapshot = try persisting.withLock {
                guard case .snapshot(let current) = persisting.loadSnapshot() else {
                    throw AppStateStoreError.unavailableState
                }
                return current
            }
        } catch {
            appendDiagnostic(
                event: BackupDiagnosticEvent.failed,
                availability: "копия не сохранена",
                resultText: String(describing: error)
            )
            backupErrorText = "Не удалось сохранить копию: \(String(describing: error))"
            return
        }
        let flow = BackupExportFlow(onFinish: { outcome in
            switch outcome {
            case .saved(let url):
                appendDiagnostic(
                    event: BackupDiagnosticEvent.saved,
                    availability: "сохранено вне контейнера",
                    resultText: url.lastPathComponent
                )
                backupSuccessText = "Копия сохранена: \(url.lastPathComponent)"
            case .cancelled:
                break
            case .failed(let error):
                appendDiagnostic(
                    event: BackupDiagnosticEvent.failed,
                    availability: "копия не сохранена",
                    resultText: String(describing: error)
                )
                backupErrorText = "Не удалось сохранить копию: \(String(describing: error))"
            }
        })
        flow.folderPicked(folderURLs, snapshot: snapshot)
    }

    private func handleBackupImportOutcome(_ outcome: BackupImportOutcome) {
        switch outcome {
        case .previewed(let summary):
            importSummary = summary
        case .cancelled:
            importSummary = nil
        case .restored(let snapshot):
            importSummary = nil
            store = ExpenseStore(snapshot: snapshot)
            appendDiagnostic(
                event: BackupDiagnosticEvent.restored,
                availability: "восстановлено из копии",
                resultText: "метка \(snapshot.controlLabel), расходов: \(snapshot.expenses.count)"
            )
            publishWidgetSnapshot(
                balanceMinor: ExpenseStore(snapshot: snapshot).balanceMinor,
                sourceText: "восстановление копии"
            )
            restoreSuccessText = "Данные восстановлены: расходов — \(snapshot.expenses.count)"
        case .failed(let error):
            importSummary = nil
            appendDiagnostic(
                event: BackupDiagnosticEvent.restoreFailed,
                availability: "восстановление не выполнено",
                resultText: String(describing: error)
            )
            restoreErrorText = "Не удалось восстановить данные: \(String(describing: error))"
        }
    }

    private func loadState() {
        loadDiagnosticEntries()
        let migrationResult = AppStateMigration.migrateIfNeeded(
            shared: persisting,
            legacy: FileAppStateStore(
                directoryURL: FileManager.default.urls(
                    for: .documentDirectory,
                    in: .userDomainMask
                ).first
            ),
            markerURL: AppStateMigration.markerURL(containerURL: WidgetSharedStorage.containerURL()),
            diagnostics: diagnosticPersisting
        )
        if case .failed = migrationResult {
            loadErrorText = "Не удалось прочитать сохранённые данные"
        } else {
            switch persisting.loadSnapshot() {
            case .empty:
                do {
                    let fresh = try KeypadHandler.live(state: persisting).initializeMissingState()
                    store = fresh
                    appendDiagnostic(
                        event: DiagnosticEvent.appLaunch,
                        availability: "первый запуск",
                        resultText: BuildInfo.launchResultText(
                            controlLabel: fresh.controlLabel,
                            expenseCount: fresh.expenses.count,
                            version: BuildInfo.versionText
                        )
                    )
                } catch KeypadError.unresolvedSave {
                    loadErrorText = "Нет файла расходов. Нельзя проверить сохранение из виджета."
                    appendDiagnostic(
                        event: DiagnosticEvent.loadFailed,
                        availability: "сверка виджета невозможна",
                        resultText: "файл расходов отсутствует, новая база не создана"
                    )
                } catch {
                    loadErrorText = "Не удалось сохранить данные"
                    appendDiagnostic(
                        event: DiagnosticEvent.saveFailed,
                        availability: "начальное состояние не записано",
                        resultText: "не удалось сохранить начальное состояние"
                    )
                }
            case .snapshot(let snapshot):
                store = ExpenseStore(snapshot: snapshot)
                appendDiagnostic(
                    event: DiagnosticEvent.appLaunch,
                    availability: "состояние загружено",
                    resultText: BuildInfo.launchResultText(
                        controlLabel: snapshot.controlLabel,
                        expenseCount: snapshot.expenses.count,
                        version: BuildInfo.versionText
                    )
                )
            case .failedRead(let error):
                loadErrorText = "Не удалось прочитать сохранённые данные"
                appendDiagnostic(
                    event: DiagnosticEvent.loadFailed,
                    availability: "состояние недоступно",
                    resultText: String(describing: error)
                )
            }
        }
        if store != nil {
            runMissedEventCheck(sourceText: "запуск")
        }
        quickExpenseRouter.setUIReady(store != nil)
        notificationRouter.setUIReady(store != nil)
        if notificationCoordinator == nil {
            let coordinator = LocalNotificationCoordinator(
                scheduling: UNUserNotificationCenterAdapter(),
                diagnostics: diagnosticPersisting
            )
            notificationCoordinator = coordinator
            Task { await coordinator.refreshAuthorizationStatus() }
        }
    }

    private func refreshState() {
        guard store != nil else { return }
        loadDiagnosticEntries()
        runMissedEventCheck(sourceText: "активация")
    }

    private func runMissedEventCheck(sourceText: String) {
        do {
            let snapshot = try MissedEventProcessor.run(
                .check,
                now: Date(),
                persisting: persisting
            ) { committed in
                guard let event = committed.testEvent else { return }
                appendDiagnostic(
                    event: TestEventDiagnostic.processed,
                    experimentId: event.id.uuidString,
                    availability: "событие обработано",
                    resultText: "срок \(Self.testEventDateFormatter.string(from: event.dueAt)), сумма \(amountText(fromMinor: event.amountMinor)), источник \(sourceText), обработка \(Self.testEventDateFormatter.string(from: event.processedAt ?? Date()))"
                )
                publishWidgetSnapshot(
                    balanceMinor: ExpenseStore(snapshot: committed).balanceMinor,
                    sourceText: "тестовое событие"
                )
            }
            store = ExpenseStore(snapshot: snapshot)
        } catch {
            missedEventErrorText = "Не удалось проверить тестовое событие"
            appendDiagnostic(
                event: TestEventDiagnostic.failed,
                availability: "проверка не выполнена",
                resultText: "источник \(sourceText): \(String(describing: error))"
            )
        }
    }

    private func scheduleTestEvent() {
        do {
            let snapshot = try MissedEventProcessor.run(
                .schedule,
                now: Date(),
                persisting: persisting
            ) { committed in
                guard let event = committed.testEvent else { return }
                appendDiagnostic(
                    event: TestEventDiagnostic.scheduled,
                    experimentId: event.id.uuidString,
                    availability: "событие запланировано",
                    resultText: "срок \(Self.testEventDateFormatter.string(from: event.dueAt)), сумма \(amountText(fromMinor: event.amountMinor)), источник назначение"
                )
            }
            store = ExpenseStore(snapshot: snapshot)
        } catch {
            missedEventErrorText = "Не удалось запланировать тестовое событие"
            appendDiagnostic(
                event: TestEventDiagnostic.failed,
                availability: "назначение не выполнено",
                resultText: "источник назначение: \(String(describing: error))"
            )
        }
    }

    private func publishWidgetSnapshot(balanceMinor: Int, sourceText: String) {
        _ = try? widgetSnapshotPublisher.publish(
            balanceMinor: balanceMinor,
            sourceText: sourceText
        ) { event, availability, resultText in
            appendDiagnostic(
                event: event,
                availability: availability,
                resultText: resultText
            )
        }
    }

    private func saveWidgetSnapshot() {
        guard let store else { return }
        do {
            let snapshot = try widgetSnapshotPublisher.publish(
                balanceMinor: store.balanceMinor,
                sourceText: "триггер испытаний"
            ) { event, availability, resultText in
                appendDiagnostic(
                    event: event,
                    availability: availability,
                    resultText: resultText
                )
            }
            widgetSnapshotResultText = "Снимок записан: \(snapshot.label)"
        } catch {
            widgetSnapshotResultText = "Не удалось записать снимок"
        }
    }

    private func corruptWidgetSnapshot() {
        do {
            try widgetSnapshotStore.writeCorruptedSnapshot()
            widgetSnapshotResultText = "Битый снимок записан"
            appendDiagnostic(
                event: DiagnosticEvent.widgetSnapshotCorrupted,
                availability: "снимок повреждён",
                resultText: "в файл снимка записаны некорректные байты"
            )
        } catch {
            widgetSnapshotResultText = "Не удалось записать битый снимок"
            appendDiagnostic(
                event: DiagnosticEvent.saveFailed,
                availability: "битый снимок не записан",
                resultText: String(describing: error)
            )
        }
    }

    private func deleteWidgetSnapshot() {
        do {
            try widgetSnapshotStore.deleteSnapshot()
            widgetSnapshotResultText = "Снимок удалён"
            appendDiagnostic(
                event: DiagnosticEvent.widgetSnapshotDeleted,
                availability: "снимок удалён",
                resultText: "файл снимка удалён"
            )
        } catch {
            widgetSnapshotResultText = "Не удалось удалить снимок"
            appendDiagnostic(
                event: DiagnosticEvent.saveFailed,
                availability: "снимок не удалён",
                resultText: String(describing: error)
            )
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let loadErrorText {
                    ContentUnavailableView(
                        "Ошибка загрузки",
                        systemImage: "exclamationmark.triangle",
                        description: Text(loadErrorText)
                    )
                } else if let store {
                    mainScreen(store: store)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Расходы")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        quickExpenseRouter.openQuickExpense()
                    } label: {
                        Image(systemName: "plus")
                    }
                    .disabled(store == nil)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Тестовое событие") {
                        isTestEventPresented = true
                    }
                    .disabled(store == nil)
                }
            }
            .sheet(isPresented: quickExpenseRouter.isFormPresentedBinding()) {
                if let store {
                    QuickExpenseSheetView(
                        store: Binding(get: { store }, set: { self.store = $0 }),
                        persisting: persisting,
                        router: quickExpenseRouter,
                        onSaveError: { saveErrorText = $0 },
                        logDiagnostic: { event, availability, resultText in
                            appendDiagnostic(
                                event: event,
                                availability: availability,
                                resultText: resultText
                            )
                        },
                        onExpensePersisted: { balanceMinor in
                            publishWidgetSnapshot(
                                balanceMinor: balanceMinor,
                                sourceText: "форма"
                            )
                        },
                        prefill: quickExpenseRouter.prefill
                    )
                }
            }
            .sheet(isPresented: $isDiagnosticLogPresented) {
                DiagnosticLogView(
                    entries: diagnosticEntries,
                    loadFailed: diagnosticLoadFailed
                )
            }
            .sheet(isPresented: $isTestEventPresented) {
                if let store {
                    TestEventSheetView(
                        store: store,
                        onSchedule: {
                            scheduleTestEvent()
                        }
                    )
                }
            }
            .alert(
                "Не удалось сохранить данные",
                isPresented: .init(
                    get: { saveErrorText != nil },
                    set: { if !$0 { saveErrorText = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Расход добавлен в память, но не сохранён на диск. При перезапуске он будет потерян.")
            }
            .fullScreenCover(isPresented: $isBackupPickerPresented) {
                BackupFolderPickerView(
                    onFolderPicked: { urls in
                        isBackupPickerPresented = false
                        startBackupExport(folderURLs: urls)
                    },
                    onCancel: {
                        isBackupPickerPresented = false
                        appendDiagnostic(
                            event: BackupDiagnosticEvent.cancelled,
                            availability: "выбор места отменён"
                        )
                    }
                )
            }
            .alert(
                "Копия сохранена",
                isPresented: .init(
                    get: { backupSuccessText != nil },
                    set: { if !$0 { backupSuccessText = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(backupSuccessText ?? "")
            }
            .alert(
                "Ошибка экспорта",
                isPresented: .init(
                    get: { backupErrorText != nil },
                    set: { if !$0 { backupErrorText = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(backupErrorText ?? "")
            }
            .fullScreenCover(isPresented: $isBackupImportPickerPresented) {
                BackupFilePickerView(
                    onFilePicked: { urls in
                        isBackupImportPickerPresented = false
                        backupImportFlow?.filePicked(urls)
                    },
                    onCancel: {
                        isBackupImportPickerPresented = false
                        backupImportFlow = nil
                        appendDiagnostic(
                            event: BackupDiagnosticEvent.restoreCancelled,
                            availability: "выбор файла отменён"
                        )
                    }
                )
            }
            .alert(
                "Заменить текущие данные?",
                isPresented: .init(
                    get: { importSummary != nil },
                    set: { if !$0 { importSummary = nil } }
                )
            ) {
                Button("Заменить", role: .destructive) {
                    backupImportFlow?.restoreConfirmed(persisting: persisting)
                    importSummary = nil
                }
                Button("Отмена", role: .cancel) {
                    backupImportFlow?.confirmationCancelled()
                    importSummary = nil
                    appendDiagnostic(
                        event: BackupDiagnosticEvent.restoreCancelled,
                        availability: "подтверждение замены отменено"
                    )
                }
            } message: {
                if let importSummary {
                    Text(BackupImportSummaryFormatter.detailsText(
                        exportedAt: importSummary.exportedAt,
                        expenseCount: importSummary.expenseCount
                    ))
                }
            }
            .alert(
                "Данные восстановлены",
                isPresented: .init(
                    get: { restoreSuccessText != nil },
                    set: { if !$0 { restoreSuccessText = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(restoreSuccessText ?? "")
            }
            .alert(
                "Ошибка восстановления",
                isPresented: .init(
                    get: { restoreErrorText != nil },
                    set: { if !$0 { restoreErrorText = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(restoreErrorText ?? "")
            }
            .alert(
                "Тестовое событие",
                isPresented: .init(
                    get: { missedEventErrorText != nil },
                    set: { if !$0 { missedEventErrorText = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(missedEventErrorText ?? "")
            }
        }
        .task {
            quickExpenseRouter.setScenePhase(scenePhase)
            loadState()
            do {
                try KeypadHandler.live().prepare()
            } catch {
                appendDiagnostic(event: DiagnosticEvent.loadFailed, availability: "Клавиатура 17Б", resultText: String(describing: error))
            }
            WidgetCenterTimelineReloader().reloadTimelines(ofKind: WidgetKind.keypad)
        }
        .onChange(of: scenePhase) { _, phase in
            quickExpenseRouter.setScenePhase(phase)
            guard phase == .active else { return }
            refreshState()
        }
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await WidgetLaunchHandling.checkLaunchMarker(
                diagnostics: diagnosticPersisting,
                router: quickExpenseRouter,
                markerStore: WidgetLaunchMarkerStore(containerURL: WidgetSharedStorage.containerURL())
            )
        }
        .onChange(of: quickExpenseRouter.isFormPresented) { _, presented in
            if presented {
                loadDiagnosticEntries()
            }
        }
        .onChange(of: notificationRouter.diagnosticsRequestID) { _, requestID in
            guard requestID > 0 else { return }
            isDiagnosticLogPresented = true
            appendDiagnostic(
                event: DiagnosticEvent.notificationTapped,
                experimentId: notificationRouter.pendingEventId,
                availability: "переход по нажатию уведомления",
                resultText: notificationRouter.pendingEventId.map { "событие \($0)" }
                    ?? "id события не извлечён"
            )
            notificationRouter.closeDiagnostics()
        }
    }

    @ViewBuilder
    private func mainScreen(store: ExpenseStore) -> some View {
        VStack(spacing: 20) {
            Text("Демо")
                .font(.caption)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.secondary.opacity(0.2)))

            VStack(spacing: 4) {
                Text("Баланс")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(balanceText(fromMinor: store.balanceMinor))
                    .font(.largeTitle.bold())

                Text("Контрольная метка")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
                Text(store.controlLabel)
                    .font(.caption2)
                    .monospaced()
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
            }

            VStack(spacing: 4) {
                Text("Журнал испытаний")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if diagnosticLoadFailed {
                    Text("Журнал повреждён, показаны новые записи")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Button("Открыть журнал (\(diagnosticEntries.count))") {
                    loadDiagnosticEntries()
                    isDiagnosticLogPresented = true
                }
                .font(.footnote)
                Button("Экспорт копии в «Файлы»") {
                    isBackupPickerPresented = true
                }
                .font(.footnote)
                Button("Восстановить из копии…") {
                    backupImportFlow = BackupImportFlow(onFinish: { outcome in
                        handleBackupImportOutcome(outcome)
                    })
                    isBackupImportPickerPresented = true
                }
                .font(.footnote)
                Button("Запросить и запланировать уведомление") {
                    guard let notificationCoordinator, !isNotificationScheduling else { return }
                    isNotificationScheduling = true
                    Task {
                        _ = await notificationCoordinator.scheduleTestNotification()
                        loadDiagnosticEntries()
                        isNotificationScheduling = false
                    }
                }
                .font(.footnote)
                .disabled(isNotificationScheduling || notificationCoordinator == nil)
                Text("Уведомления: \(notificationAuthorizationText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if let notificationResultText = notificationCoordinator?.resultText {
                    Text(notificationResultText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                Button("Записать снимок для виджета") {
                    saveWidgetSnapshot()
                }
                .font(.footnote)
                Button("Записать битый снимок") {
                    corruptWidgetSnapshot()
                }
                .font(.footnote)
                Button("Удалить снимок") {
                    deleteWidgetSnapshot()
                }
                .font(.footnote)
                if let widgetSnapshotResultText {
                    Text(widgetSnapshotResultText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                if quickExpenseRouter.isProtectionEnabled {
                    Text("Защита формы включена")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    NavigationLink {
                        EnableExpenseProtectionView(router: quickExpenseRouter)
                    } label: {
                        Text("Включить защиту формы…")
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .font(.footnote)
                }
                Text("Сборка: \(BuildInfo.versionText)")
                    .font(.caption)
                    .monospaced()
                    .textSelection(.enabled)
            }
            .padding(.horizontal)

            if store.expenses.isEmpty {
                ContentUnavailableView("Расходов пока нет", systemImage: "list.bullet")

                Spacer()
            } else {
                List(store.expenses) { expense in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(amountText(fromMinor: expense.amountMinor))
                            Spacer()
                            Text(expense.createdAt, style: .time)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Text(expense.id.uuidString)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .monospaced()
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .padding()
    }
}

private enum TestEventDiagnostic {
    static let scheduled = "test_event_scheduled"
    static let processed = "test_event_processed"
    static let failed = "test_event_failed"
}

private struct TestEventSheetView: View {
    let store: ExpenseStore
    let onSchedule: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Событие") {
                    if let event = store.testEvent {
                        LabeledContent("Статус") {
                            Text(event.processedAt == nil ? "Ожидание" : "Обработано")
                        }
                        LabeledContent("ID") {
                            Text(event.id.uuidString)
                                .font(.caption)
                                .monospaced()
                                .textSelection(.enabled)
                        }
                        LabeledContent("Сумма") {
                            Text(amountText(fromMinor: event.amountMinor))
                        }
                        LabeledContent("Срок") {
                            Text(dateText(from: event.dueAt))
                        }
                        if let processedAt = event.processedAt {
                            LabeledContent("Обработано") {
                                Text(dateText(from: processedAt))
                            }
                        }
                        Button("Запланировать через 3 минуты", action: onSchedule)
                            .disabled(true)
                    } else {
                        Text("Событие не назначено")
                            .foregroundStyle(.secondary)
                        Button("Запланировать через 3 минуты", action: onSchedule)
                    }
                }
            }
            .navigationTitle("Тестовое событие")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") {
                        dismiss()
                    }
                }
            }
        }
    }

    private func amountText(fromMinor minor: Int) -> String {
        let rubles = Decimal(minor) / 100
        let amount = Self.amountFormatter.string(from: NSDecimalNumber(decimal: rubles)) ?? "\(minor)"
        return "\(amount) ₽"
    }

    private func dateText(from date: Date) -> String {
        Self.dateFormatter.string(from: date)
    }

    private static let amountFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.dateFormat = "dd.MM.yyyy HH:mm:ss"
        return formatter
    }()
}

private struct EnableExpenseProtectionView: View {
    let router: QuickExpenseRouter
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                Text("Для открытия формы быстрого расхода потребуется подтверждение биометрией или кодом устройства. Убедитесь, что настроен Face ID или код устройства.")
                Text("Защита действует только на форму. Баланс, журнал и другие способы записи расходов останутся доступны.")
            }
            Section {
                Button("Включить") {
                    router.enableProtection()
                    if router.isProtectionEnabled {
                        dismiss()
                    }
                }
                Button("Отмена", role: .cancel) {
                    dismiss()
                }
            }
        }
        .navigationTitle("Включить защиту формы?")
        .navigationBarTitleDisplayMode(.inline)
    }
}

enum DiagnosticEntryAppender {
    static func append(
        event: String,
        experimentId: String?,
        source: DiagnosticLaunchSource,
        availability: String?,
        resultText: String?,
        persisting: any DiagnosticLogPersisting
    ) -> [DiagnosticEntry] {
        let existing: [DiagnosticEntry]
        switch persisting.loadEntries() {
        case .empty:
            existing = []
        case .entries(let entries):
            existing = entries
        case .failedRead:
            existing = []
        }
        let entry = DiagnosticEntry(
            experimentId: experimentId,
            source: source,
            event: event,
            availability: availability,
            resultText: resultText
        )
        let updated = Array((existing + [entry]).suffix(FileDiagnosticLogStore.retentionLimit))
        try? persisting.saveEntries(updated)
        return updated
    }
}

enum AddExpensePersistence {
    static func persistNewExpense(
        expense: Expense,
        persisting: any AppStatePersisting
    ) throws -> ExpenseStore {
        try persisting.withLock {
            var diskStore: ExpenseStore
            switch persisting.loadSnapshot() {
            case .snapshot(let snapshot):
                diskStore = ExpenseStore(snapshot: snapshot)
            case .failedRead(let error):
                throw error
            case .empty:
                throw AppStateStoreError.unavailableState
            }
            guard !diskStore.expenses.contains(where: { $0.id == expense.id }) else {
                return diskStore
            }
            diskStore.add(expense)
            try persisting.saveSnapshot(diskStore.appStateSnapshot())
            return diskStore
        }
    }
}

struct QuickExpenseSheetView: View {
    @Binding var store: ExpenseStore
    let persisting: any AppStatePersisting
    let router: QuickExpenseRouter
    var onSaveError: ((String) -> Void)?
    var logDiagnostic: ((String, String?, String?) -> Void)?
    var onExpensePersisted: ((Int) -> Void)?
    @State private var titleText: String
    @State private var formModel: ExpenseFormModel

    init(
        store: Binding<ExpenseStore>,
        persisting: any AppStatePersisting,
        router: QuickExpenseRouter,
        onSaveError: ((String) -> Void)? = nil,
        logDiagnostic: ((String, String?, String?) -> Void)? = nil,
        onExpensePersisted: ((Int) -> Void)? = nil,
        prefill: QuickExpensePrefill? = nil
    ) {
        _store = store
        self.persisting = persisting
        self.router = router
        self.onSaveError = onSaveError
        self.logDiagnostic = logDiagnostic
        self.onExpensePersisted = onExpensePersisted
        _titleText = State(initialValue: prefill?.title ?? "")
        _formModel = State(initialValue: ExpenseFormModel(amountText: prefill.flatMap { AmountParsing.amountText(fromMinor: $0.amountMinor) } ?? ""))
    }

    var body: some View {
        if router.canAccessForm {
            AddExpenseSheetView(
                store: $store,
                titleText: $titleText,
                formModel: $formModel,
                persisting: persisting,
                router: router,
                onSaveError: onSaveError,
                logDiagnostic: logDiagnostic,
                onExpensePersisted: onExpensePersisted
            )
        } else {
            ExpenseAuthenticationView(router: router)
        }
    }
}

struct AddExpenseSheetView: View {
    @Binding var store: ExpenseStore
    @Binding var titleText: String
    @Binding var formModel: ExpenseFormModel
    let persisting: any AppStatePersisting
    let router: QuickExpenseRouter
    var onSaveError: ((String) -> Void)?
    var logDiagnostic: ((String, String?, String?) -> Void)?
    var onExpensePersisted: ((Int) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var isDisableProtectionRequested = false

    init(
        store: Binding<ExpenseStore>,
        titleText: Binding<String>,
        formModel: Binding<ExpenseFormModel>,
        persisting: any AppStatePersisting,
        router: QuickExpenseRouter,
        onSaveError: ((String) -> Void)? = nil,
        logDiagnostic: ((String, String?, String?) -> Void)? = nil,
        onExpensePersisted: ((Int) -> Void)? = nil
    ) {
        _store = store
        _titleText = titleText
        _formModel = formModel
        self.persisting = persisting
        self.router = router
        self.onSaveError = onSaveError
        self.logDiagnostic = logDiagnostic
        self.onExpensePersisted = onExpensePersisted
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Название", text: $titleText)
                }

                Section {
                    TextField("Сумма", text: $formModel.amountText)
                        .keyboardType(.decimalPad)
                }

                if router.isProtectionEnabled {
                    Section {
                        Button("Выключить защиту формы", role: .destructive) {
                            isDisableProtectionRequested = true
                        }
                    }
                }
            }
            .navigationTitle("Новый расход")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        guard !router.isProtectionEnabled || router.canAccessForm else { return }
                        var updatedStore = store
                        guard let expense = formModel.save(into: &updatedStore) else { return }
                        do {
                            let persistedStore = try AddExpensePersistence.persistNewExpense(
                                expense: expense,
                                persisting: persisting
                            )
                            store = persistedStore
                            logDiagnostic?(
                                DiagnosticEvent.expenseSaved,
                                "сохранено на диск",
                                Self.diagnosticResultText(
                                    expense: expense,
                                    titleText: titleText
                                )
                            )
                            onExpensePersisted?(persistedStore.balanceMinor)
                            dismiss()
                        } catch {
                            logDiagnostic?(
                                DiagnosticEvent.saveFailed,
                                "не сохранено",
                                "не удалось записать состояние на диск"
                            )
                            onSaveError?("Не удалось сохранить данные на диск")
                        }
                    }
                    .disabled(!formModel.canSave)
                }
            }
            .alert(
                "Выключить защиту формы?",
                isPresented: $isDisableProtectionRequested
            ) {
                Button("Выключить и закрыть", role: .destructive) {
                    router.disableProtectionAndClose()
                }
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Защита будет выключена, а форма закроется без сохранения введённых данных.")
            }
        }
    }

    static func diagnosticResultText(expense: Expense, titleText: String) -> String {
        let base = "id \(expense.id.uuidString), сумма \(expense.amountMinor) коп."
        let trimmedTitle = titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return base }
        return base + ", название \(trimmedTitle)"
    }
}

#Preview {
    ContentView()
}

#Playground {
    _ = 1 + 2
}
