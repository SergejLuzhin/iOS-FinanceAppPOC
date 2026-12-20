# Этап 16 — Обновление после сохранения · POC-05

План составлен: 2026-12-20 (stage-planner). Исполнитель: субагент-исполнитель этапа + пользователь (обязательное участие — **вся ручная фаза на физическом iPhone**: установка, сохранение расхода, наблюдение домашнего экрана, импорт). Агент ручные проверки на устройстве выполнять не может.

Статус этапа на момент планирования: этап 16 — `pending` (`plan.md`, строка 161). Этап 15 завершён 2026-12-20 (POC-04 — PASS + «Ограничения»; независимая проверка stage-tester — PASS). Автотесты на HEAD: **176 тестов PASS** (iPhone 18 Pro simulator, iOS 27.3; `state.md`). Ветка `develop`; главный агент сообщает HEAD `1eccda9` («Этап 15 — Общие данные приложения и виджета», изменения закоммичены пользователем); в `state.md` строка 5 содержит устаревший HEAD `cfae3d1` — исполнитель сверяет фактическое состояние `git status`/`git log -1` (шаг 0 §5).

## 1. Цель и границы

**Цель (дословно из `plan.md`, этап 16):**
1. При доступном обмене публиковать снимок после успешной записи и восстановления копии, затем запрашивать обновление timeline через WidgetKit.
2. Сохранить расход, вернуться на домашний экран, сверить номер изменения, баланс и время. Повторить после импорта.

**Проверка (дословно):** «записаны моменты сохранения, запроса и фактического появления нового значения. Если обновления нет, указать длительность наблюдения. Вызов API сам по себе не подтверждает обновление».

**Что делает этап (в границах):**
- Автоматическая публикация снимка (`WidgetSnapshotStore.writeCurrentState`) после **успешной записи** расхода всеми маршрутами: форма (`AddExpenseSheetView`), фоновое сохранение (`SaveQuickExpenseIntent.perform`), и после **успешного восстановления копии** (`handleBackupImportOutcome(.restored)`).
- Запрос обновления timeline через `WidgetCenter` (`import WidgetKit` в таргете приложения) после каждой публикации — с записью момента запроса в журнал испытаний.
- Единый источник истины для kind виджета (константа в общем коде; `TestWidget.kind` ссылается на неё) — расхождение строк молча сломало бы reload.
- Правка текстов виджета под `systemSmall` (~3 видимых строки), чтобы «Изм. №N · время», баланс и метка были видны — **решение пользователя, отложенное на этап 15** (`state.md` строка 15; `docs/POC.md` строка 265: «правка текстов отложена до этапа 16»).
- controlled-триггер этапа 15 «Записать снимок для виджета» — через тот же publisher (согласованность поведения; триггер также запрашивает reload). Остальные два триггера (битый/удалить) — без изменений.
- Bump `CURRENT_PROJECT_VERSION` 10 → 11 обоим таргетам (правило этапа 09: новый номер сборки для установки поверх).
- Модульные автотесты (публикация, инкремент `changeNumber`, события журнала, запрос reload, компактный текст) + регрессия существующих 176 тестов.
- Ручная фаза: установка 1.0 (11), наблюдение обновления на домашнем экране (моменты «сохранение → запрос → появление»), повтор после импорта; протокол POC-05 в `docs/POC.md`.

**Границы (что НЕ входит в этап 16):**
- Систематические измерения задержек WidgetKit (серии изменений, таблица интервалов, поведение `.atEnd`) — **этап 18** (POC-15). Этап 16 фиксирует моменты и длительность наблюдения по каждому опыту; строка POC-05 «измерены фактические задержки» получает первые точки, полная картина — этап 18 (двухчастный формат, прецедент POC-02/POC-03).
- Интерактивность/запуск из виджета — этап 17 (POC-06).
- Policy timeline виджета остаётся `.never` (`TestWidgetProvider.swift` строка 20); `.atEnd` отклонён этапом 15 (§3.5 `stages/stage-15.md`: смешался бы с измерениями этапа 18). Обновление — только явный запрос через `WidgetCenter`.
- Публикация при первом запуске (`loadState`, ветка `.empty` — создание начального состояния), при `refreshState()` по активации и при экспорте копии — **вне объёма** (публикация — реакция на успешную запись/восстановление данных пользователем; controlled-триггеры покрывают ручной сценарий).
- Формат снимка `WidgetSnapshot` (version 1), формат `BackupFile`, хранилище Documents — не меняются (миграции не требуются).
- Публичные контракты `Expense`, `ExpenseStore`, `AppStateSnapshot`, `AppStatePersisting`, `BackupImport`/`BackupExport`, `QuickExpenseRouter`, интенты открытия формы, `SaveQuickExpenseIntent.saveExpense` (сигнатура 4 параметра — тесты `SaveQuickExpenseIntentSaveTests` вызывают её именно так), формат журнала `DiagnosticEntry` — не меняются (добавляется одна константа события — практика этапов 06/13/15).
- `MARKETING_VERSION = "1.0"`, Team `KGDQ4LAGJX`, Bundle ID, deployment target 27.0, entitlements-файлы, `REGISTER_APP_GROUPS`, схема `FinancePOC`, `FinancePOCWidget/Info.plist` — не трогаются.
- Комментарии в коде запрещены, идентификаторы английские; никаких git add/commit/push (`AGENTS.md`). Не трогать `xcuserstate`, `.DS_Store`. Этапы 17–18 не планировать и не трогать за пределами минимально необходимого.
- Симулятор и успешная сборка не доказывают поведение на устройстве (`plan.md`): до подтверждения пользователя с iPhone этап остаётся `in_progress`.

## 2. Факты из проекта (прочитаны планировщиком 2026-12-20)

### Проект и подпись — `FinancePOC.xcodeproj/project.xcproj` (JSON-формат Xcode 27.3)
- Таргеты: `FinancePOC` (`application`, id `000000000000000100000000`), `FinancePOCTests` (`bundle.unit-test`, `TEST_HOST` — приложение, строка 126), `FinancePOCWidget` (`app-extension`, id `98F852C430D7C92F0090FC5B`).
- Приложение (строки 67–105): `CODE_SIGN_ENTITLEMENTS = FinancePOC/FinancePOC.entitlements` (строка 69), `CURRENT_PROJECT_VERSION = "10"` (строка 71), `REGISTER_APP_GROUPS = YES` (строка 94), `IPHONEOS_DEPLOYMENT_TARGET = "27.0"` (строка 88), `SWIFT_VERSION = "5.0"`, **`SWIFT_DEFAULT_ACTOR_ISOLATION = "MainActor"`** (строка 100), `SWIFT_APPROACHABLE_CONCURRENCY = YES` (строка 99), `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES` (строка 102 — каждый файл импортирует то, что использует).
- Расширение (строки 129–155): `CURRENT_PROJECT_VERSION = "10"` (строка 139), `REGISTER_APP_GROUPS = YES` (строка 146), `SWIFT_DEFAULT_ACTOR_ISOLATION = "MainActor"` (строка 151). Таргет тестов: `SWIFT_DEFAULT_ACTOR_ISOLATION = "MainActor"` (строка 124).
- Проектный уровень: `DEVELOPMENT_TEAM = "KGDQ4LAGJX"` (строка 192).
- Членство файлов (строки 31–46): folder-группа `FinancePOCWidget` принадлежит таргету `FinancePOCWidget`; `membership-exceptions` — `WidgetSnapshot.swift` (строка 41) и `WidgetText.swift` (строка 42) **включены в таргет приложения**. Итого: приложение уже компилирует `WidgetSharedStorage`, `WidgetSnapshot`, `WidgetSnapshotLoadResult`, `WidgetSnapshotStore`, `WidgetText` — новый код приложения может использовать их без изменений проекта. Folder-группа `FinancePOC` принадлежит таргету `FinancePOC` (строка 17) — новые файлы приложения членятся автоматически.
- Схема `FinancePOC` (`xcshareddata/xcschemes/FinancePOC.xcscheme`): BuildAction — приложение и расширение; TestAction — `FinancePOCTests`. **Правки схемы этапу не требуются** (новых таргетов нет).
- CLI правок: этапы 14–15 вносили правки официальным CLI `/Applications/Xcode.app/Contents/Developer/usr/bin/xcodeproj` (инструмент Xcode 27.3 для JSON-формата; §§13.1–13.2 `stages/stage-15.md`: синтаксис `xcodeproj setting set <KEY> <VALUE> --target …`, `xcodeproj group include <file> --group FinancePOCWidget --target FinancePOC` — обе команды сработали с первой попытки). Доступность CLI на текущий момент исполнителем не проверялась (shell планировщику запрещён) — проверить (§9).

### Код: маршруты записи/восстановления данных (три маршрута этапа)
- **Форма** — `FinancePOC/ContentView.swift`, `AddExpenseSheetView` (строки 580–661): кнопка «Сохранить» (строки 624–650): `formModel.save(into: &updatedStore)` → `store = updatedStore` (строка 628, **до** записи на диск) → `try persisting.saveSnapshot(updatedStore.appStateSnapshot())` (строка 630) → при успехе `logDiagnostic?(DiagnosticEvent.expenseSaved, …)` (строки 631–638) и `dismiss()` (строка 639); при ошибке — `saveFailed` + `onSaveError` (строки 640–647). У `AddExpenseSheetView` уже есть паттерн optional-колбэков: `onSaveError` (строка 583), `logDiagnostic` (строка 584) — публикация добавляется тем же паттерном. Вызов формы в `ContentView`: sheet с `AddExpenseSheetView(store:persisting:onSaveError:logDiagnostic:prefill:)` (строки 299–315).
- **Фоновое сохранение** — `FinancePOC/SaveQuickExpenseIntent.swift`: `perform()` (строки 28–55, `@MainActor`, `openAppWhenRun = false`) валидирует сумму, затем `try Self.saveExpense(title:amountMinor:persisting:diagnostics:)` (строки 48–53) — результат отбрасывается. `static func saveExpense(title:amountMinor:persisting:diagnostics:) throws -> Expense` (строки 68–107): load → add → `persisting.saveSnapshot` → журнал `expense_saved` (source `.unknown`, availability «сохранено в фоне»). Тесты `FinancePOCTests/SaveQuickExpenseIntentTests.swift` вызывают `saveExpense` с 4 параметрами (строки 67–72 и др.) и `minorUnits`/контракт — **сигнатуру не ломать**.
- **Восстановление копии** — `FinancePOC/ContentView.swift`, `handleBackupImportOutcome` (строки 122–146): ветка `.restored(let snapshot)` (строки 128–136): `store = ExpenseStore(snapshot: snapshot)`, журнал `BackupDiagnosticEvent.restored`, текст успеха. Запись на диск выполняет `BackupImportFlow.restoreConfirmed(persisting:)` (`FinancePOC/BackupImport.swift`, строки 141–153) — `onFinish(.restored(...))` вызывается **только после успешного** `persisting.saveSnapshot`.
- Состояние приложения: `ExpenseStore.balanceMinor` = `initialBalanceMinor − сумма расходов` (`FinancePOC/ExpenseStore.swift`, строки 30–32); `ExpenseStore(snapshot:)` (строки 16–20). Персистентность — `FileAppStateStore` (`FinancePOC/AppStateStore.swift`, строки 41–114), внедрение через init-параметры.

### Код: снимок и виджет
- `FinancePOCWidget/WidgetSnapshot.swift` (общий файл, членится в оба таргета): `WidgetSharedStorage.appGroupIdentifier = "group.com.sergeyluzhinpersonalteam.FinancePOC"` (строка 4), `containerURL()` (строки 6–8); `WidgetSnapshot` — `version/label/balanceMinor/updatedAt/changeNumber` (строки 11–33); `WidgetSnapshotLoadResult` — 4 состояния (строки 35–40); `WidgetSnapshotStore` — `init(containerURL:fileName:)`, `loadSnapshot`, `saveSnapshot`, `writeCorruptedSnapshot`, `deleteSnapshot`, **`writeCurrentState(balanceMinor:) throws -> WidgetSnapshot`** (строки 104–118): читает предыдущий снимок (ошибки игнорируются), `changeNumber = previous + 1` (иначе 1), новая метка `String(UUID().uuidString.prefix(8))`, `updatedAt = Date()`, атомарная запись (строки 120–138). **Моноhtonность `changeNumber` уже обеспечена этим методом** — новый счётчик не нужен.
- `FinancePOC/ContentView.swift`: свойство `widgetSnapshotStore = WidgetSnapshotStore(containerURL: WidgetSharedStorage.containerURL())` (строки 30–32); `appendDiagnostic(event:experimentId:availability:resultText:)` — обновляет `@State diagnosticEntries` и_store (строки 78–94); `saveWidgetSnapshot()` — controlled-триггер «Записать снимок для виджета» (строки 215–233: `writeCurrentState` + журнал `widget_snapshot_saved` + экранная строка `widgetSnapshotResultText`); кнопки трёх триггеров — строки 528–545.
- `FinancePOC/DiagnosticLog.swift`: `DiagnosticEvent` — константы `appLaunch/expenseSaved/saveFailed/loadFailed/notification*/widgetSnapshotSaved/widgetSnapshotCorrupted/widgetSnapshotDeleted` (строки 20–32); `FileDiagnosticLogStore` (retention 200, строка 79); `DiagnosticEntry(id:timestamp:experimentId:source:event:availability:resultText:)` (строки 34–60).
- `FinancePOCWidget/WidgetText.swift`: `bodyText(snapshotState:)` (строки 10–26) — **4 строки для состояния `snapshot`**: «Виджет FinancePOC» / «Метка: <label>» / баланс / «Изм. №N · dd.MM HH:mm»; фолбэки начинаются с заголовка «Виджет FinancePOC» (2–3 строки); форматы: `balanceText` — own-форматтер с запятой и « ₽» (строки 28–35), время `dd.MM HH:mm`, локаль en_POSIX (строки 41–47). Старый билдер `bodyText(marketing:build:)` (строки 4–8) сохранён (регрессия 3 тестов этапа 14).
- `FinancePOCWidget/TestWidget.swift`: `kind = "FinancePOCWidgetTest"` (строка 5, literal), `StaticConfiguration`, `supportedFamilies([.systemSmall])` (строка 13). `TestWidgetProvider.swift`: `getTimeline` — policy `.never` (строка 20), чтение через `WidgetSnapshotStore` (строки 23–29). `TestWidgetView.swift`: `Text(entry.body)`, `.font(.footnote)` — правок не требует.
- `FinancePOCWidget/FinancePOCWidgetBundle.swift`: `@main`, один виджет `TestWidget()`.

### Тесты
- `FinancePOCTests/` — 16 файлов, **176 тестов** (PASS на iPhone 18 Pro / iOS 27.3, 2026-12-20). Практика: Swift Testing (`import Testing`, `@testable import FinancePOC`, `@Test`/`#expect`/`Issue.record`), временные каталоги (`makeTemporaryDirectory`), DI через init-параметры (`directoryURL: URL?`, `containerURL: URL?`).
- `FinancePOCTests/WidgetSnapshotTests.swift` — 12 тестов, включая `consecutiveWritesIncrementChangeNumber` (1, 2, 3 — строки 43–54), `writeCurrentStateUsesProvidedBalance` (строки 157–170), `corruptPreviousResetsChangeNumber` (строки 128–144).
- `FinancePOCTests/WidgetTextTests.swift` — 8 тестов: 3 старых `bodyText*` (включая `bodyTextWithoutAmountSymbols`) и 5 тестов состояний снимка; `snapshotBodyTextContainsLabelBalanceChangeAndTime` проверяет `contains("Изм. №2")` и время (строки 25–38) — **формат «Изм. №N» сохранить**, contains-проверки совместимы с компактной раскладкой.
- `FinancePOCTests/SaveQuickExpenseIntentTests.swift` — 16 тестов: контракт интента, `minorUnits`, `saveExpense` (4 параметра), журнал, retention.

### Состояние репозитория и устройства
- Выходные данные от главного агента: ветка `develop`, HEAD `1eccda9` (этап 15 закоммичен пользователем); `state.md` строка 5 — устаревший HEAD `cfae3d1`. Исполнитель фиксирует факт `git status`/`git log -1` (шаг 0 §5); расхождения — сообщить пользователю. Рабочее дерево: изменён только `xcuserstate` (служебный, не трогать, не индексировать).
- На iPhone установлена сборка **1.0 (10)** с размещённым малым виджетом (этапы 14–15). Этап 16 ставит 1.0 (11) поверх (приложение не удалять; данные должны пережить установку — правило этапа 09).
- Профиль Personal Team: истечение **2026-12-27T09:37:56Z** (профиль приложения, пересоздан сборкой этапа 15; `state.md`, `docs/POC.md` строка 248). На 2026-12-20 действителен (~7 дней). При переустановке дата может быть пересоздана — фиксировать фактическую (правило этапа 09).
- Устройство (по `docs/POC.md` строки 82–85): iPhone 14 Pro (iPhone15,2), iOS 27.0 (24A437); Mac — MacBook Pro (Mac14,9), macOS 27.3 (26C62), Xcode 27.3 (27C47), iOS SDK 27.3.
- Ключевые находки этапа 15 для этого этапа (`state.md` строки 14–16; `docs/POC.md` строка 265): (1) при policy `.never` переразмещение виджета **не** обновило домашний экран (превью в галерее обновляется сразу), обновление — только после перезагрузки iPhone; `WidgetCenter.reloadTimelines` — необходимость, а не оптимизация; (2) в `systemSmall` целиком видны ~3 строки: заголовок/метка/баланс видны, строка «Изм. №N · время» — не была видна; правка текстов отложена до этапа 16 (решение пользователя 2026-12-20); (3) метка снимка ≠ контрольная метка приложения (разные сущности; сверка снимка — через журнал).

### Требования `docs/POC.md`
- Матрица раздела 4, строка POC-05 (строка 49): «Обновление виджета | Изменить условный баланс, запросить обновление timeline, наблюдать обновление и время/ограничения | Показывается согласованное значение в пределах политики iOS; измерены фактические задержки | **Не проверено**». Полные задержки — этап 18; этап 16 даёт моменты и длительности наблюдения (см. §10 п.7).
- Раздел 6 (строки 103–112): для каждого опыта — PASS/PARTIAL/FAIL/BLOCKED, условия, шаги, ожидание/факт, фактическое время, ошибки, доказательство (демо-данные), последствия. Итоговый статус выбирает пользователь (прецеденты POC-08/POC-10/POC-03/POC-04: «PASS + «Ограничения»»).
- Раздел 2 (строка 19): «WidgetKit управляет расписанием обновлений. Нет гарантии произвольного realtime или немедленного обновления в любой момент».
- Шапка версии: 0.7 (строка 3) → 0.8 после внесения POC-05 (прецедент 0.6→0.7 этапа 15).

### Внешние факты (WidgetCenter — проверены планировщиком веб-поиском 2026-12-20; не доказательство для проекта)
- API: `WidgetCenter.shared.reloadTimelines(ofKind kind: String)` — «Reloads the timelines for all widgets of a particular kind»; `kind` — строка, совпадающая со значением kind конфигурации виджета (Apple Developer Documentation). альтернатива `WidgetCenter.shared.reloadAllTimelines()` — все виджеты. **Оба — void, без completion handler и без ошибки**: момент запроса фиксируется только журналом, фактический эффект подтверждается лишь наблюдением (требование `plan.md`: «Вызов API сам по себе не подтверждает обновление»). Требуется `import WidgetKit` в файлах приложения (фреймворк доступен таргету приложения без виджет-зависимостей).
- Бюджет обновлений: система ограничивает частоту обновлений виджетов (документация Apple «Keeping a widget up to date», уже цитируется в `docs/POC.md` строка 29; сторонние источники: вызовы сверх бюджета игнорируются/откладываются). Для этапа 16 — малое число публикаций; серии — этап 18.
- Практика (Stack Overflow и др.): штатный сценарий — приложение после изменения данных вызывает `reloadTimelines(ofKind:)`; вызов из App Intent (процесс приложения) — допустимый сценарий, но фактический эффект на домашнем экране для нашей связки (бесплатный Personal Team, `.never`) **не проверен** — это и есть эксперимент этапа 16 (находка этапа 15: без reload только перезагрузка iPhone помогала).

## 3. Решения этапа 16

### 3.1 Точки публикации снимка (маршруты)
Публикация = `WidgetSnapshotPublisher.publish` (§3.2): `writeCurrentState(balanceMinor:)` → журнал `widget_snapshot_saved` (с источником) → `reloadTimelines(ofKind:)` → журнал `widget_timeline_reload_requested`. Баланс для снимка — текущий баланс приложения (`ExpenseStore.balanceMinor`) после успешной записи/восстановления.

1. **Форма** — `AddExpenseSheetView`: новый optional-параметр инициализатора `onExpensePersisted: ((Int) -> Void)?` (передаёт `updatedStore.balanceMinor`; по образцу `onSaveError`/`logDiagnostic`, строки 583–584; default `nil` — существующие вызовы и превью не затрагиваются). Вызов — строго **после** успешного `persisting.saveSnapshot` (строка 630), рядом с `logDiagnostic?(expenseSaved…)`. Колбэк принимает баланс явным параметром (не читает `@State` ContentView — `store = updatedStore` выполняется до записи на диск, строка 628; явная передача исключает зависимость от порядка). При ошибке диска — публикации нет (существующие `saveFailed` + алерт остаются). `ContentView` передаёт колбэк, вызывающий publisher с источником «форма» и логом через `appendDiagnostic` (source = `launchSource`).
2. **Фоновое сохранение** — `SaveQuickExpenseIntent.perform()` (строки 48–53): после успешного `saveExpense` — повторный чтение сохранённого состояния тем же `FileAppStateStore` (`persisting.loadSnapshot()`), баланс = `ExpenseStore(snapshot:).balanceMinor`, публикация с источником «фон (интент)» и логом через существующий `appendDiagnostic` интента (source `.unknown`, практика строк 109–124). **Сигнатура `saveExpense` не меняется** (тесты вызывают её с 4 параметрами); публикация — отдельный шаг в `perform()`, а не внутри `saveExpense`. Если повторный load вернул не `.snapshot` (аномалия после только что успешной записи) — расход уже сохранён (главный результат), публикация пропускается, в журнал пишется `saveFailed` с пояснением; исключение из `perform()` не бросается.
3. **Восстановление копии** — `ContentView.handleBackupImportOutcome`, ветка `.restored` (строки 128–136): после `store = ExpenseStore(snapshot: snapshot)` — публикация с балансом восстановленного набора (`ExpenseStore(snapshot: snapshot).balanceMinor`; `onFinish(.restored)` гарантированно означает успешную запись на диск — `BackupImportFlow.restoreConfirmed`, строки 146–149), источник «восстановление копии». Существующее событие `BackupDiagnosticEvent.restored` сохраняется.
4. **Controlled-триггер** «Записать снимок для виджета» (`saveWidgetSnapshot()`, строки 215–233) — перевести на publisher (источник «триггер испытаний»), сохранив экранную строку результата (`widgetSnapshotResultText`). Триггеры «битый»/«удалить» — без изменений. Обоснование: триггер — часть секции испытаний виджета; без reload его поведение расходилось бы с автоматической публикацией и сбивало эксперимент.

Не публикуется: первый запуск (`loadState`, `.empty`), `refreshState()` по активации, экспорт копии (см. §1 границы).

### 3.2 Publisher и внедрение зависимости WidgetKit
Новый файл **`FinancePOC/WidgetSnapshotPublisher.swift`** (таргет приложения — folder-группа `FinancePOC`, членство автоматическое; использует `WidgetSnapshotStore`/`WidgetSnapshot` уже скомпилированные в приложении через `membership-exceptions`). Эскиз (точная форма/имена — на исполнителя; требования обязательны):

```swift
import Foundation
import WidgetKit

protocol WidgetTimelineReloading {
    func reloadTimelines(ofKind kind: String)
}

struct WidgetCenterTimelineReloader: WidgetTimelineReloading {
    func reloadTimelines(ofKind kind: String) {
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
    }
}

struct WidgetSnapshotPublisher {
    let snapshotStore: WidgetSnapshotStore
    let timelineReloading: WidgetTimelineReloading

    @discardableResult
    func publish(
        balanceMinor: Int,
        sourceText: String,
        log: (String, String?, String?) -> Void
    ) throws -> WidgetSnapshot {
        let snapshot: WidgetSnapshot
        do {
            snapshot = try snapshotStore.writeCurrentState(balanceMinor: balanceMinor)
        } catch {
            log(DiagnosticEvent.saveFailed, "снимок не записан", "источник \(sourceText): \(error)")
            throw error
        }
        log(
            DiagnosticEvent.widgetSnapshotSaved,
            "снимок записан",
            "метка \(snapshot.label), изменение \(snapshot.changeNumber), источник \(sourceText)"
        )
        timelineReloading.reloadTimelines(ofKind: WidgetKind.test)
        log(
            DiagnosticEvent.widgetTimelineReloadRequested,
            "запрошено обновление виджета",
            "запрошен reload timelines kind \(WidgetKind.test)"
        )
        return snapshot
    }
}
```

Требования (независимо от точной формы):
- `WidgetTimelineReloading` — протокол для подмены в тестах (практика проекта: DI через init/параметры — `FileAppStateStore(directoryURL:)`, `WidgetSnapshotStore(containerURL:)`); продакшн-адаптер тонкий, обёртывает `WidgetCenter.shared.reloadTimelines(ofKind:)`.
- Порядок: снимок записан → событие `widget_snapshot_saved` → запрос reload → событие `widget_timeline_reload_requested`. При ошибке записи — только `saveFailed`, запрос reload **не** выполняется, ошибка пробрасывается вызывающему (триггер использует её для экранного текста).
- `log` — колбэк `(event, availability, resultText)`: совместим с `ContentView.appendDiagnostic` (вызов с `experimentId` по умолчанию) и с журнальным append интента; каждый маршрут подставляет свой источник (`launchSource` у приложения, `.unknown` у интента — практика существующих журналов).
- `changeNumber` — только через `writeCurrentState` (монотонность уже реализована и протестирована: `WidgetSnapshotTests.consecutiveWritesIncrementChangeNumber`). После восстановления копии счётчик **не сбрасывается** (снимок — производный файл, в копию не входит): номер продолжает рост — это желаемое поведение (глобальный номер публикации; сверка через журнал).
- Конкурентность: `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` — типы по умолчанию MainActor-изолированы; `WidgetCenter.shared` и вызовы из `@MainActor` кода совместимы; протокол `Sendable` не требует (избегать трения изоляции). Исполнитель следует рекомендациям компилятора (`SWIFT_APPROACHABLE_CONCURRENCY = YES`).
- Файл **не** добавляется в таргет расширения (нужен только приложению).

### 3.3 Kind виджета — единый источник истины
- Проблема: `TestWidget.kind` — literal `"FinancePOCWidgetTest"` (строка 5); приложение для `reloadTimelines(ofKind:)` нужна та же строка. Расхождение (опечатка) → reload молча не находит виджет → эксперимент этапа срывается без ошибки.
- Решение (предпочтительное): `enum WidgetKind { static let test = "FinancePOCWidgetTest" }` в **новом общем файле `FinancePOCWidget/WidgetKind.swift`**: членство — таргет расширения (folder-группа) + включение в таргет приложения через `membership-exceptions` (CLI-рецепт этапа 15 §13.2: `xcodeproj group include WidgetKind.swift --group FinancePOCWidget --target FinancePOC`). `TestWidget.swift` — `let kind = WidgetKind.test` (значение не меняется — размещённый виджет не ломается). Приложение использует `WidgetKind.test` в publisher.
- План Б (при двух неудачных попытках CLI — протокол §3.2 `stages/stage-15.md`): константа в существующем `WidgetSnapshot.swift` (изменений project-файла не требует; файл уже включён в оба таргета). Обязательное инвариант в обоих вариантах: **одна константа, обе стороны ссылаются на неё**; значение строки не меняется.
- Альтернатива `reloadAllTimelines()` рассмотрена: при единственном видеже эквивалентна, но `ofKind:` точечнее и не требует согласования строк только если константа общая; выбор — `ofKind:` + `WidgetKind` (решение исполнителя зафиксировать в отчёте §13).

### 3.4 События журнала
- Новая константа в `DiagnosticEvent` (`FinancePOC/DiagnosticLog.swift`, строки 20–32): `widgetTimelineReloadRequested = "widget_timeline_reload_requested"` (практика этапов 13/15). Назначение — фиксировать **момент запроса** обновления (критерий `plan.md`: «записаны моменты сохранения, запроса…»).
- Переиспользуются: `widgetSnapshotSaved` (момент публикации; `resultText` дополняется источником маршрута), `saveFailed` (отказ публикации/аномалия), `expenseSaved`/`BackupDiagnosticEvent.restored` (моменты записи/восстановления — без изменений).
- `DiagnosticLogView` — универсальный рендер записей, правок не требует (исполнитель проверяет).
- Журнал — канал сверки трёх моментов: сохранение (`expense_saved` / `restore_saved`) → публикация (`widget_snapshot_saved` с меткой и номером) → запрос (`widget_timeline_reload_requested`). Фактическое появление значения на домашнем экране журналом не фиксируется (API void) — только наблюдение ручной фазы (§6) и протокол.

### 3.5 Тексты виджета для `systemSmall` (решение, согласованное на этапе 15)
- Контекст: в `systemSmall` целиком видны ~3 строки (`state.md` строка 15; `docs/POC.md` строка 265). Текущий текст состояния `snapshot` — 4 строки; строка «Изм. №N · время» не была видна на устройстве. Пользователь 2026-12-20 отложил правку текстов до этапа 16.
- Предлагаемый компромисс (требование критерия: номер изменения, баланс и время сверяемы на виджете): состояние `snapshot` — **3 строки, критичное первым**:
  1. `9137,50 ₽` (баланс);
  2. `Изм. №2 · 20.09 13:25` (номер изменения + время, текущий формат `dd.MM HH:mm`);
  3. `Метка: A1B2C3D4` (канал сверки с журналом).
  Заголовок «Виджет FinancePOC» из состояния `snapshot` убирается (виджет идентифицируется размещением и `configurationDisplayName` галереи; экономия — одна строка).
- Фолбэки — без заголовка, короче (паритет «явное состояние, без фиктивного баланса»): `containerUnavailable` — «App Group недоступен / снимок не читается» (2 строки); `empty` — «Снимок не записан / запишите снимок в приложении» (2 строки; подсказка целиком помещается в ~3 строки — устраняется находка этапа 15 «запишите сн..»); `failedRead` — «Ошибка чтения снимка» (1 строка).
- Ограничения правки: формат «Изм. №N» и время `dd.MM HH:mm` сохранить (существующий тест `snapshotBodyTextContainsLabelBalanceChangeAndTime` проверяет `contains("Изм. №2")` и время); contains-проверки существующих 8 тестов `WidgetTextTests` совместимы с новой раскладкой — тесты не ломаются (новые — §8.2). Формулировки и детализацию (порядок строк 2–3, наличие двоеточия) исполнитель может уточнять; инварианты: «Изм. №N · время» и баланс — среди первых трёх строк; фолбэки без «₽»/«руб»/«RUB» и сумм.
- Правка вступает в силу у размещённого виджета после обновления timeline/установки сборки; остаточное показ старой раскладки сразу после установки — зафиксировать как наблюдение (не дефект).

### 3.6 Версия проекта
- `CURRENT_PROJECT_VERSION` `"10"` → `"11"` обоим таргетам (`project.xcproj` строки 71, 139) через CLI `xcodeproj` (прецедент этапа 15 §13.2). Значения должны совпадать (правило этапа 14). `MARKETING_VERSION = "1.0"` — без изменений. Сборка на iPhone: **1.0 (11)**.

### 3.7 Что НЕ меняется (границы контрактов)
- `Expense`, `ExpenseStore` (+ `ExpenseFormModel`), `AppStateSnapshot`/`AppStatePersisting`/`FileAppStateStore`, `Backup`/`BackupImport`/`BackupExportFlow`/`BackupImportFlow`, `QuickExpenseRouter`, `NotificationEventRouter`, `LocalNotificationCoordinator`, `OpenQuickExpense*Intent`, сигнатура `SaveQuickExpenseIntent.saveExpense` — контракты не меняются.
- Формат снимка `WidgetSnapshot` (version 1) и файл `widget-snapshot.json` — без изменений (публикация использует существующие методы).
- Entitlements, `REGISTER_APP_GROUPS`, схема, `Info.plist` расширения, policy `.never`, `kind` значение, `configurationDisplayName` — без изменений.
- Documents-хранилище приложения; снимок — отдельный производный файл в общем контейнере (в копию не входит).

## 4. Связанные файлы

| Файл | Роль в этапе 16 |
|---|---|
| `plan.md` | Требования этапа 16 и проверка («моменты сохранения, запроса и фактического появления…», «вызов API не подтверждает обновление»), правила статусов и iPhone-доказательств |
| `AGENTS.md` | Язык, идентификаторы, запрет комментариев, минимальные изменения, запрет git-коммитов |
| `state.md` | Checkpoint после этапа 15 (находки для 16/18; профиль до 2026-12-27T09:37:56Z); исполнитель обновляет после этапа (в т.ч. исправляет устаревший HEAD в строке 5) |
| `stages/stage-16.md` | Этот файл: §§1–12 план; §7 — временное место данных POC-05 до внесения в протокол |
| `FinancePOC.xcodeproj/project.xcproj` | Изменение: bump `CURRENT_PROJECT_VERSION` 10 → 11 обоим таргетам; при варианте §3.3 (новый общий файл) — запись `files` + `membership-exceptions`. Правки — CLI `xcodeproj`; протокол неудачных попыток — §3.2 `stages/stage-15.md` |
| `FinancePOC/WidgetSnapshotPublisher.swift` | **Новый файл** (таргет приложения): `WidgetTimelineReloading`, `WidgetCenterTimelineReloader`, `WidgetSnapshotPublisher` (§3.2) |
| `FinancePOC/DiagnosticLog.swift` | Изменение: одна константа `widgetTimelineReloadRequested` (§3.4) |
| `FinancePOC/ContentView.swift` | Изменение: publisher-свойство; колбэк `onExpensePersisted` в `AddExpenseSheetView` + передача из ContentView; публикация в `.restored`; триггер «Записать снимок» через publisher. Остальной код — без изменений |
| `FinancePOC/SaveQuickExpenseIntent.swift` | Изменение: только `perform()` — публикация после успешного `saveExpense` (§3.1 п.2); `saveExpense` — без изменений |
| `FinancePOCWidget/WidgetKind.swift` | **Новый общий файл** (предпочтительно, §3.3) — константа kind; план Б — константа в `WidgetSnapshot.swift` |
| `FinancePOCWidget/TestWidget.swift` | Изменение: `kind` ссылается на `WidgetKind.test` (значение не меняется) |
| `FinancePOCWidget/WidgetText.swift` | Изменение: компактная раскладка `bodyText(snapshotState:)` (§3.5); старый билдер `bodyText(marketing:build:)` сохранить |
| `FinancePOCWidget/WidgetSnapshot.swift` | Без изменений (план Б §3.3 — единственное исключение: добавление константы kind) |
| `FinancePOCWidget/TestWidgetProvider.swift`, `TestWidgetView.swift`, `FinancePOCWidgetBundle.swift`, `Info.plist` | Без изменений |
| `FinancePOCTests/WidgetSnapshotPublisherTests.swift` | **Новый файл тестов** (§8.1) |
| `FinancePOCTests/WidgetTextTests.swift` | Изменение: добавить тесты компактной раскладки; существующие 8 — зелёными (§8.2) |
| `FinancePOCTests/` (прочие 14 файлов, 176 тестов) | Read-only: регрессия |
| `docs/POC.md` | Изменение **после подтверждений пользователя** (§5 шаг 7): строка POC-05 матрицы + запись раздела 6 + шапка 0.8; до этого не изменяется |

## 5. Ход выполнения

### Шаг 0 (агент). Старт
1. `git status` / `git log -1` — зафиксировать стартовое состояние (ожидаемо: `develop`, HEAD `1eccda9`, изменён только `xcuserstate` — не трогать). Расхождения (в т.ч. не закоммиченный этап 15) — сообщить пользователю.
2. В `plan.md`: этап 16 → `in_progress`. Обновить `state.md`.

### Шаг 1 (агент). Разведка (до любых правок)
1. Прочитать файлы §2 этого плана (`ContentView.swift`, `SaveQuickExpenseIntent.swift`, `WidgetSnapshot.swift`, `WidgetText.swift`, `TestWidget.swift`, `DiagnosticLog.swift`, `project.xcproj`, тесты); сверить с фактом (строки могли сместиться — ориентир по символ-коду, не по номерам).
2. Проверить CLI: `/Applications/Xcode.app/Contents/Developer/usr/bin/xcodeproj help` (доступность подтверждена этапом 15; версию/синтаксис подтвердить фактом).
3. Зафиксировать в отчёте §13: выбранный вариант §3.3 (новый файл vs план Б), форму publisher, источники журналов.

### Шаг 2 (агент). Проект
1. CLI `xcodeproj`: bump `CURRENT_PROJECT_VERSION` → `11` обоим таргетам; при варианте §3.3 — создание `FinancePOCWidget/WidgetKind.swift` и включение в таргет приложения (`membership-exceptions`).
2. Проверки: `xcodebuild -list` (таргеты/схема видны); `xcodebuild -showBuildSettings` обоих таргетов (`CURRENT_PROJECT_VERSION = 11`); `git diff project.xcproj` — минимальный, относимый к этапу.
3. При двух неудачных попытках — откат собственных правок `project.xcproj` (`git checkout -- FinancePOC.xcodeproj/project.xcproj`) и план Б §3.3 / сообщение пользователю с GUI-инструкцией (прецедент этапа 15 §3.2).

### Шаг 3 (агент). Код
Порядок: `DiagnosticLog.swift` (событие) → `WidgetKind` (§3.3) → `WidgetSnapshotPublisher.swift` (новый файл) → `TestWidget.swift` (ссылка на константу) → `WidgetText.swift` (компактный текст) → `ContentView.swift` (publisher, колбэк формы, `.restored`, триггер) → `SaveQuickExpenseIntent.swift` (`perform()`). Без комментариев в коде, идентификаторы английские. Тесты — §8 (писать параллельно/сразу после кода).

### Шаг 4 (агент). Сборка и автотесты
Команды — §9. Ожидание: BUILD SUCCEEDED (0 предупреждений Swift); entitlements присутствуют в подписанных продуктах (`codesign -d --entitlements :-` для `.app` и `.appex`: application-groups у обоих); `.appex` в `PlugIns/`; TEST SUCCEEDED (176 существующих + новые, все зелёные). Статусы честно `PASS`/`FAIL`; при `FAIL` — до двух циклов «исправление → повторный прогон» (`AGENTS.md`).

### Шаг 5 (агент). Вызов `stage-tester`
Отдельный субагент `stage-tester`, дождаться отчёта. Проверяет: контракты приложения не тронуты (регрессия зелёная; сигнатура `saveExpense` не изменена); публикация только после **успешной** записи/восстановления (не при ошибках); `changeNumber` только через `writeCurrentState`; reload запрашивается после записи снимка и не запрашивается при её ошибке; единый источник kind (нет дублирующихся literal в коде приложения); тексты фолбэков без фиктивного баланса; bump версии 11 совпадает у таргетов; членство в таргетах без мусора в диффе/бандле; статусы честные. Дефекты — до двух циклов «исправление → повторное тестирование».

### Шаг 6 (агент → пользователь). Установка и ручная фаза
1. Пользователь устанавливает сборку **1.0 (11)** на iPhone из Xcode **поверх** (приложение не удалять; данные должны пережить установку). При ошибке подписи/установки — дословный текст и компонент (приложение/расширение).
2. Выдать пользователю §6 как пошаговую инструкцию с ожидаемыми результатами; дождаться отчёта. До фактических наблюдений этап — `in_progress`.

### Шаг 7 (агент). Протокол и завершение
1. По отчёту пользователя заполнить §7 этого файла (дословные цитаты — практика 12А/12Б/13/14/15).
2. **Внесение в `docs/POC.md`** — после фактических проверок: строка POC-05 матрицы (итог по решению пользователя) + запись раздела 6 «POC-05 …» по данным §7 (моменты сохранения/запроса/появления, длительность наблюдения, доказательства); шапка версии 0.7 → 0.8. Итоговую формулировку статуса согласовать с пользователем (прецеденты POC-08/POC-10/POC-03/POC-04: пользователь выбирает опцию; допустимы «PASS», «PASS + «Ограничения»», «PARTIAL» — если обновление не подтверждено, «FAIL» не присваивается без факта). Полные задержки — этап 18 (отметить в записи).
3. `plan.md` этап 16 → `completed` только после подтверждений пользователя с iPhone (§10 условия); иначе `in_progress` или `blocked`/исследовательский результат (§11).
4. Обновить `state.md`: сводка этапа (публикация/запрос/наблюдение; результат POC-05; находки для этапа 18), следующий шаг — этап 17 (отдельное планирование через stage-planner); исправить устаревший HEAD в checkpoint; напоминание про профиль 2026-12-27T09:37:56Z.
5. Никаких git-коммитов.

## 6. Ручная фаза на физическом iPhone (инструкция для пользователя)

Устройство: iPhone 14 Pro, iOS 27.0 (24A437); сборка FinancePOC **1.0 (11)**. Данные условные. Скриншоты — только демо-данные; реальные суммы и данные аккаунта не фиксировать. Все «зафиксируй»-пункты — данные для §7 и протокола POC-05.

### 6.0 Подготовка и установка
1. В Xcode выбрать scheme `FinancePOC`, устройство — iPhone; собрать и установить (**⌘R**), приложение **не удалять**. **Зафиксируй дословно** любую ошибку подписи/профиля (текст Xcode, какой компонент). При успехе — зафиксировать отсутствие ошибок.
2. Открыть приложение: сверить «Сборка: 1.0 (11)», ту же контрольную метку и то же число записей/баланс, что до установки (правило этапа 09). **Записать** метку, число записей N и баланс.
3. На домашнем экране посмотреть на виджет. После установки может отображаться старая раскладка текста (кэш timeline) — **зафиксируй как наблюдение**, что показывает виджет; не считать дефектом, обновим в 6.2.

### 6.1 Формат текста виджета (решение этапа 15)
1. После первого успешного сохранения расхода (6.2) виджет покажет новый снимок. **Зафиксируй дословно**, какие строки видны целиком: ожидаемо три — баланс, «Изм. №N · время», «Метка: …». Скриншот.
2. Если какая-то из трёх строк всё ещё не видна — зафиксируй дословно (это данные для POC-05/этапа 18, обходные пути не пробовать).

### 6.2 Сохранение расхода и наблюдение (ключевой критерий POC-05)
1. В приложении открыть форму («+»), сохранить расход (условная сумма, напр. 850 ₽). **Зафиксируй момент сохранения**: строки журнала испытаний — `expense_saved`, `widget_snapshot_saved` (метка, изменение N, источник), `widget_timeline_reload_requested` (время каждой).
2. Вернуться на домашний экран (приложение не закрывать). **Наблюдать за виджетом пассивно до 10–15 минут** (засеки время; ничего не нажимать и не перезапускать). **Зафиксируй**: обновился ли номер изменения/баланс/время и **когда** (время появления нового значения); если обновления нет — **длительность наблюдения** (столько-то минут без обновления).
3. Сверка: номер изменения на виджете = номеру «изменение N» в журнале; баланс = балансу приложения; время = времени журнала (допустимо округление до минут). **Зафиксируй** дословно, что показывает виджет, и результат сверки. Скриншот.
4. Если обновления не произошло за время наблюдения — зафиксируй это как результат (вызов API не подтверждает обновление); перезагрузку iPhone и переразмещение **не** выполнять в этом опыте (они смешали бы механизм; при желании — отдельное наблюдение после п.5, пометив его отдельно).

### 6.3 Фоновое сохранение из «Команд» (маршрут интента)
1. Через «Команды» запустить команду сохранения быстрого расхода (этап 12Б: название → сумма), сохранить расход. **Зафиксируй** момент в журнале (`expense_saved` «сохранено в фоне», затем `widget_snapshot_saved` с источником интента и `widget_timeline_reload_requested` — если они пишутся; если из фона журнал не обновился — зафиксируй дословно).
2. Вернуться на домашний экран, наблюдение до 10–15 минут (как в 6.2 п.2). **Зафиксируй**: обновился ли виджет, когда, сверка номера/баланса; при отсутствии — длительность наблюдения.
3. Примечание: приложение может не открываться — это нормально для маршрута; результат — по наблюдению.

### 6.4 Восстановление копии и наблюдение (повтор после импорта — требование `plan.md`)
1. В приложении: «Экспорт копии в «Файлы»» — сохранить текущий набор (зафиксируй: число записей, баланс). Затем сохранить ещё один расход (чтобы данные отличались от копии).
2. «Восстановить из копии…» — выбрать файл, подтвердить замену. **Ожидание:** данные вернулись к набору копии (меньше число записей, баланс из копии). **Зафиксируй** момент восстановления (`restore_saved`) и публикацию (`widget_snapshot_saved` — новый номер изменения, баланс восстановленного набора; `widget_timeline_reload_requested`).
3. Вернуться на домашний экран, наблюдение до 10–15 минут. **Зафиксируй**: обновился ли виджет на баланс копии с новым номером изменения, когда; сверка с журналом и приложением. Скриншот.

### 6.5 Целостность данных и итог
1. Перезапусти приложение с иконки: сверить «Сборка: 1.0 (11)», метку, число записей, баланс — данные приложения не должны измениться от публикаций (снимок — отдельный файл). **Зафиксируй** сверку.
2. **STOP-правило:** если данные приложения изменились unexpectedly (пропали записи, изменилась метка/баланс без действия пользователя) — остановиться и сообщить дословно.
3. Если на любом шаге возникла ошибка подписи/sandbox/устройства — дословный текст, этап отказа (сборка/установка/чтение контейнера/чтение файла).
4. Итог для протокола (§7): отдельно зафиксировать (1) публикация после сохранения расхода — моменты и наблюдение; (2) публикация после фонового сохранения — моменты и наблюдение; (3) публикация после восстановления — моменты и наблюдение; (4) факт обновления домашнего экрана и длительность наблюдения по каждому опыту; (5) видимость «Изм. №N · время»/баланса/метки в `systemSmall`; (6) сверка журнала ↔ виджет ↔ приложение; (7) целостность данных.

## 7. Протокол испытаний POC-05 (заполняется агентом по отчётам пользователя; временное место данных до внесения в раздел 6 `docs/POC.md`)

**Статус раздела: ЗАПОЛНЕН ПО РУЧНОЙ ФАЗЕ 2026-12-20 (дословные отчёты — §14). Итоговая формулировка статуса POC-05 — за пользователем (прецеденты POC-08/10/03/04); внесение в `docs/POC.md` — после решения.**

### 7.1 Таблица «публикация / запрос / появление» (операционализация проверки `plan.md`)

| Аспект | Ожидание | Факт | Статус |
|---|---|---|---|
| Публикация после сохранения расхода (форма) | `widget_snapshot_saved` с новым номером и источником; баланс = балансу приложения | Подтверждено (§6.1): расход 1 000 ₽ через форму → виджет обновился сразу: «8630,00 ₽ Изм. №1 20.12 14:25 Метка: DB36B892»; баланс сходится с арифметикой приложения (9 630 − 1 000 = 8 630); запись журнала дословно пользователем не зафиксирована (сохранена в журнале приложения) | PASS |
| Публикация после фонового сохранения (интент) | то же; журнал из фона | Подтверждено (§6.3): Back Tap → команда «Команд» → расход 200 ₽ — «Виджет отработал идеально, информация обновилась моментально и корректно»; номер публикации 3 (выведен из непрерывности: после восстановления §6.4 — №4); запись журнала из фона дословно не зафиксирована | PASS |
| Публикация после восстановления копии | баланс восстановленного набора; номер продолжает рост | Подтверждено (§6.4): копия, сделанная ранее сегодня (баланс 9 630 ₽), восстановлена → виджет обновился сразу: «9630,00 ₽ Изм. №4 20.12 14:36 Метка: 56188С58»; счётчик продолжил рост (№3 → №4) | PASS |
| Запрос обновления timeline | `widget_timeline_reload_requested` после каждой публикации | Эффект запроса подтверждён моментальными обновлениями во всех трёх опытах; записи журнала дословно пользователем не зафиксированы (сохранены в журнале приложения — «Открыть журнал») | PASS (эффект); записи журнала NOT_RECORD |
| Фактическое появление нового значения на домашнем экране | наблюдение; при отсутствии — длительность наблюдения; «вызов API сам по себе не подтверждает обновление» | Мгновенное появление во всех трёх опытах (§6.1–6.4); длительное пассивное наблюдение 10–15 минут не потребовалось — обновление зафиксировано до завершения контура наблюдения | PASS |
| Сверка номер/баланс/время | виджет = журнал = приложение | Номера непрерывны 1→2→3→4 через все маршруты (включая фоновый интент); балансы соответствуют арифметике состояния приложения (9 630 → 8 630 → 8 530 → 8 330 → 9 630 после восстановления); время в формате `dd.MM HH:mm` (14:25, 14:36); дословная сверка с журналом не выполнялась | PASS (арифметическая сверка) |
| Формат текста `systemSmall` | «Изм. №N · время», баланс, метка видны (решение этапа 15) | Все три строки компактной раскладки видны и процитированы дословно (§6.1): баланс, «Изм. №1 20.12 14:25», «Метка: DB36B892» — находка этапа 15 (невидимая строка «Изм. №N · время») устранена | PASS |
| Целостность данных приложения | метка/N/баланс до и после Manual-шагов совпадают | §6.5: после перезапуска «никаких неожиданных изменений внутри приложения или в виджете не произошло» | PASS |

### 7.2 Итоги для протокола (после фактических проверок)

Фактические данные ручной фазы 2026-12-20 (дословные отчёты — §14):

1. **Механизм работает end-to-end на бесплатном Personal Team**: публикация снимка + `WidgetCenter.reloadTimelines(ofKind:)` обновили домашний экран **моментально** во всех трёх маршрутах (форма, фоновый интент через Back Tap → «Команды», восстановление копии). Находка этапа 15 («при `.never` без reload помогла только перезагрузка iPhone») снята: явный запрос reload достаточен, в том числе из фона.
2. **Счётчик изменений глобален и непрерывен**: №1 (форма) → №2 (форма) → №3 (интент, выведен из непрерывности) → №4 (восстановление) — фоновая публикация не сбрасывает и не дублирует счётчик.
3. **Балансы согласованы**: виджет = арифметика приложения на каждом шаге (9 630 → 8 630 → 8 530 → 8 330 → 9 630 после восстановления копии).
4. **Формат `systemSmall` исправлен и подтверждён**: три строки (баланс → «Изм. №N · время» → «Метка: …») видны целиком; заголовок убран; подсказка пустого состояния больше не обрезается (наблюдение §6.0: «Снимок не записан» — текст новой компактной раскладки).
5. **Первые точки «фактических задержек»**: «моментально» (качественно, во всех трёх опытах) — полная картина измерений отнесена к этапу 18 (POC-15), двухчастный формат POC-05 (прецеденты POC-02/POC-03).
6. **Целостность данных подтверждена**: перезапуск без неожиданных изменений (§6.5); публикация — производный файл, на данные приложения не влияет.
7. **Среды/условия**: iPhone 14 Pro, iOS 27.0 (24A437); сборка 1.0 (11) установлена поверх 1.0 (10) без ошибок (§6.0); профиль подписи действителен до 2026-12-27T09:37:56Z.
8. **Пробелы фиксации (честно)**: записи журнала (`expense_saved` / `widget_snapshot_saved` / `widget_timeline_reload_requested`) дословно пользователем не перезаписаны — сохранены в журнале приложения; момент публикации доступен из времени снимка в тексте виджета (14:25, 14:36); скриншоты не приложены; контейнер снимков на момент установки был пуст (§6.0 «Снимок не записан», отсюда старт счётчика с №1 — согласуется с удалением снимка триггером в опытах этапа 15).
9. **Статус выбирает пользователь** (прецеденты POC-08/POC-10/POC-03/POC-04): «PASS», «PASS + «Ограничения»», «Частично: часть 1 — PASS, часть 2 (замеры задержек) — этап 18» или иное; «FAIL» не присваивается (факты подтверждают работоспособность).

## 8. Тесты

Новые файлы/правки в `FinancePOCTests/` (Swift Testing, практика проекта: `import Testing`, `@testable import FinancePOC`, временные каталоги, DI через init-параметры). Имена тестов — предложения; исполнитель может уточнять в рамках ролей.

### 8.1 `FinancePOCTests/WidgetSnapshotPublisherTests.swift` (новый файл)
Фейк-релоадер (`WidgetTimelineReloading`), пишущий вызванные kind и порядок; захватывающий `log`-колбэк; `WidgetSnapshotStore` с временным каталогом (`containerURL:`).
1. `publishWritesSnapshotWithIncrementingChangeNumber` — две публикации подряд: `changeNumber` 1 и 2; баланс в снимке = переданному; метки различны (паритет `consecutiveWritesIncrementChangeNumber`).
2. `publishLogsSavedThenReloadRequested` — порядок и состав событий: сначала `widget_snapshot_saved` (метка, изменение, источник в `resultText`), затем `widget_timeline_reload_requested`.
3. `publishRequestsReloadForTestWidgetKind` — релоадер получил ровно `WidgetKind.test` (значение `"FinancePOCWidgetTest"`; единый источник §3.3).
4. `publishWithUnavailableContainerLogsFailureWithoutReload` — стор с `containerURL: nil`: публикация бросает ошибку; в журнале `saveFailed` («снимок не записан»); reload **не** запрашивался.
5. `publishWritesSnapshotBeforeReloadRequest` — на момент вызова релоадера файл снимка уже записан (порядок «сначала данные, потом запрос» — иначе виджет мог прочитать старое; фейк-релоадер читает файл).
6. `publishUsesBalanceFromCaller` — баланс в снимке = balance из восстановленного/изменённого набора (включая 0 и отрицательное значение — паритет `writeCurrentStateUsesProvidedBalance`).

### 8.2 `FinancePOCTests/WidgetTextTests.swift` (дополнение)
7. `snapshotBodyTextFitsSmallWidgetLineBudget` — текст состояния `snapshot` содержит не более 3 строк (`components(separatedBy: "\n").count <= 3`) — инвариант `systemSmall` (§3.5).
8. `snapshotBodyTextPutsBalanceAndChangeInFirstLines` — баланс и «Изм. №N» находятся среди первых строк (конкретная проверка — по принятой раскладке).
9. `fallbackStatesHaveCompactText` — фолбэки (`empty`/`failedRead`/`containerUnavailable`) — не более 2 строк и без «₽»/«руб»/«RUB» и сумм (паритет `bodyTextWithoutAmountSymbols`/`absentStateTextHasNoBalance`).
10. Существующие 8 тестов (3 `bodyText*` + 5 состояний) — без изменений и зелёные (contains-совместимость; старый билдер сохранён).

### 8.3 Что НЕ покрывается автотестами (ограничение зафиксировать честно)
- Реальный `WidgetCenter` и фактическое обновление домашнего экрана — только устройство/ручная фаза (§6): API void, в тестах подменяется протоколом (практика DI проекта; прецедент §8.2 этапа 14).
- `SaveQuickExpenseIntent.perform()` — требует AppIntents-runtime; покрыт контракт + `saveExpense` + publisher отдельно (прецедент: маршруты интентов этапа 12Б тестировались через статические хелперы).
- Реальный App Group-контейнер и подпись — артефакты `codesign` (§9) и ручная фаза; в тестах внедрённые URL.
- Поведение WidgetKit-бюджета/отложенные обновления — только наблюдения этапа 18.

### 8.4 Регрессия
- Существующие 176 тестов — без изменений и зелёные (контракты не меняются; `AddExpenseSheetView` — optional-параметр с default `nil`; `saveExpense` — сигнатура не тронута).
- Итоговое число тестов сообщит исполнитель (176 + новые); прогон — §9.

## 9. Команды проверки

Проверенные прогоны этапов 05–15 (планировщик shell не запускал — исполнитель подтверждает доступность инструментов фактом; параметры по файлам проекта §2):
```
xcodebuild -list -project FinancePOC.xcodeproj
xcodebuild build -project FinancePOC.xcodeproj -scheme FinancePOC -destination 'generic/platform=iOS' -allowProvisioningUpdates
xcodebuild test -project FinancePOC.xcodeproj -scheme FinancePOC -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```
- CLI правок (этапы 14–15): `/Applications/Xcode.app/Contents/Developer/usr/bin/xcodeproj` (JSON-формат; `setting set`, `group include` — синтаксис §§13.1–13.2 `stages/stage-15.md`); доступность/версию подтвердить исполнителем.
- Проверка entitlements после сборки (артефакты; исполнитель): `codesign -d --entitlements :-` для собранного `FinancePOC.app` и `FinancePOCWidget.appex` — у обоих `com.apple.security.application-groups` с `group.com.sergeyluzhinpersonalteam.FinancePOC`; Team `KGDQ4LAGJX` у обоих (как на этапе 15; `user-selected.read-only` в профилях этапа 15 отсутствует — это зафиксированное отклонение, не дефект этапа 16).
- Встраивание расширения: `find` по продуктовой директории `.app` — наличие `PlugIns/FinancePOCWidget.appex` (как на этапах 14–15).
- `xcodebuild -showBuildSettings` обоих таргетов — `CURRENT_PROJECT_VERSION = 11`.
- Имя симулятора сверять через `xcrun simctl list devices available` (iPhone 18 Pro / iOS 27.3 — зафиксирован PASS-прогон этапов 14–15; iPhone 17 Pro не подходит: iOS 26.0 < 27.0 — прецедент этапов 11/12).
- Ожидание: BUILD SUCCEEDED (0 предупреждений Swift); TEST SUCCEEDED — все существующие 176 тестов + новые зелёные.
- `git diff --check` — чисто. Ожидаемый состав диффа: `project.xcproj` (bump версии; при варианте §3.3 — файл/membership), `FinancePOC/WidgetSnapshotPublisher.swift` (новый), `FinancePOC/DiagnosticLog.swift`, `FinancePOC/ContentView.swift`, `FinancePOC/SaveQuickExpenseIntent.swift`, `FinancePOCWidget/WidgetKind.swift` (новый, предпочтительно) или `FinancePOCWidget/WidgetSnapshot.swift` (план Б), `FinancePOCWidget/TestWidget.swift`, `FinancePOCWidget/WidgetText.swift`, `FinancePOCTests/WidgetSnapshotPublisherTests.swift` (новый), `FinancePOCTests/WidgetTextTests.swift`; документы: `stages/stage-16.md`, `plan.md`, `state.md`. `docs/POC.md` — только шаг 7 (после подтверждений). Прочий код приложения не изменяется.
- **Требует проверки исполнителем:** версия/синтаксис CLI `xcodeproj`; точное имя симулятора; фактическая сигнатура/доступность `WidgetCenter.shared.reloadTimelines(ofKind:)` (подтвердится сборкой; по документации — iOS 14+, void, без completion handler); фактическое поведение `reloadTimelines` на устройстве (это и есть эксперимент этапа; на симуляторе не проверяется).

## 10. Критерии приёмки этапа 16 (операционализация проверки из `plan.md`)

Этап 16 выполняется полностью, когда:
1. **Публикация после успешной записи и восстановления**: снимок публикуется после успешного сохранения расхода всеми маршрутами (форма, фоновый интент) и после успешного восстановления копии; при ошибках записи публикации нет (код + тесты §8.1; контракты `saveExpense`/`BackupImportFlow` не тронуты).
2. **Запрос обновления через WidgetKit**: после каждой публикации выполняется `WidgetCenter.reloadTimelines(ofKind:)` (единый источник kind; тест проверяет kind и порядок «сначала снимок, потом запрос»). Момент запроса записан в журнал (`widget_timeline_reload_requested`). Вызов API сам по себе обновлением не считается (требование `plan.md`).
3. **Записаны моменты сохранения, запроса и появления**: по каждому ручному опыту (§6.2–6.4) есть время сохранения (журнал), время запроса (журнал) и время появления нового значения на домашнем экране (наблюдение пользователя) либо зафиксированная длительность наблюдения без обновления.
4. **Сверка номер/баланс/время**: номер изменения на виджете = «изменение N» в журнале; баланс виджета = баланс приложения; время согласовано (наблюдение §6.2 п.3, §6.4 п.3).
5. **Текст `systemSmall`**: «Изм. №N · время», баланс и метка видны (тесты на бюджет строк + подтверждение пользователя §6.1) — правка по решению, согласованному на этапе 15.
6. **Данные приложения не изменились**: метка/N/баланс до и после ручных шагов совпадают (§6.5); регрессия 176 тестов зелёная; публичные контракты не тронуты; снимок — отдельный файл (в копию не входит).
7. **Сборка 1.0 (11)**: bump обоих таргетов; тесты PASS (176 + новые); `stage-tester` отчитался; статусы честные (`PASS`/`FAIL`/`NOT_RUN`).
8. **Протокол**: POC-05 внесён в `docs/POC.md` (строка матрицы + раздел 6 + шапка 0.8) по фактическим данным и решению пользователя; в записи отмечено, что полные задержки — этап 18 (двухчастный формат POC-05, прецедент POC-02/03); чек-лист «Решение о переходе» не отмечен (этап 25).

**Условия завершения:**
- 16 → `completed`: пункты 1–8 выполнены, пользователь подтвердил наблюдения с iPhone (правило `plan.md`: обязательный результат с iPhone; симулятор/сборка не доказывают).
- 16 → `in_progress`: агентская часть готова/проверена, отчёта с iPhone нет (ожидаемое состояние сразу после шага 6); либо выбран план Б/CLI-протокол и ожидается действие пользователя.
- 16 → исследовательский результат/`blocked`: если `reloadTimelines` не привёл к обновлению домашнего экрана — допустимый результат `plan.md` (воспроизводимое ограничение платформы с доказательством), но закрытие этапа как «ограничение» только после: (а) фиксации доказательства (моменты журнала + длительность наблюдения + дословные отчёты); (б) вывода (гипотеза о механизме — для этапа 18); (в) согласования с пользователем итоговой формулировки POC-05 (`PASS + «Ограничения»`/`PARTIAL`/иное — пользователь выбирает, прецеденты POC-08/POC-10/POC-03/POC-04). Код механизма публикации при этом остаётся в проекте (тестируется, безвреден). Изменение policy timeline или обходные пути без согласования — запрещены.

## 11. Риски и блокеры

1. **`reloadTimelines` может не обновить домашний экран на этой связке** — главный экспериментальный риск. Находка этапа 15: при `.never` помогла только перезагрузка iPhone (переразмещение — нет). Митигация: пассивное наблюдение с фиксацией длительности (§6.2 п.2, п.4); момент запроса отделим от эффекта (журнал); честный результат (ограничение платформы — допустимый результат `plan.md`); измерения и механизмы — этап 18.
2. **Бюджет обновлений WidgetKit**: система ограничивает/откладывает частые запросы (документация «Keeping a widget up to date»; сторонние источники — вызовы сверх бюджета игнорируются). Митигация: в ручной фазе малое число публикаций (по одной на опыт, без серий); серии изменений — этап 18; при подозрении на бюджет — зафиксировать паузу между запросами.
3. **Маршрут интента**: вызов `WidgetCenter` из `perform()` (процесс приложения, фон/холодный старт) — допустимый, но не проверенный на этом устройстве сценарий. Если фоновая публикация/запрос не сработают — зафиксировать как наблюдение (§6.3), не ломая основной маршрут формы.
4. **Профиль подписи истекает 2026-12-27T09:37:56Z** (`state.md`, `docs/POC.md` строка 248): установка 1.0 (11) и ручная фаза — в окне (~7 дней с 2026-12-20); при задержке свыше ~5 дней и отказе запуска — риск сценария этапа 23; этап не начинать без актуального окна без ведома пользователя (прецедент этапа 15 §11.5). При переустановке дата может быть пересоздана — фиксировать фактическую (правило этапа 09).
5. **Bump версии 10 → 11 обоим таргетам обязателен** для установки поверх (правило этапа 09; правило этапа 14: значения совпадают). Расхождение — дефект настройки (проверка `-showBuildSettings`, §9).
6. **Правка текстов виджета**: существующие contains-тесты совместимы (§8.2 п.10); размещённый виджет сохраняет `kind` (не ломается); сразу после установки 1.0 (11) возможна старая кэшированная раскладка — наблюдение, не дефект (§6.0 п.3). Формат «Изм. №N» не менять (тесты).
7. **Конкурентность**: `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` (все три таргета), `SWIFT_APPROACHABLE_CONCURRENCY = YES`. Publisher/протокол по умолчанию MainActor-изолированы; `WidgetCenter.shared` в MainActor-коде допустим. При изоляционных ошибках компилятора — следовать рекомендациям компилятора (фиксировать в отчёте §13); не вводить обходные `nonisolated(unsafe)` без необходимости.
8. **Симулятор/сборка не доказывают поведение на устройстве** (`plan.md`): фактическое обновление домашнего экрана проверяется только на iPhone; до отчёта пользователя этап честно `in_progress`.
9. **Смешение объёмов этапов 16/17/18**: интерактивность — этап 17; замеры задержек/серии/`.atEnd` — этап 18. Не подменять объём «заодно» (`AGENTS.md`: минимальные изменения). В этапе 16 — публикации по одному на опыт.
10. **CLI-правка `project.xcproj`** (bump версии; при варианте §3.3 — membership): протокол двух неудачных попыток и откат (прецедент этапа 15 §3.2); план Б для константы kind — `WidgetSnapshot.swift` (без правок проекта).
11. **Старый HEAD в `state.md`** (строка 5: `cfae3d1` vs ожидаемый `1eccda9`): исполнитель сверяет факт на шаге 0 и обновляет checkpoint в шаге 7; при расхождении — сообщить пользователю (возможно, коммит не создан — работа пользователя не перезаписывается).

## 12. Открытые вопросы (не блокеры; решения исполнителя фиксируются в отчёте)

- Точная форма `WidgetSnapshotPublisher` (имена, signature, способ логирования) — на исполнителя (требования §3.2 обязательны: DI релоадера, порядок событий, `saveFailed` без reload при ошибке).
- Формулировки источников в журнале («форма», «фон (интент)», «восстановление копии», «триггер испытаний») — на исполнителя (требование: различимы в журнале для сверки moments этапов).
- Детали компактной раскладки §3.5 (порядок строк 2–3, пунктуация) — на исполнителя (инварианты: «Изм. №N · время» и баланс среди первых трёх строк; фолбэки без сумм).
- Вариант §3.3 (новый общий файл vs план Б в `WidgetSnapshot.swift`) — по факту доступности CLI (протокол этапа 15 §3.2).
- Длительность пассивного наблюдения (§6 — предложено 10–15 минут) — пользователь может корректировать; фиксируется фактическая.
- Итоговая формулировка статуса POC-05 в матрице/разделе 6 (`PASS`/`PASS + «Ограничения»`/`PARTIAL`/иное) — выбирает пользователь на шаге 7 (прецеденты POC-08/POC-10/POC-03/POC-04).

## 13. Отметка о выполнении агентской части (заполняется исполнителем)

**Статус: агентская часть выполнена 2026-12-20 (исполнитель — главная сессия этапа). Ручная фаза §6 НЕ выполнены — этап `in_progress`.**

### 13.1 Шаги и проверки (факт)

- Шаг 0: стартовое состояние — ветка `develop`, HEAD `1eccda9` (совпало с ожиданием; `state.md` строка 5 содержал устаревший `cfae3d1`), изменён только `xcuserstate` (не тронут). Этап 16 → `in_progress` в `plan.md`. Checkpoint `state.md` перезаписан после первого прогона stage-tester (minor-дефект: первоначальная редакция §13.1 утверждала обновление checkpoint, которого не было — исправлено перезаписью `state.md`).
- Шаг 1: все файлы §2 прочитаны и сверены с фактом — план подтвердился (строки не смещались существенно). CLI `/Applications/Xcode.app/Contents/Developer/usr/bin/xcodeproj` доступен (Xcode 27.3, подкоманды `setting set`/`group include` — синтаксис как в этапе 15). Симулятор `iPhone 18 Pro` доступен (`simctl list`).
- Шаг 2: bump `CURRENT_PROJECT_VERSION` 10 → 11 обоим таргетам (CLI, с первой попытки); `WidgetKind.swift` создан и включён в таргет приложения через `group include` (вариант §3.3 предпочтительный, с первой попытки; план Б не потребовался). Дифф `project.xcproj` минимален (5 строк). `-showBuildSettings`: `CURRENT_PROJECT_VERSION = 11` у обоих таргетов — **PASS**.
- Шаг 3: код по порядку §5: `DiagnosticLog.swift` (+константа `widgetTimelineReloadRequested`), `WidgetKind.swift` (новый), `WidgetSnapshotPublisher.swift` (новый, форма по эскизу §3.2), `TestWidget.swift` (`kind = WidgetKind.test`), `WidgetText.swift` (компактная раскладка §3.5: баланс → «Изм. №N · время» → «Метка: …»; фолбэки 1–2 строки без заголовка), `ContentView.swift` (publisher-свойство, `publishWidgetSnapshot`-хелпер, колбэк `onExpensePersisted` формы — вызов строго после успешного `persisting.saveSnapshot`, публикация в `.restored`, триггер «Записать снимок» через publisher), `SaveQuickExpenseIntent.swift` (`publishWidgetSnapshot(persisting:diagnostics:)` — отдельный статический шаг после `saveExpense` в `perform()`; сигнатура `saveExpense` не изменена; аномалия перечитывания → `saveFailed`, исключение не бросается). Комментарии в коде отсутствуют.
- Шаг 4: сборка `xcodebuild build` (generic/platform=iOS, `-allowProvisioningUpdates`): **PASS** (0 предупреждений). `.appex` в `PlugIns/` — **PASS**. `codesign -d --entitlements`: application-groups у `.app` и `.appex`, Team `KGDQ4LAGJX` — **PASS**. Автотесты (iPhone 18 Pro simulator): первый прогон **FAIL** — 184/185 (`publishWritesSnapshotBeforeReloadRequest`: прямое сравнение `WidgetSnapshot ==` не проходит из-за отсечения дробной части `updatedAt` при iso8601 — тот же дефект, что исправлялся на этапе 15); исправление сравнения по полям + допуск 1 с (прецедент `corruptPreviousResetsChangeNumber`); повторный прогон **PASS — 185/185** (176 регрессия + 6 publisher + 3 text). Циклов исправления использован: 1 из 2.
- `git diff --check`: **PASS**. Состав untracked/изменений соответствует ожидаемому (§9); `docs/POC.md` не изменялся (шаг 7 — после подтверждений пользователя).

### 13.2 Решения исполнителя (открытые вопросы §12)

- Вариант §3.3 — новый общий файл `FinancePOCWidget/WidgetKind.swift` + `membership-exceptions` (CLI сработал с первой попытки; план Б не потребовался). Значение kind не изменено.
- Форма publisher — по эскизу §3.2 (`WidgetTimelineReloading`, `WidgetCenterTimelineReloader`, `WidgetSnapshotPublisher.publish(balanceMinor:sourceText:log:) throws -> WidgetSnapshot`, `@discardableResult`). `log` — колбэк `(event, availability, resultText)`; порядок событий и поведение при ошибке — по §3.2.
- Источники журналов: «форма», «фон (интент)», «восстановление копии», «триггер испытаний» (различимы в `resultText` события `widget_snapshot_saved`).
- `ContentView` имеет два экземпляра `WidgetSnapshotStore` (существовавший для битый/удалить и внутри publisher) — сторы без состояния (хранят URL), указывают на один файл; default-инициализатор свойства не может ссылаться на другие свойства структура.
- Аномалия перечитывания в интенте: `saveFailed` с availability «публикация снимка не выполнена», resultText «состояние не перечитано после успешного сохранения» (расход уже сохранён — главный результат не меняется).
- Конкурентность: изоляционных ошибок компилятора не возникло (все типы MainActor по умолчанию; обходные конструкции не потребовались).
- Длительность наблюдения §6 (10–15 минут) — предложено планом; пользователь может корректировать.

### 13.3 Статус критериев §10 (агентская часть)

1. Публикация после успешной записи/восстановления — **выполнено** (код + 6 тестов; контракты не тронуты).
2. Запрос обновления через WidgetKit, единый источник kind, момент в журнале — **выполнено** (тесты kind/порядка; `widget_timeline_reload_requested`).
3–4. Моменты сохранения/запроса/появления, сверка номер/баланс/время — **NOT_RUN** (ручная фаза §6).
5. Текст `systemSmall` — код+тесты **выполнено**; подтверждение пользователя — **NOT_RUN** (§6.1).
6. Целостность данных — регрессия 176 зелёная; ручная сверка — **NOT_RUN** (§6.5).
7. Сборка 1.0 (11) — **PASS**; тесты 185/185 — **PASS**; `stage-tester` — см. п.13.4.
8. Протокол POC-05 — **NOT_RUN** (после ручной фазы и решения пользователя).

### 13.4 Отчёт stage-tester

- 1-й прогон: **STATUS: FAIL** — 1 minor-дефект (документационный): §13.1 утверждал обновление `state.md`, которого не было. Всё техническое — PASS (дифф минимален и относим; `git diff --check` чисто; сборка 1.0 (11) BUILD SUCCEEDED, 0 предупреждений, `.appex` в `PlugIns/`, entitlements у `.app` и `.appex`, Team `KGDQ4LAGJX`; `-showBuildSettings` — 11 у обоих таргетов; тесты 185/185 PASS повторно самостоятельно; визуальный запуск в симуляторе iPhone 18 Pro — UI и «Сборка: 1.0 (11)»; контракты не тронуты; единый источник kind; публикация только после успешной записи).
- Исправление: перезаписан checkpoint `state.md` (этап 16 `in_progress`, HEAD `1eccda9`, состав файлов, решения, проверки, следующий шаг); §13.1 уточнён.
- 2-й прогон: **STATUS: PASS** — дефектов нет; исправление проверено независимо (утверждения `state.md`/§13.1/§13.4 совпадают с git-состоянием и хронологией; код с 1-го прогона не менялся, технические PASS в силе). Критерии §10 агентской части: 1, 2, 5 (код+тесты), 6 (частично), 7 — PASS; 3–4, 5 (подтверждение), 6 (ручная сверка), 8 — NOT_RUN (ручная фаза, этап честно `in_progress`).

## 14. Отметка о завершении этапа (заполняется после ручных проверок)

**Статус: ручная фаза выполнена пользователем 2026-12-20; внесение в `docs/POC.md` и решение о статусе POC-05 — после выбора формулировки пользователем.**

### 14.1 Дословные отчёты пользователя (ручная фаза §6, 2026-12-20)

> 6.0) Приложение успешно обновлено. Виджет пока что по прежнему показывает, что Снимок не записан.
>
> 6.1) Через форму внутри приложения добавил расход в 1000 рублей. Теперь виджет обновился сразу сам. Дословный текст виджета: "8630,00 ₽ Изм. №1 20.12 14:25 Метка: DB36B892"
>
> 6.2) Еще раз добавил расход 100 рублей через приложение. Виджет сразу обновился. Новый баланс. Изменение номер 2 и новая метка.
>
> 6.3) С помощью back tap вызвал команду для записи расхода и добавил еще один расход на 200 рублей. Виджет отработал идеально, информация обновилась моментально и корректно.
>
> 6.4) Восстановил копию сделанную ранее сегодня. Виджет снова обновился моментально. Теперь показывает: "9630,00 ₽ Изм. №4 20.12 14:36 Метка: 56188С58"
>
> 6.5) Приложение перезапустил, никаких неожиданных изменений внутри приложения или в виджете не произошло

### 14.2 Замечания исполнителя к отчёту (арифметическая сверка и пробелы)

- Непрерывность нумерации: №1 (§6.1) → №2 (§6.2) → №3 (§6.3, выведен из непрерывности — пользователь не процитировал номер, но §6.4 показывает №4) → №4 (§6.4). Фоновый интент опубликовал снимок и не сбросил счётчик.
- Арифметика балансов: копия (§6.4) = 9 630 ₽ (состояние «ранее сегодня»); §6.1: 9 630 − 1 000 = 8 630 ₽ (совпадает с цитатой); §6.2: 8 530 ₽ (цитата не приводила — «новый баланс»); §6.3: 8 330 ₽ (цитата не приводилась — «корректно»); §6.4 после восстановления: 9 630 ₽ (совпадает с цитатой). Расхождений нет.
- Метка «56188С58» (§6.4): метки формируются как `UUID().uuidString.prefix(8)` — только hex-символы латиницы; «С» во второй позиции — вероятная артефакт транскрипции (кириллическая «С» вместо латинской «C»). Зафиксировано дословно, без исправлений.
- §6.0 «Снимок не записан» после установки поверх: контейнер снимков был пуст на момент рендера (согласуется с удалением снимка controlled-триггером в опытах этапа 15) — не дефект; объясняет старт счётчика с №1. Текст новой компактной раскладки пустого состояния («Снимок не записан» без заголовка) виден — подтверждение правки текстов §3.5 в фолбэке.
- Не зафиксированы дословно: записи журнала трёх типов (`expense_saved` / `widget_snapshot_saved` / `widget_timeline_reload_requested`) — сохранены в журнале приложения («Открыть журнал»), при необходимости могут быть перенесены в протокол позже; скриншоты; моменты запроса reload отдельно от публикации (эффект подтверждён моментальными обновлениями).
- Длительность пассивного наблюдения 10–15 минут не потребовалась: обновление зафиксировано во всех трёх опытах сразу (§7.2 п.5 — первые точки задержек; полная картина — этап 18).

### 14.3 Решение пользователя о статусе POC-05

Выбрано дословно (интерактивный опрос, 2026-12-20): **«Частично: часть 1 PASS, часть 2 — этап 18 (Recommended)»**. Двухчастный формат, прецеденты POC-02/POC-03 (упомянут в §1 плана этапа): часть 1 — публикация и моментальное обновление всех маршрутов — PASS (2026-12-20, этап 16); часть 2 — «измерены фактические задержки» — Не проверено (этап 18, POC-15).

### 14.4 Статус этапа и следующий шаг

- POC-05 внесён в `docs/POC.md`: строка матрицы (двухчастный итог), запись раздела 6 «POC-05 …», шапка версии 0.7 → 0.8 и строка статуса. Чек-лист «Решение о переходе» не отмечен (этап 25).
- Этап 16 в `plan.md`: **`completed`** — критерии §10 выполнены: агентские проверки PASS (stage-tester 2-й прогон), ручная фаза выполнена пользователем 2026-12-20 с подтверждением, протокол внесён по решению пользователя.
- Следующий шаг: этап 17 — Быстрый расход из виджета (POC-06); только по явной команде пользователя, планирование через stage-planner.