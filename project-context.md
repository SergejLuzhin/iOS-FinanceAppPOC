# FinancePOC — карта проекта

FinancePOC — прототип учёта личных финансов на SwiftUI. На условных данных проверяем, как быстро записать расход, сохранить данные при обновлении и показать их в виджете при бесплатной подписи Personal Team. Основной сценарий: открыть форму → ввести сумму → сохранить → проверить баланс и список расходов.

## Где искать требования и результаты

- `plan.md` → «Как выполнять план» и выбранный этап: границы опыта, критерии и обязательные проверки. `state.md` — точка продолжения, `stages/stage-XX.md` — подробности одного этапа.
- `docs/PRODUCT_VISION.md` — назначение и цели по времени. `docs/PRD.md` — требования к продукту (§2 — навигация, §4 — операции, §10 — интеграции с iOS, §11 — резервные копии, §13 — сценарии). Это не перечень уже реализованных возможностей.
- `docs/ROADMAP.md` — границы PoC и дальнейшие шаги; `docs/BACKLOG.md` — отложенные идеи.
- `docs/POC.md` → §4 — матрица проверок, §6 — условия и фактические результаты по ID опыта. `docs/SAFE_UPDATE.md` — порядок безопасного обновления: страховка до истечения (§2), сценарий действующего профиля (§3), сценарий после истечения (§4), запреты и стоп-правило (§5), исторические сроки профилей (§6).

## Приложение и навигация

В этом и следующем разделах файлы без каталога находятся в `FinancePOC/`.

- `MyApp.swift` → `ContentView.swift`: корневая сцена, обработка входящего URL, главный экран `mainScreen(store:)`, окно формы `QuickExpenseSheetView`: до допуска — тестовый экран `ExpenseAuthenticationView`, после — `AddExpenseSheetView`. Загрузка и обновление состояния — `loadState()` и `refreshState()`: после успешной загрузки и на каждой активации сцены (`onChange(of: scenePhase)`) проверка тестового события выполняется через `BackgroundEventCoordinator.checkForeground` (источники «запуск» и «активация»). Вход «Тестовое событие» — в панели навигации, открывает `TestEventSheetView`: назначение через `BackgroundEventCoordinator.schedule(id:now:)`, лист не закрывается автоматически после назначения.
- `OpenQuickExpenseIntent.swift` и `OpenQuickExpensePrefilledIntent.swift` → `QuickExpenseRouter.swift`: открытие пустой или предзаполненной формы с учётом готовности UI; состояние защиты тестовой формы (LocalAuthentication), попытки и диагностика — там же. Типы аутентификации и системный контекст — `ExpenseAuthentication.swift`. Отдельный сценарий записи — `SaveQuickExpenseIntent.swift`.
- `LocalNotificationCoordinator.swift` — локальные уведомления. Открытие по уведомлению: `AppDelegate.swift` → `NotificationEventRouter.swift` → `ContentView.swift`.

## Расходы и хранение

- `AmountParsing.swift` — разбор суммы. `Expense.swift` — запись расхода. `ExpenseStore.swift` содержит `ExpenseFormModel` и `ExpenseStore`: баланс равен начальному остатку минус сумма расходов, денежные значения хранятся в целых копейках.
- `AppStateStore.swift` — `AppStateSnapshot`, `TestExpenseEvent` (необязательное тестовое событие: постоянный ID, срок, сумма, отметка обработки), `AppStatePersisting`, `FileAppStateStore`; согласованность снимка (включая тестовое событие) проверяется при чтении и записи. Основное состояние — `app-state.json` в общем контейнере App Group. Переход из Documents — `AppStateMigration.swift`.
- Сохранение из формы: `ContentView.swift` → `AddExpensePersistence.persistNewExpense`. Под `withLock` перечитывается состояние с диска, проверяется ID, добавляется расход и записывается новый снимок. При изменении записи учитывай также команды и клавиатуру виджета.
- `MissedEventProcessor.swift` — обработка тестового события (только цель приложения): назначение одного условного списания (постоянный ID, 12,34 ₽, срок +3 минуты) и догоняющая обработка после срока при запуске и активации; расход и отметка обработки записываются в один снимок под тем же lock. Путь назначения с ID из UI — `Action.scheduleNext(id:)` (срок `floor(now)+180` с): при уже ожидающем событии, даже просроченном, диск не меняется; коллизия с расходом — `AppStateStoreError.invalidData`.
- Фоновое выполнение тестового события: `BackgroundEventCoordinator.swift` → `BackgroundEventCoordinator` (`schedule(id:now:)`, `checkForeground(now:sourceText:)`, `startBackground(runID:complete:)`) и `BackgroundEventRun` (`perform(now:)`, `expire()`); события опыта пишутся в журнал диагностики (`TestEventDiagnostic`, `ContentView.swift`). Системная обвязка — `AppDelegate.swift`: единственная регистрация задачи в `BGTaskScheduler` при запуске (результат хранится в `missedEventTaskRegistered`), адаптер `submitMissedEvent(dueAt:registered:submit:)` блокирует отправку при неудачной регистрации, обработчик `BGAppRefreshTask` с expiration и адресной отменой по идентификатору задачи.
- Экспорт и восстановление: `Backup.swift`, `BackupImport.swift`; интерфейс — `BackupExportView.swift`, `BackupImportView.swift`. Журнал диагностики хранится отдельно в Documents: `DiagnosticLog.swift`, `DiagnosticLogView.swift`.

## Виджеты и обмен с приложением

- `FinancePOCWidget/FinancePOCWidgetBundle.swift` регистрирует `TestWidget` и `KeypadWidget`. Общий контейнер задаёт `WidgetSharedStorage` в `FinancePOCWidget/WidgetSnapshot.swift`.
- `FinancePOC/WidgetSnapshotPublisher.swift` публикует отдельный снимок для виджета и запрашивает обновление. Чтение и отображение — `FinancePOCWidget/TestWidgetProvider.swift` и `FinancePOCWidget/TestWidgetView.swift`. Снимок виджета не заменяет основное состояние расходов.
- Вход по URL: `FinancePOCWidget/WidgetLaunch.swift` → `FinancePOC/MyApp.swift` → `FinancePOC/WidgetLaunchHandling.swift`. Для клавиатуры смотри `FinancePOCWidget/KeypadDraft.swift`, `FinancePOCWidget/KeypadSaveFlow.swift` и `FinancePOC/KeypadHandler.swift`.

## Сборка и проверки

- Проект `FinancePOC.xcodeproj`, общая схема `FinancePOC` в `FinancePOC.xcodeproj/xcshareddata/xcschemes/FinancePOC.xcscheme`. Состав целей, подключение общих файлов, настройки Swift и минимальные версии iOS проверяй в `FinancePOC.xcodeproj/project.xcproj` для нужной цели. Информационный plist цели приложения — `FinancePOC-Info.plist` в корне проекта (рядом с `.xcodeproj`): `GENERATE_INFOPLIST_FILE` + `INFOPLIST_FILE`, `UIBackgroundModes` и разрешённые идентификаторы фоновых задач. Доступный симулятор определяй в текущем окружении.
- `FinancePOCTests/` — Swift Testing. Примеры: `ExpenseStoreTests.swift` (баланс), `AppStateStoreLockTests.swift` (блокировки), `QuickExpenseRouterTests.swift` (открытие формы), `QuickExpenseAuthenticationTests.swift` (защита формы), `KeypadSaveFlowTests.swift` (сохранение из виджета), `MissedEventTests.swift` (тестовое событие), `BackgroundEventTests.swift` (BackgroundTasks: назначение и отправка запроса, флаг регистрации, фоновое выполнение и активация).
- Проверки на симуляторе не заменяют обязательные испытания на iPhone. Для проверки сохранности данных перед обновлением сверяйся с `docs/SAFE_UPDATE.md`.
- Граница проверок (решение владельца): агент автоматизирует доступные проверки и анализ — сборки, автотесты, UI симулятора, чтение диагностического журнала с устройства через `devicectl`, разбор копий; владелец выполняет только незаменимые точечные действия на физическом iPhone (назначение события, Home или смахивание карточки, открытие после срока, выбор папки экспорта). Не поручать владельцу анализ журнала, расчёты, перенос ID и непрерывное наблюдение.

### Тестовая инфраструктура

Примеры в `FinancePOCTests/` (Swift Testing, `@testable import FinancePOC`). Ищи символ в указанном файле: функции `private` доступны только в своей области видимости.

- `AppStateStoreLockTests.swift`: `makeSnapshot` — фикстура состояния; `makeTemporaryDirectory` и `defer` в `busyLockBlocksSecondInstanceWithoutWriting` — изоляция и очистка, `#expect(throws:)` и проверка отсутствия записи при занятой блокировке.
- `BackgroundEventTests.swift`: `makeBaseSnapshot` и `makePendingSnapshot` — исходное состояние и ожидающее событие. `makeEnvironment` создаёт `FileAppStateStore` и `FileDiagnosticLogStore` в разных каталогах, подставляет `BackgroundSpyStore` и замыкания `submit`, `cancel`, `publish`.
- Там же: `BackgroundErrorBox` задаёт ошибку отправки, `BackgroundEffectRecorder` фиксирует порядок вызовов (`effectOrder`), состояние на диске при публикации (`publishOnDisk`) и глубину блокировки (`publishLockDepths`).
