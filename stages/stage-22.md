# Этап 22 — Наблюдение за фоновым выполнением · POC-11, часть 2

## Краткое задание исполнителю

Отличить реальное выполнение BackgroundTasks на iPhone от догоняющего списания при открытии.
Два последовательных опыта: свернуть, затем с другим ID принудительно закрыть. После срока по каждому ID ровно один расход.
Реализация и техническая проверка v3 завершены; H0 записан, P1 подтверждён. Код и тесты не менять.
Первая точка: `stages/stage-22.md` → «Прогон 6», оставленный на симуляторе ID для U3.
Сначала поручить stage-tester дополнение v4: U3/U4 через ios-ui-tester и проверку доступности источников V0.
Прежнюю инструкцию H1 отозвать. H1–H3 не проводились; не выдавать владельцу полный ручной протокол.
Остались реальные условия двух окон, внешняя копия именно с телефона, автоматическая сверка V1–V3, D1/F1/D2.
Само истечение и последующая переустановка поверх — не этот этап.

## Стратегия выполнения

```yaml
implementation:
  code_changes: true
  documentation_changes: true
  write_tests: true
verification:
  build: required
  unit_tests: required
  ui_tests: required
  manual_testing: required
  physical_device: required
  code_review: required
```

**Решение владельца от 2026-12-25, v4.** Функциональность проверяет агент автоматически. От владельца — только минимальная визуальная проверка или точечное действие на физическом устройстве, недоступное на симуляторе. Не поручать ему анализ журнала, расчёты, перенос ID, повтор автотестов или непрерывное наблюдение. Ранее выданные указания для H1–H3 заменены разделом «Ручные испытания».

Флаги относятся ко всему этапу. Дополнение v4 не требует программирования. A01–A13 покрывают логику, U1–U4 — интеграцию на симуляторе. Для §2–3 этапа 22 нужны фактические данные iPhone: X в U1 — `BGTaskScheduler is not available on this platform.` Системный запуск, действие пользователя в переключателе приложений и пригодность копии именно с телефона симулятор не доказывает.

Граница автоматизации: `AGENTS.md` закрепляет iPhone за владельцем. Xcode MCP `DeviceInteractionStartSession` и `DeviceInteractionSynthesize` описаны для симулятора, DeviceHub в руководстве — резерв его системных действий. Они не дают права или подтверждённой возможности управлять физическим iPhone. Доступ `devicectl` к сведениям об установке в P1 не доказывает доступа к файлам. На телефоне автоматизировать только разрешённое чтение доказательств и их сверку, не запуск, жесты, установку или отладку.

### Карта чтения по ролям

#### stage-executor — продолжение v4 [recheck]

«Ревизия и владельцы», «Матрица ID» (дополнение v4), «Критерии приёмки», U3/U4, V0, «Ограничения». Передать техническое дополнение, затем перейти на маршрут manual. Маршруты реализации v1–v3 ниже не возобновлять.

- обязательно | `stages/stage-22.md` → «Прогон 6», «Опыт владельца H0», «Прогон 7» | границы доказанного, исходные данные разных устройств, срок P1.
- обязательно | `state.md` → `correction_cycles`, `evidence`; `plan.md` → этап 22 | прежний `next_action` и указания H1 устарели после решения владельца, уточнить при D2.

#### stage-executor — реализация и исправление v1–v3 [initial]

Первично — «Контракт реализации и тестов» целиком, «Реализация», «Ограничения». На текущем повторе вместо первичного маршрута — «Исправление» (цикл 2), U1/U2, «Ревизия и владельцы», «API и поведение» v3, A03/A14, R2/R3:

- обязательно | `FinancePOC/ContentView.swift` → `body`, `loadState`, `refreshState`, `runMissedEventCheck`, `scheduleTestEvent`, `mainScreen(store:)`, `TestEventSheetView` | запуск, активация, состояние листов, перечитывание журнала кнопкой.
- обязательно | `FinancePOC/BackgroundEventCoordinator.swift` → `checkForeground` | уже пишет G при событии без commit; не добавлять искусственную строку из UI.
- по условию | `FinancePOC/DiagnosticLogView.swift` → `entries`, `copyAll`; `FinancePOC/DiagnosticLog.swift` → `loadEntries`, `saveEntries` | отличить устаревшее отображение от отсутствия записи.

Первичный маршрут:

- обязательно | `FinancePOC/MissedEventProcessor.swift` → `Action`, `run`, `schedule`, `check` | A01–A10: единственная транзакция, `onCommit` уже снаружи lock.
- обязательно | `FinancePOC/AppStateStore.swift` → `hasConsistentTestEvent`, `AppStatePersisting`, `FileAppStateStore.withLock` | один необязательный слот, проверка текущего ID, неблокирующий lock; схему не менять.
- обязательно | `FinancePOC/ContentView.swift` → `persisting`, `loadState`, `refreshState`, `runMissedEventCheck`, `scheduleTestEvent`, `publishWidgetSnapshot`, `.task`/`scenePhase`, `TestEventSheetView`, `TestEventDiagnostic`, `DiagnosticEntryAppender` | R1–R3, U1–U2; текущие эффекты и обновление экрана.
- обязательно | `FinancePOC/AppDelegate.swift` → `application(_:didFinishLaunchingWithOptions:)` | R1: место регистрации, делегат уже подключён через `FinancePOC/MyApp.swift` → `@UIApplicationDelegateAdaptor`.
- обязательно | `FinancePOC/DiagnosticLog.swift` → `DiagnosticEntry`, `DiagnosticLogPersisting`, `DiagnosticLaunchSourceDetector` | R2: `.icon` по умолчанию не доказывает источник.
- обязательно | `FinancePOC/WidgetSnapshotPublisher.swift` → `publish` и `FinancePOC/ExpenseStore.swift` → `init(snapshot:)`, `balanceMinor` | R3: готовая публикация по сохранённому снимку.
- обязательно | `FinancePOC.xcodeproj/project.xcproj` → `files`, `targets` приложения и расширения | B1–B2, включение и версии.
- новый файл | `FinancePOC/BackgroundEventCoordinator.swift` → `BackgroundEventCoordinator`, `BackgroundEventRun` | API ниже; системную обвязку оставить в цели приложения.
- новый файл | `FinancePOC-Info.plist` → два массива R1 | вход для генерации plist вне папок ресурсов.
- по условию | `FinancePOC/DiagnosticLogView.swift` → `entries` | если журнал не отражает новые записи; Apple BackgroundTasks → `BGTaskScheduler`, `BGAppRefreshTaskRequest`, `BGTask.expirationHandler` при уточнении SDK/изоляции.

#### stage-executor — ручной протокол, безопасность и оформление [manual]

«Ручные испытания», «Оформление и завершение», «Ограничения», результаты V0, U3/U4, H0/P1 и последнего завершённого окна. Сначала граница участия и безопасность, затем только ближайшее необходимое действие.

- обязательно | `docs/SAFE_UPDATE.md` → §§1, 4 | сохранность копии и стоп-правила; новая установка не планируется.
- обязательно | `plan.md` → «Как выполнять план», этапы 22 и граница 23; `docs/POC.md` → §§4–6, POC-11 | D1, не закрывать POC-02.
- обязательно | `project-context.md` → «Приложение и навигация», «Расходы и хранение», «Сборка и проверки»; `state.md` → точка продолжения | D1–D2.
- по условию | `FinancePOC/Backup.swift` → `BackupFile`; `FinancePOC/ContentView.swift` → `startBackupExport` | H3: экспорт перечитывает диск, журнал хранится отдельно.

#### stage-test-writer — реализация и исправление v1–v3 [initial,recheck]

Для v4 поручений нет. Дальнейший маршрут исторический.

Первично — «Контракт реализации и тестов»: A01–A10; A11–A12 уже существуют. На текущем повторе вместо первичного маршрута — «Ревизия и владельцы», «API и поведение» v3, A03, по решению S22-04 также A14, «Исправление» (цикл 2).

- обязательно | `FinancePOCTests/BackgroundEventTests.swift` → `failedScheduleDoesNotSubmit`, `experimentEntries`, `eEvent`; `FinancePOC/BackgroundEventCoordinator.swift` → `schedule` (внешний catch); `FinancePOC/AppStateStore.swift` → `AppStateStoreError` | сопоставить выражение сбоя с фактической строкой E.
- по условию | `FinancePOCTests/BackgroundEventTests.swift` → `makePendingSnapshot`, `makeEnvironment`, `checkCommonKnownEvent`; `FinancePOC/BackgroundEventCoordinator.swift` → `checkForeground` | только A14, не ждать реализации нового типа.

Первичный маршрут:

- обязательно | `FinancePOCTests/MissedEventTests.swift` → `makeBaseSnapshot`, `schedulesOnlyOnce`, `failedWriteCanRetry`, `RecordingStore` | образец Swift Testing; private-фикстуры недоступны из другого файла.
- обязательно | `FinancePOC/MissedEventProcessor.swift` → `run`, `check`; `FinancePOC/AppStateStore.swift` → `AppStateSnapshot`, `TestExpenseEvent`, `AppStatePersisting`, `AppStateStoreError` | форматы и ошибки.
- обязательно | `FinancePOC/DiagnosticLog.swift` → `DiagnosticEntry`, `FileDiagnosticLogStore`; `FinancePOC/ExpenseStore.swift` → `balanceMinor` | реальные изолированные логи и сверка баланса.
- по условию | `FinancePOCTests/WidgetSnapshotPublisherTests.swift` → `WidgetSnapshotPublisherTests` | граница A12, не дублировать тесты WidgetKit.
- новый файл | `FinancePOCTests/BackgroundEventTests.swift` → `BackgroundEventTests` | все новые методы матрицы.

#### stage-tester — дополнение v4 [recheck]

«Ревизия и владельцы», матрица v4, «Критерии приёмки», U3/U4, V0, «Ограничения». Прогоны 4, 6, 7 и H0 — по ссылкам матрицы. Не повторять цикл 2.

- обязательно | `stages/stage-22.md` → «Прогон 6» | прежние B1, UI-артефакты и точный ID, передать U3/U4 только ios-ui-tester.
- обязательно | `FinancePOC/FinancePOC.entitlements` → App Group; `FinancePOC.xcodeproj/project.xcproj` → `PRODUCT_BUNDLE_IDENTIFIER`, `CURRENT_PROJECT_VERSION` | не спутать приложение, расширение и источники V0.
- обязательно | `FinancePOC/DiagnosticLog.swift` → `FileDiagnosticLogStore`; `FinancePOC/AppStateStore.swift` → `FileAppStateStore` | допустимые отдельные файлы и лимит журнала.
- по условию | `scripts/ios.py` → `parse`, `xcode`; `FinancePOC.xcodeproj/xcshareddata/xcschemes/FinancePOC.xcscheme` → `BuildAction` | если нужен новый B1; не переустанавливать на iPhone.

#### stage-tester — техническая проверка v1–v3 [initial]

Контракт, «Реализация», B1–B2, T1, R1–R3, U1–U2; «Исправление» на повторе. Для уточнения на готовой v2 — только цикл 2, U1/U2, доказательства B1, A03 и U2 прогона 2. Для итогового повтора v3 сверить обе части с прогоном 2, включая новые методы.

- обязательно | `scripts/ios.py` → `parse`, `xcode`, `report`; `FinancePOC.xcodeproj/xcshareddata/xcschemes/FinancePOC.xcscheme` → `BuildAction`, `TestAction` | окружение, выбор симуляторов, запуск и доказательства T1.
- обязательно | `FinancePOC.xcodeproj/project.xcproj` → настройки целей, `FinancePOC/FinancePOC.entitlements` и `FinancePOCWidget/FinancePOCWidget.entitlements` → App Groups | сверка B с фактическими продуктами.
- обязательно | `FinancePOC/MyApp.swift` → `appDelegate`; `FinancePOC/AppDelegate.swift` → запуск; `FinancePOC/ContentView.swift` → жизненный цикл, назначение, журнал | независимо проследить R1–R3 от UI и системы.
- обязательно | `FinancePOC/MissedEventProcessor.swift` → `run`; `FinancePOC/AppStateStore.swift` → `withLock`, `hasConsistentTestEvent`; `FinancePOC/WidgetSnapshotPublisher.swift` → `publish` | побочные эффекты и реальный адаптер.
- обязательно | `FinancePOC/AppDelegate.swift` → `registerMissedEventTask`, `makeMissedEventCoordinator`, `submitMissedEvent`; `FinancePOC/BackgroundEventCoordinator.swift` → `schedule`, `checkForeground`; `FinancePOCTests/BackgroundEventTests.swift` → `BackgroundEventTests` | повтор R1, A04/A13 и фактическое покрытие координатора.
- по условию | `FinancePOC/ContentView.swift` → `MissedEventActivationGate`, `loadState`, `body`, `refreshState`; `FinancePOCTests/BackgroundEventTests.swift` → `activationChecksOncePerForeground` | при исправлении доставки сверить A14 и R2 с реальным подключением.
- обязательно | `FinancePOCTests/MissedEventTests.swift` → A11; `FinancePOCTests/WidgetSnapshotPublisherTests.swift` → A12 | регрессии, сверка с новыми тестами и результатами.

#### stage-tester — ручная и итоговая сверка [manual]

«Ревизия и владельцы», H0–H3, V0–V3, P1, D1, F1, «Ограничения», журнал по evidence. Сквозная сверка по данным, не управление UI.

- обязательно | `docs/SAFE_UPDATE.md` → §§1–4; `plan.md` → этап 22; `docs/POC.md` → §§4–6 | сопоставить доказательства владельца, протокол и вывод.
- обязательно | `FinancePOC/Backup.swift` → `BackupFile`, `BackupFolderWriter`; `FinancePOC/AppStateStore.swift` → `hasConsistentTestEvent`; `FinancePOC/ExpenseStore.swift` → `balanceMinor` | контрольный снимок V3.
- обязательно | `FinancePOC/BackgroundEventCoordinator.swift` → `schedule`, `checkForeground`, `BackgroundEventRun.perform`, `expire`; `FinancePOC/DiagnosticLog.swift` → `DiagnosticEntry`, `FileDiagnosticLogStore` | V1/V2: источник, время, последовательность, связь runID с B/F, предел полноты.
- по условию | `FinancePOC.xcodeproj/project.xcproj` → версии и подпись | P1: сверить конкретный установленный продукт при смене артефакта, не выводить срок из номера.

#### ios-ui-tester — UI [initial,recheck]

«UI на симуляторе» по передаче stage-tester. В v4 — U3/U4, ID и доказательства U1 прогона 6 передаёт проверяющий. Для нового ID использовать только необходимые шаги U1.

- обязательно | `.opencode/guides/ios-simulator.md` → целиком | DeviceInteraction, системные действия, сохранение артефактов и завершение на симуляторе.
- обязательно | `FinancePOC/ContentView.swift` → `startBackupExport`, `mainScreen(store:)`; `FinancePOC/Backup.swift` → `BackupFile`, `BackupFileNameFormatter` | U4: выбор отдельной папки, итоговый файл и проверка снимка.
- по условию | `FinancePOC/ContentView.swift` → `mainScreen(store:)`, `TestEventSheetView`; `FinancePOC/DiagnosticLogView.swift` → «Копировать» | идентификация элементов/чтение длинных строк.

## Контракт реализации и тестов

### Ревизия и владельцы

`stage-22-v4`, `parallel`: меняются стратегия, сценарии и распределение проверки, не API или файлы реализации. `stage-tester` поручает U3 → U4 своему `ios-ui-tester`, параллельно выполняет V0 без взаимодействия с UI. `stage-executor` координирует только недоступные агенту действия, ведёт журнал и D1/D2. `stage-test-writer` не вызывать. Циклы 2/2; S22-01–S22-04 закрыты, A14 и его тип не создавались. Дальнейшие технические сверки без правок не дают нового цикла.

История реализации: `stage-22-v3`, `parallel`: после уточнения U2 по циклу 2 передать автору A03 и, при исправлении доставки, A14 одновременно с работой исполнителя. От `stage-22-v1` и `stage-22-v2` сохранены API координатора, адаптер A13 и ожидания A01–A13. Новое — протокол U2 и условный обработчик A14. При доказанном дефекте только процедуры UI не создавать невостребованный тип и тест.

- `stage-executor`: `FinancePOC/MissedEventProcessor.swift`, `FinancePOC/BackgroundEventCoordinator.swift`, `FinancePOC/AppDelegate.swift`, `FinancePOC/ContentView.swift`, `FinancePOC-Info.plist`, `FinancePOC.xcodeproj/project.xcproj`; оформление D1–D2.
- `stage-test-writer`: только `FinancePOCTests/BackgroundEventTests.swift`. После реализации обеих частей сверить отчёт по ID и передать stage-tester.

В цикле 2 из файлов приложения разрешён только `FinancePOC/ContentView.swift` по S22-04; у автора только указанная проверка в A03 и условно новый метод A14. Не трогать остальные методы, фикстуры, Xcode, plist и версии.

### API и поведение

Модуль `FinancePOC`, internal, `@MainActor`, синхронно, без `mutating`/`async`; `throws` только где указано. `FinancePOCTests`: `import Foundation`, `import Testing`, `@testable import FinancePOC`, `@MainActor struct BackgroundEventTests`, методы `@Test func имя() throws`. Debug допускает testability, тестовый host — приложение.

**v3, только при исправлении доставки S22-04.** `FinancePOC/ContentView.swift` → новый internal `@MainActor struct MissedEventActivationGate`, `init()`, `mutating func takeCheck(isActive: Bool, storeReady: Bool) -> Bool` (единственное исключение для `mutating`, синхронно, без `throws`). Один экземпляр в `@State` корневого `ContentView`, изначально проверка не взята. При `!isActive` сбросить отметку независимо от store и вернуть false. Активный без store — false без изменения отметки. Активный с готовым store — true лишь один раз до сброса, отметить до вызова проверки. Не повторять внутри той же активации даже при ошибке. Тип не читает UIKit, часы или диск.

Подключение v3: у корня вне листов через `.onReceive` и `NotificationCenter.default.publisher` принимать `UIApplication.willResignActiveNotification` для сброса и `UIApplication.didBecomeActiveNotification` для активации (явные импорты UIKit и Combine). Оставить `.onChange` активной сцены как второй сигнал; оба входа активации используют один gate, не два `refreshState`. При `.active` из SwiftUI сверять `UIApplication.shared.applicationState == .active`, запоздалый неактивный `scenePhase` не должен повторно открывать gate. После загрузки в `.task` использовать тот же gate с фактической активностью приложения и `store != nil`: при готовности уже в активном приложении источник «запуск», при последующем входе — «активация». При фоновом старте до активации проверок нет. Только true ведёт в существующий `runMissedEventCheck` с обновлением журнала и модели. Не менять передачу фаз роутеру, `.task(id: scenePhase)`, листы и их закрытие, не подменять активацию открытием журнала.

`FinancePOC/MissedEventProcessor.swift` → существующий `enum MissedEventProcessor`, `static func run(_ action: Action, now: Date, persisting: any AppStatePersisting, onCommit: (AppStateSnapshot) -> Void) throws -> AppStateSnapshot`. В `enum Action` сохранить `.schedule` (прежнее поведение) и `.check`, добавить `case scheduleNext(id: UUID)`. Новый путь для обоих опытов: при пустом слоте или после обработки заменить только `testEvent`, не удаляя прежние расходы; при ожидающем, даже просроченном, вернуть диск без изменений. Коллизия с расходом при допустимом назначении — `AppStateStoreError.invalidData`. Общие сумма и срок A01, общий `check` без второй реализации списания.

`FinancePOC/AppDelegate.swift` → существующий `final class AppDelegate`, новый internal метод `@MainActor static func submitMissedEvent(dueAt: Date, registered: Bool, submit: (BGAppRefreshTaskRequest) throws -> Void) throws -> Void`. Вызывать из `submit` фабрики `makeMissedEventCoordinator(publishSource:)` с текущим флагом и передачей запроса в `BGTaskScheduler.shared.submit`. В `registerMissedEventTask()` присвоить результат единственной регистрации полю `@MainActor private static var missedEventTaskRegistered: Bool = false`. Читать поле **при вызове** замыкания, не при создании координатора. Не менять результат запуска приложения.

В методе до создания запроса проверить `registered`: при false бросить `MissedEventRequestError.registrationFailed` (новый вложенный `private enum MissedEventRequestError: Error` с единственным `case registrationFailed`, диагностический маркер `registrationFailed`). Не имитировать системный код ошибки и не использовать ошибку хранилища. При true создать запрос по R1, один раз передать в `submit`, не поглощать и не заменять его ошибку. Для A13 добавить `import BackgroundTasks`: подставлять Bool и синхронное замыкание вместо системной отправки, проверять сам запрос; не менять статическое состояние приложения, не вызывать системную регистрацию, общий планировщик или фабрику с реальными хранилищами.

`FinancePOC/BackgroundEventCoordinator.swift` → объявления v1 (сигнатуры, не тела):

```swift
@MainActor final class BackgroundEventCoordinator
init(persisting: any AppStatePersisting, diagnostics: any DiagnosticLogPersisting, submit: @escaping (Date) throws -> Void, cancel: @escaping () -> Void, publish: @escaping (AppStateSnapshot) -> Void)
func schedule(id: UUID, now: Date) throws -> AppStateSnapshot
func checkForeground(now: Date, sourceText: String) throws -> AppStateSnapshot
func startBackground(runID: UUID, complete: @escaping (Bool) -> Void) -> BackgroundEventRun

@MainActor final class BackgroundEventRun
func perform(now: Date) -> Void
func expire() -> Void
```

`BackgroundEventRun` получать только через `startBackground`. Все зависимости вызываются на MainActor. Новые тесты используют собственные фиксированные UUID, целочисленные секунды UTC и долю для проверки округления, реальный `FileDiagnosticLogStore(directoryURL:)` в отдельном временном каталоге, `FileAppStateStore(directoryURL:)` и/или локальный spy `AppStatePersisting` (`func withLock<T>(_ body: () throws -> T) throws -> T`, `func loadSnapshot() -> AppStateLoadResult`, `func saveSnapshot(_ snapshot: AppStateSnapshot) throws`). Записывать порядок, аргументы, снимок и журнал в момент эффектов. Замыкания вместо системы/виджета, без ожидания часов, BGTask и общего контейнера.

Имена в матрице обозначают реальные `DiagnosticEntry.event`: S = `test_event_scheduled`, Q = `bg_request_submitted`, X = `bg_request_failed`, B = `bg_task_started`, F = `bg_task_finished`, P = `test_event_processed`, E = `test_event_failed`, G = `test_event_foreground_check`. Успех submit — только Q, отказ — только X. S/Q/X/P/G с известным событием содержат `experimentId = id.uuidString`, срок и источник; P также сумму и время обработки. G — при успешном чтении события без нового списания, источник «запуск» или «активация». В B/F и фоновых P/E указать `runID.uuidString` в `resultText`, в F — один из `processed`, `unchanged`, `failed`, `expired`, при известном событии его ID в `experimentId`. Фоновый источник «фон», `source: .unknown`, не `.icon`. Ошибки X/E содержат причину. Порядок ниже относится к записям опыта, не к служебным строкам виджета.

### Матрица ID

Дополнение v4 к матрице Swift Testing. Для интеграционных ID вместо метода — источник доказательства. Состояние на входе не является прогнозом.

| ID | `plan.md` | Вход, реальный путь и граница проверки | Доказательство / ответственный за проверку |
|---|---|---|---|
| B1/B2, T1, R1–R3, A01–A13 | §1, П | без изменения исходников и настроек | прогоны 4 и 6, актуальность подтверждена в 7 / stage-tester |
| U1/U2 | §1 | назначение, возвраты до D на симуляторе | прогон 6 / ios-ui-tester |
| H0, P1 | §3 | установка и сохранность исходных данных; фактический профиль | «Опыт владельца H0» / владелец; «Прогон 7» / stage-tester |
| U3, U4 | §1–3, П | после D: `checkForeground` → повтор → `startBackupExport` на симуляторе | новые UI, журнал, снимок и экспорт / ios-ui-tester |
| V0 | §2–3 | доступность источников без управления телефоном | перечень доступных доказательств и пробелов / stage-tester |
| H1 → V1, H2 → V2 | §2, П | две разные ситуации на iPhone; `schedule` → `BackgroundEventRun` при доставке либо `checkForeground` | действие H / владелец; анализ окна V / stage-tester |
| H3 → V3 | §3, П | реальная внешняя копия `BackupFile` после двух окон | выбор папки H / владелец; проверка и контрольный набор V / stage-tester |

U3/U4, V0–V3 и H1–H3 на входе **NOT_RUN**. A14 неприменим по решению прогона 3, не пропущенный тест. Ни один U не заменяет H. Исходная матрица реализации:

§1–3 — пункты этапа 22 в `plan.md`, П — его проверка. В колонке тестов N = новый `FinancePOCTests/BackgroundEventTests.swift` / `BackgroundEventTests`; M = существующий `FinancePOCTests/MissedEventTests.swift` / `MissedEventTests`; W = существующий `FinancePOCTests/WidgetSnapshotPublisherTests.swift` / `WidgetSnapshotPublisherTests`. `c` — `BackgroundEventCoordinator`, `r` — `BackgroundEventRun`. Успешная запись: lock → load → один save → unlock → эффекты; без изменений нет save/commit. Проверять также отсутствие лишних вызовов и строк.

| ID | критерий plan.md | реальный символ | состояние и вход | вызов | результат, ошибка и эффекты | тестовый файл и тип.метод |
|---|---|---|---|---|---|---|
| A01 | §1–2 | `c.schedule`, `run(.scheduleNext(id:))` | нет события, A, t с долей секунды | `schedule(id:now:)` | pending A, D=floor(t)+180 с, 1234 коп., расходы/баланс прежние; S → submit(D) один → Q, без publish/cancel | N.schedulesAfterCommit |
| A02 | §2, П | `c.schedule` | обработанный …0021 и его расход; A, затем B | назначить A, повторить с B до и после D без check | старый расход цел, только первое назначение по A01; оба повтора вернули A и исходный D без эффектов | N.replacesOnlyProcessedSlot |
| A03 | §1–2 | `c.schedule` | отдельно занятый ID при свободном слоте, сбой save | назначить | `invalidData` / исходная ошибка наружу, диск прежний, один E на отказ с соответствующей причиной, без S/Q/X, submit, cancel и publish | N.failedScheduleDoesNotSubmit (правка v3 по S22-03) |
| A04 | §1, П | `c.schedule`, `c.checkForeground` | submit бросает ошибку, A | назначить, открыть в D («запуск»), активировать повторно | S → submit → X; назначение возвращает pending без throw; P → publish → cancel по одному, повтор G; один расход, нет Q/B/F | N.rejectionKeepsCatchUp |
| A05 | §1, П | `c.startBackground`, `r.perform`, `c.checkForeground` | A ожидает, R | старт R, perform в D, затем активация | B → транзакция → P(фон) → publish сохранённого снимка → F(processed) → complete(true), затем G без cancel/повторных эффектов; createdAt=D, processedAt=D, баланс −1234 | N.backgroundWinsOnce |
| A06 | §1–2, П | `c.checkForeground`, `r.perform` | A ожидает | запуск после D с дробью, поздний старт R и perform, активация | один P(запуск), publish и cancel после сохранения; processedAt=floor(now), createdAt=D; B → F(unchanged) → true; G; нет второго расхода/публикации | N.foregroundWinsLateDelivery |
| A07 | §1, П | `r.perform` | отдельно пустой слот, B до его срока при позднем callback | старт и perform | B-лог → F(unchanged) → true; состояние цело, нет P, submit, cancel, publish и досрочного расхода | N.earlyOrEmptyDoesNothing |
| A08 | §1, П | `c.startBackground`, `r.expire`, `r.perform` | A в срок; два независимых запуска | expire дважды до perform, затем perform; другой run: perform дважды, затем expire | первый B → F(expired) → false один раз, без чтения/записи состояния; второй только A05 до активации, одна completion, поздние вызовы инертны | N.expirationHasSingleWinner |
| A09 | §1, П | `r.perform`, `c.checkForeground` | отдельно busy и сбой записи в D | старт и perform, устранить ошибку, активация | B → E → F(failed) → false один раз, нет P/publish/cancel, pending цел; повтор через foreground успешно как A06, источник «активация» | N.failedRunCanCatchUp |
| A10 | §2–3, П | `c.schedule`, `r.perform`, `c.checkForeground` | временный файл, исходные расходы, A ≠ B | A фон, B назначить после A и догнать при открытии, перечитать новым store | разные S/Q по одному на ID, submit по каждому D, два P и publish, один cancel для B; оба расхода по одному с исходными сроками, −2468, слот B обработан, метка и остальные записи целы | N.twoExperimentsSurviveReload |
| A11 | §1, П | `MissedEventProcessor.run` | исходный ID, срок, повтор, копия | прежние schedule/check и восстановление | сохранены запрет повтора старого действия, граница D, отсутствие дубля после восстановления | M.schedulesOnlyOnce, M.atDeadline, M.lateLaunchAndReactivation, M.restoredProcessedEventStaysProcessed |
| A12 | §1 | `WidgetSnapshotPublisher.publish` | доступный / недоступный контейнер | `publish(balanceMinor:sourceText:log:)` | снимок до reload обоих видов, при ошибке лог без reload | W.publishWritesSnapshotBeforeReloadRequest, W.publishRequestsReloadForBothWidgets, W.publishWithUnavailableContainerLogsFailureWithoutReload |
| A13 | §1, П, R1 | `AppDelegate.submitMissedEvent(dueAt:registered:submit:)` внутри `c.schedule` | три независимых пустых слота по A01: false + успешный spy; true + успешный spy; true + spy бросает ошибку с уникальным маркером | по одному `schedule(id:now:)` через реальный метод, без guard в тесте | всегда один commit, pending на диске и в результате без throw, без cancel/publish; false: S → X с `registrationFailed`, **0** вызовов spy, нет Q; true: после S ровно один запрос с identifier R1 и D, затем только Q при успехе либо только X с исходным маркером при ошибке | N.registrationControlsSubmission (новый v2) |
| A14 | §1, П, U2 | `MissedEventActivationGate.takeCheck(isActive:storeReady:)`, `c.checkForeground` | pending A до D, две последовательности на свежих gate; пары (active,ready) | (0,1) → (1,1) → (1,1) → (0,0) → (1,1) → (1,1); отдельно (1,0) → (1,1) → (1,1). Только при true вызвать `checkForeground` до D | решения 0,1,0,0,1,0 и 0,1,0; в первой серии по одной G «активация» на каждый вход, во второй одна G «запуск» после загрузки; по одному чтению на true, прежний снимок, без save/P/submit/publish/cancel. Доставка системных сигналов — U2 и R2 | N.activationChecksOncePerForeground (новый v3 только при исправлении доставки) |

## Реализация

1. A01–A03, A11: расширить существующую ветку назначения под тем же lock. Идентификатор генерирует UI один раз на явное действие (`UUID()`), а не при чтении, повторной активации или старте задачи. В `TestEventSheetView` разрешить новое назначение при обработанном слоте, не скрывая его сведений до действия. Ожидающее событие не вытеснять.
2. A04–A10: координатор вызывает `run` на диске, не на копии из UI. S и постановка только из факта commit; исключение планировщика не превращать в ошибку записи. При ошибке foreground — E и проброс в текущий UI ошибки. Вынести эффекты списания из прежнего обработчика, не продублировать. Вызов `cancel` отменяет только ещё ожидающий запрос данного механизма после догоняющего commit, не активную работу и не чужие задачи.
3. R1–R2: подключить системные замыкания и однократное завершение, не захватывать `ContentView` для фонового старта. У каждого callback отдельный run; B при входе, установить expiration до запуска работы, сериализовать переходы на MainActor, перед завершением зафиксировать терминальное состояние. Не прерывать атомарную запись наполовину; разорвать удержание task/handler после завершения. Не инициировать фоновое выполнение вручную.
4. R2–R3: на холодном старте сцены в фоне не выдавать `.task` за открытие пользователем. Если UI ещё не активен, отложить foreground-проверку до `.active`, не потерять проверку при обратном порядке загрузки и активации. Обновлять `ExpenseStore` из возвращённого снимка и перечитывать журнал после действий/возврата, включая уже обработанный фон. Не менять миграцию, маршрутизацию и независимые эффекты запуска.
5. B1–B2: в приложении сохранить `GENERATE_INFOPLIST_FILE=YES`, указать `INFOPLIST_FILE` на входной plist из карты, не копировать его в ресурсы. `CURRENT_PROJECT_VERSION` 21 → 22 у приложения и виджета. Папки приложения и тестов уже включаются в свои цели; фон не добавлять в исключения для виджета.

## Критерии приёмки

Все ID обязательны в применимой ветви. Для v4 использовать входную матрицу: не повторять доказанное из-за смены протокола. `stage-tester` сверяет актуальность по изменениям после прогона 7, привязке продуктов и журналу. При изменении кода или конфигурации пересмотреть зависимые B/T/R/U; при потере привязки B1 восстановить продукт для U, при смене установки на телефоне пересверить H0/P1. Не заменять прежнее доказательство фактом существования одноимённой сборки.

Сборки, ревью и T1 независимы; U после B1 параллельно с T1 только на отдельном симуляторе. Сейчас U3 → U4 и V0 независимы. Не начинать H1 до успешного технического дополнения, готовности источников и согласования границы участия. Не расходовать окно подписи на повтор уже выполненных шагов. Не путать отсутствие разрешения на чтение с дефектом приложения.

### Сборка и автотесты

- **B1 — stage-tester.** Схема `FinancePOC`, Debug, Swift 5, default MainActor; приложение и виджет iOS 27.0, проект для наследующей тестовой цели 27.3. Выбрать совместимый доступный runtime. `python3 scripts/ios.py build --sim <UUID>`; зафиксировать Xcode, destination, exit, путь к `.app` со встроенной `.appex`, версии 1.0 (22), итоговые plist по R1, сохранность сгенерированных ключей сцены и Face ID.
- **B2 — stage-tester.** `python3 scripts/ios.py build --device`; те же проверки продукта, действительная подпись обоих, согласованные Team, Bundle ID, App Group, CreationDate/ExpirationDate фактических embedded-профилей с часовым поясом. Передать ссылку на артефакт для установки владельцем без установки агентом; не публиковать профиль или идентификаторы устройств. Не переносить дату автоматически в P1.
- **T1 — stage-tester.** `python3 scripts/ios.py test --sim <UUID>` полностью; `python3 scripts/ios.py summary <Tests.xcresult> --require BackgroundEventTests/schedulesAfterCommit …` с отдельным `--require Suite/Method` для каждого метода A01–A13 (18 методов, развернуть сокращения), при A14 дополнительно `--require BackgroundEventTests/activationChecksOncePerForeground` (19-й). Привязать к ревизии exit, путь, counts, `cases.tsv`, фактический Passed всех методов и вариантов; пропуск не доказательство.

### Ревью

- **R1 — stage-tester.** По исходникам, итоговым plist B1/B2 и пути вызова подтвердить один `BGTaskScheduler.shared.register` до возврата из `didFinishLaunching`, только приложение: `UIBackgroundModes = [fetch]`, `BGTaskSchedulerPermittedIdentifiers = [com.sergeyluzhinpersonalteam.FinancePOC.missed-event]`. Ровно тот же identifier у регистрации, `BGAppRefreshTaskRequest` с `earliestBeginDate = D`, адресной отмены. Отказ регистрации не игнорируется: при назначении путь X без ложного Q. Проследить действительный Bool от `register` до вызова проверенного A13 метода, включая момент чтения и отсутствие обходной отправки: A13 не проверяет подключение к singleton. Не регистрировать в каждом View, не переподавать автоматически.
- **R2 — stage-tester.** Пройти по коду настоящего callback до `setTaskCompleted(success:)` и ветки истечения, сверить A04–A09 с тестами. B не из submit/активации; один F и один completion даже при ошибке/expiration, безопасная изоляция. Фоновый cold launch не вызывает выдаваемый за открытие foreground commit. Указать места, подтверждающие порядок, обработку поздних вызовов и отсутствие второго источника списания.
  При A14 проследить оба порядка загрузки и активации, возврат без изменения `scenePhase`, повторные сигналы, сброс и поздний сигнал. Проверить, что реальный UI использует решения gate, а не только тест, нет лишней G вслед за P в той же активации и не затронуты независимые эффекты запуска.
- **R3 — stage-tester.** Сверить diff обеих частей с A01–A13, независимость фикстур и различающие ожидания; цепочку от слота до UI, копии и журнала. Общий App Group для состояния, Documents для диагностик. По одному вызову `publish` с новым балансом только на P; A12 применён к реальному адаптеру, сбой виджета не откатывает расход. Не считать отдельный reload клавиатуры при запуске публикацией. Подтвердить сохранение расходов прошлых опытов, отсутствие изменений формата и лишних правок.

### UI на симуляторе

**ios-ui-tester**, только по поручению stage-tester, подтверждённый B1 и выделенный симулятор. Для нового назначения нужен свободный или обработанный слот, для продолжения U3 — свой подтверждённый ID. Проверить данные до запуска, не очищать и не обрабатывать чужой pending. Передать сборку, условия, время, кадры/AX, снимки данных и строки журнала по ID. Не ждать реального BG-старта и не симулировать его.

- **U1.** Снять исходные баланс, список и состояние. Панель → «Тестовое событие» → «Запланировать через 3 минуты» один раз. Видны «Ожидание», полный новый UUID, 12,34 ₽, срок до секунд, повтор недоступен. Закрыть лист → «Открыть журнал»: по ID одна `test_event_scheduled`, затем одна `bg_request_submitted` или `bg_request_failed` с причиной (сохранить дословно), не ложный старт. Нет расхода, баланс прежний.
- **U2.** До D на том же ID выполнить два отдельных возврата. Сначала закрыть журнал и все листы, зафиксировать главный экран. Нажать Home, подтвердить домашний экран, вернуться **иконкой в тот же процесс**, без terminate, повторной установки или команды перезапуска. Снять состояние и заново открыть журнал, зафиксировать прирост от U1. Закрыть журнал, открыть «Тестовое событие», второй раз выполнить Home → возврат с этим листом открытым. Снять лист, закрыть его, снова открыть журнал с диска.
- **Доказательство U2.** Для каждого возврата зафиксировать время и экран до/на Home/после, способ возврата, отсутствие нового `app_launch`, непрерывные строки от S до свежего конца журнала (при необходимости «Копировать все», не только видимые строки). При одной реальной активации ровно одна новая G `test_event_foreground_check` с тем же ID, сроком и «источник активация»; без второго назначения, P/E, расхода или изменения баланса. Сверить ожидание и недоступность повтора. Не засчитывать G от запуска или старого опыта. Если G отсутствует, приложить фактический хвост, сообщения об ошибке и состояние после повторного открытия журнала без новой активации. Новый процесс, неподтверждённый Home или выход за D — не доказательство сбоя активации; восстановить условия на пригодном опыте без изменения часов. Отказ планировщика на симуляторе по U1 сам по себе не объясняет отсутствие G.

- **U3 — догоняющая обработка и повтор после D.** На симуляторе прогона 6 до открытия сопоставить S/X, ID, D, снимок App Group и последнюю запись журнала с тем прогоном. Если прежний pending сохранился и D прошёл — открыть приложение. Если он уже обработан, принять только при непрерывных доказательствах перехода; иначе на безопасном свободном слоте провести U1 с новым ID, уйти на Home до D, продолжить после D при следующем доступном обращении без подмены времени, правки файлов или активного ожидания. При утрате среды использовать выделенный чистый симулятор с B1, а не изменять неизвестные данные.
- **Приёмка U3.** После входа сверить UI, журнал и диск: одно P «запуск» либо «активация», обработано не раньше D, один расход 1234 коп. с этим ID и `createdAt = D`, прирост числа на один, баланс −1234 коп., старая история и метка целы, публикация по R3. Для неизменной базы прогона 6 ожидаются 11 расходов и 7 216,82 ₽. Проверить возможность следующего назначения без нажатия. Холодный перезапуск с подтверждённым новым процессом и `app_launch` → G, нет нового S/P, расхода или повторной публикации по событию. Это проверка fallback, не опыт H2.
- **U4 — экспорт после U3.** На этом же симуляторе штатно выбрать «Экспорт копии в „Файлы“» и отдельную доступную тестовую папку вне контейнера FinancePOC. Не перезаписывать существующее. Ожидать один алерт успеха и один `backup_saved` с именем, доступный новый файл с `formatVersion = 1`, `exportedAt` и `snapshot`, равным диску U3, без изменения исходного снимка. Сопоставить файл и журнал автоматически, сохранить ссылку на артефакт без импорта. При отмене/ошибке нет подтверждённого сохранения; указать конкретный сбой или недостающее доказательство, не отправлять владельца проверять симулятор.

### Ручные испытания

**V0 — stage-tester, до первого назначения.** Сопоставить H0 и прогон 7 с текущей установкой, сроком и доступной версией iOS. Определить, можно ли без запуска приложения и отладчика получить отдельные файлы FinancePOC для автоматической обработки. Только при подтверждённом разрешении владельца на чтение тестовых данных и однозначной адресации его iPhone проверить поддерживаемые локальной версией `devicectl` возможности `device copy from` для `Documents/diagnostics-log.json` приложения и `app-state.json` его App Group. Не предполагать доступ к группе, не копировать целый контейнер, не писать на устройство. Использовать только локальные закрытые артефакты вне репозитория. При отсутствии разрешения или доступа допустимы только точечно предоставленные владельцем материалы. Для V3 предусмотреть доступ к конкретному экспортированному файлу, не ко всем «Файлам».

**Выход V0.** Указать, какие данные реально читаются и чем закрыть пробелы: конфигурация телефона, начало/конец окна, журнал, исходное и итоговое состояние, внешняя копия. Если нужно, запросить один короткий ответ об условиях, недоступных из источников, или один обезличенный фрагмент вместо ручной расшифровки. При согласованном доступе снять базу один раз до назначения; сверить с H0 и решить расхождения до продолжения. Во время окна не опрашивать телефон. Недоступность одного канала не мешает использовать другой, но отсутствие достаточного способа доказать результат — стоп до назначения.

**Предел участия — stage-executor.** Не передавать владельцу задания V или таблицу сценариев. Сначала использовать автоматические источники. В текущей сборке назначение, Home, смахивание карточки, открытие и системный выбор папки нельзя выполнить агентом на физическом iPhone. Два реальных опыта и экспорт **не укладываются в два касания суммарно**. До начала одним вопросом согласовать, приемлемы ли короткие действия по одному окну в удобное время и выбор папки без ручной сверки. Если нет — не расширять поручение: оставить H1–H3 и зависимые V незакрытыми, запросить решение о границах испытания. Не выдавать серию длинных инструкций по частям. Повторный запуск, действия с журналом и проверки UI из прежнего протокола не поручать владельцу: повторы проверяют A04–A11 и U2/U3, экспорт — U4/V3.

**Безопасность.** H1 и H2 — последовательно на том же iPhone с подтверждённым P1, без отладчика, переустановки, изменения настроек, времени, импорта или сброса. До обоих окон и H3 проверить запас срока. При неожиданном pending, иной установке, потере данных или риске не успеть сохранить копию остановиться и сообщить причину. Не повторять назначение при неопределённом результате. Страховочную копию H0 не трогать.

- **H0 — владелец, уже выполнено.** Источник — «Опыт владельца H0»: §§1–4 `docs/SAFE_UPDATE.md`, копия, установка поверх, сверка до импорта, контрольный расход и перезапуск. Не повторять для той же установки.
- **P1 — stage-tester.** Источник — «Прогон 7»: связь установленной сборки и фактических embedded-профилей приложения и виджета. При новой установке нужна новая привязка к продукту и датам с зоной по `docs/SAFE_UPDATE.md` §1; не использовать дату прежнего кандидата или расчёт «+7 дней».
- **H1 — владелец, свёрнуто.** В «Тестовом событии» назначить один раз и сразу уйти на Home, не смахивать карточку. При следующем удобном обращении после показанного срока открыть FinancePOC с иконки. До этого не входить иначе. Достаточно короткого подтверждения действия и времени, если оно не установлено автоматически. Окно не требует присутствия у телефона.
- **H2 — владелец, принудительно закрыто.** Только после V1 назначить следующее событие и сразу смахнуть карточку FinancePOC в переключателе. Открыть с иконки после нового срока, как в H1. Не заменять смахивание остановкой через Xcode.
- **V1/V2 — stage-tester, отдельно сразу после каждого возврата.** Из V0 и подтверждения владельца зафиксировать модель, iOS, глобальное и индивидуальное «Обновление контента», энергосбережение, питание, сеть, блокировку и изменения условий. Записать фактические границы каждого окна (уход до D, открытие после D), зону и точность времени. Не требовать выдержки 15–30 минут сверх D; длительность — наблюдение, не обещание запуска. Сверить жест и отсутствие отладчика, не выводить смахивание из одного `app_launch`, не подменять момент открытия фоновым `app_launch`. Неизвестные данные обозначить явно, существенные пробелы не засчитывать.
- **Доказательство V1/V2.** Автоматически разобрать свежие записи `DiagnosticEntry` в порядке файла, сохранить отдельно фрагмент от S до открытия и проверки. Для разных A и B — по одной S, далее одна Q либо X с причиной, соответствующие D, все `bg_task_started`/`bg_task_finished` по runID, P/G/E, источник и эффекты виджета. `experimentId` может отсутствовать у старта. Для каждого окна отдельно указать, наблюдался ли старт, чем завершился и кто обработал; при отсутствии F не додумывать его. При X оценить доступность отдельно от корректности fallback. Без непрерывного журнала не утверждать отсутствие запуска.
- **Приёмка V1/V2.** По каждому ID одно P, `processedAt ≥ D`, один расход с `createdAt = D` и 1234 коп., число +1 и баланс −1234 коп., прежние записи и метка целы; после фона открытие не создаёт второй P. До H2 обязательны доказательства обработки A и отсутствия pending; при недоступности App Group допустимы журнал и точечное подтверждение статуса, окончательная сверка всех расходов — V3. При расхождении остановиться. Различать отсутствие запуска за окно (допустимо) и отсутствие расхода или дубль (дефект).
- **H3 — владелец.** После V2 единственное действие с данными — штатный «Экспорт копии в „Файлы“» в доступную внешнюю папку с новым именем. Указать агенту конкретный файл или предоставить его, если он недоступен. Не открывать JSON для ручной сверки.
- **V3 — stage-tester.** Проверить доступность именно новой внешней копии телефона, имя, дату, `backup_saved`, `formatVersion = 1`, `exportedAt`, `snapshot.testEvent` — обработанный B, отсутствие pending. Сопоставить оба ID и сроки с V1/V2, проверить единичность, суммы и даты, метку и историю, дельту +2 и −2468 коп. относительно подтверждённой базы. Посчитать баланс `initialBalanceMinor − Σ amountMinor`, не считать расход H0 повторно. Сформировать из файла контрольный набор: метка, начальный остаток, число, все ID с суммами и датами, баланс, локальное событие, версия/сборка и привязка к P1. Сохранить ссылку на доступный владельцу набор и отдельно доказательства журнала; не публиковать частные данные. Снимок App Group, копия H0, U4 или алерт без файла не заменяют H3. Не переходить к ожиданию истечения без V3 и актуального P1.

## Исправление

Для v4 оба цикла ниже завершены. Не возобновлять по смене стратегии. При новом дефекте зафиксировать ID, доказательство и регрессию, остановиться по лимиту `AGENTS.md`; поручение об автоматизации не является разрешением на дополнительное исправление.

### Цикл 2 из 2 — после прогона 2 v2

1. **Уточнение до правок.** Через `stage-tester` на уже реализованной v2 сверить упавшее выражение A03 с диагностикой прогона 2 и поручить `ios-ui-tester` уточнение U1/U2 на прежнем проверенном B1, без изменения исходников. Это диагностика, не цикл исправления и не замена приёмки. Не считать открытый лист причиной по предположению: U1 уже предписывал закрыть его, а G в тестах координатора не доказывает доставку сигнала.
2. **S22-04 → U2, R2/R3, при исправлении доставки A14.** Если при подтверждённом возврате до D нет G в заново открытом журнале без ошибки чтения/обработки, исполнитель применяет механизм v3 независимо от того, какой из двух вариантов выявил пропуск. Если оба проходят и `stage-tester` доказал ошибку исходной процедуры (например, перезапуск вместо возврата или неполный срез журнала), исправление — уточнённый U2 без правки приложения и без A14. Одна удачная попытка не опровергает валидный прежний FAIL: при достоверном пропуске в прогоне 2 сохранить ветвь исправления доставки. Если исход противоречив, данных недостаточно либо выявлена иная причина (E, запись/чтение журнала), зафиксировать факты и вернуть на уточнение до правок, не тратить последний цикл на догадку.
3. **S22-03 → A03, T1, R3.** Автор заменяет только отрицание `!(collisionLog.first?.resultText ?? "").isEmpty` на прямое `#expect(collisionLog.first?.resultText == "источник назначение: invalidData")`. Это ожидаемый текст внешнего catch для коллизии, не сравнение с результатом самого теста. В текущем файле по переданному номеру стоит соседняя проверка `collisionLog.map(\.event) == [Self.eEvent]` — её сохранить, как и проверки `4242`, отсутствия эффектов и неизменности диска. Если отчёт показывает иное упавшее выражение или фактически нет единственного E с причиной, не маскировать сбой заменой ассерсии, вернуть расхождение.
4. **Один пакет и одна повторная проверка.** По выбранной ветви запустить работы по «Ревизии и владельцам». После сверки отчёта автора исполнитель сразу передаёт `stage-tester` v3: полный T1, R3 по изменениям, R2 по активации, актуальность R1 и неизменных частей ревью, обязательные U1 → U2 через `ios-ui-tester`. При правке приложения повторить B1/B2 с проверкой новых продуктов, при одной правке теста подтвердить применимость прежних B1/B2, при утрате актуальности пересобрать. До успеха не передавать продукт владельцу. При FAIL остановиться, зафиксировать 2/2 и незакрытые ID, без третьего автоматического цикла.

### Цикл 1 — сохранённый маршрут

Один пакет первого цикла после прогона 1 v1, без отдельной проверки между правками:

- **S22-01 (P0) → B1/B2/T1, R1, A04/A06.** Несуществующий `cancelAllTaskRequest(identifiers:)` не компилируется. В `AppDelegate.makeMissedEventCoordinator` исполнитель уже заменил его на `cancel(taskRequestWithIdentifier: missedEventTaskIdentifier)`. Сохранить; регрессия — сборки и компиляция тестов на реальном SDK, адресность по R1 и однократность после P по A04/A06. Spy не доказывает наличие системного API.
- **S22-02 (P1) → R1, A13.** При `_ = register(...)` даже false допускает вызов нижележащего успешного submit и ложный Q. A04 моделирует уже брошенную ошибку отправки и этот дефект не отличает. Исполнитель меняет только `FinancePOC/AppDelegate.swift` по API v2; автор добавляет A13 в назначенном файле. Не полагаться на предполагаемый `notPermitted`.
- После сверки A13 с отчётом автора исполнитель сразу передаёт обе правки `stage-tester` на один повтор v2 по «Критериям приёмки»: B1/B2, полный T1, R1, R3 по изменениям и актуальность R2 (расширить при затрагивании callback), U1/U2 после B1. Учесть прежнее статическое ревью, не засчитывать компиляцию за выполнение тестов. До успешной технической части не переходить к H0.

Дефект → воспроизведение и затронутый ID, различающая регрессия, ответственный по ревизии. Если матрица недостаточна — вернуть планировщику до изменения контракта. После правок повторить затронутые проверки и обязательные технические проверки изменённой сборки; при смене продукта пересверить P1 и применимость H. Не терять прежние ID, контрольные данные и счётчик циклов при паузе. Недостаток наблюдений сам по себе не исправление кода.

## Оформление и завершение

- **D1 — stage-executor.** В журнале связать матрицу v4 с доказательствами, отделив автоматические проверки от жестов владельца. `docs/POC.md` §6 — отдельные строки/подразделы обоих опытов по правилам `plan.md`, §4 — итог POC-11 с сохранением части 1; отдельно факт запуска, границы наблюдения, решение сохранить догоняющую обработку §5. Сослаться на контрольный набор V3/P1. В `project-context.md` → «Сборка и проверки» сохранить постоянную границу: агент автоматизирует доступные проверки и анализ; владелец выполняет только незаменимые точечные действия на iPhone. Не переносить туда историю, сроки, результаты или будущие решения.
- **F1 — stage-tester.** Независимый итог после D1: проверить полноту всех ID, соответствие протокола фактам, контрольный набор и актуальность технических доказательств, назвать ограничения. Обязателен итоговый PASS именно этапа, не гарантия фоновой доставки.
- **D2 — stage-executor.** При паузе отразить v4, отмену старого поручения H1, достигнутое, недостающие ID и следующий безопасный шаг в журнале, `plan.md` и `state.md`, сохранив 2/2. При ожидании согласования или наблюдения — `in_progress`, `waiting_for: user_verification`; технический блокер не выдавать за ожидание владельца. После F1 PASS оформить итог и переход к 23 со ссылками на V3/P1; при проблеме указать причину и точку возобновления.

## Ограничения

`BGAppRefreshTaskRequest` задаёт нижнюю границу, не таймер. У планировщика один системный identifier без полезной нагрузки: runID обозначает доставку, не доказательство соответствия конкретному submit. Сопоставлять по интервалу, текущему слоту и факту commit. При X опыт не выдавать за принятый запрос; проверить конфигурацию и доступность, доступный fallback всё равно испытать. Воспроизводимое ограничение платформы оценивать по `plan.md` отдельно от дефекта реализации.

`DiagnosticEntryAppender` сохраняет журнал без проброса ошибки, последние 200 записей. При утрате фрагмента, повреждении журнала или неподтверждённом интервале нельзя заключать «старта не было»: запросить недостающее или согласовать повтор с новым ID. Отсутствие старта в полном окне допустимо; отсутствие расхода после открытия или дубль — дефект. Не переносить отступления этапа 21 на H0/H3.

## Результаты и доказательства

### История прогонов и дефектов (v1–v3)

- Прогон 1 (v1, `stage-tester`) — FAIL: B1/B2/T1 exit=65 (компиляция: `cancelAllTaskRequest(identifiers:)` не существует, `AppDelegate.swift:90`), A01–A12 NOT_RUN; R2/R3 статическое ревью PASS; R1 FAIL. Дефекты: S22-01 (P0) — несуществующий API отмены; S22-02 (P1) — `_ = register(...)`: даже при false допускался успешный submit и ложный Q. Артефакты: `finance-ios-e72m__12` (B1), `finance-ios-m1asvaqn` (B2), `finance-ios-0h6tm3jx` (T1), `finance-ios-fuf40819` (summary).
- Цикл 1 (ревизия `stage-22-v2`): S22-01 — адресная отмена `cancel(taskRequestWithIdentifier:)`; S22-02 — флаг `missedEventTaskRegistered` (результат единственной регистрации), internal-адаптер `submitMissedEvent(dueAt:registered:submit:)`, private-ошибка `MissedEventRequestError.registrationFailed`; добавлен A13 `BackgroundEventTests.registrationControlsSubmission` (автор — WRITTEN).
- Прогон 2 (v2) — FAIL: S22-01/S22-02 закрыты (A13 подтвердил: false → S/X без обращения к планировщику, true → один запрос с identifier/D и Q либо исходная ошибка X); B1/B2 PASS (1.0 (22), итоговый plist с двумя массивами и сохранёнными ключами сцены/Face ID, подпись, профили 2026-12-20→2026-12-27); R1–R3 PASS; U1 PASS (X дословно `BGTaskScheduler is not available on this platform.` — ограничение симулятора); T1: A03 FAIL — S22-03 (P1, ложноотрицательная ассерсия `!(collisionLog.first?.resultText ?? "").isEmpty`, фактический текст «источник назначение: invalidData»); A01, A02, A04–A13 PASS; U2 FAIL — S22-04 (P2, нет G после Home→возврата до срока). Артефакты: `finance-ios-_2da334b` (B1), `finance-ios-2u1hzdf8` (B2), `finance-ios-q45lrzop` (T1), `finance-ios-r77t0a3m` (summary), `finance-stage22-run2-18promax` (UI).
- Уточнение (v3, прогон 3, цикл не расходован) — PASS как диагностика: выражение A03 подтверждено (`BackgroundEventTests.swift:312`, единственный сбой T1; `xcodebuild.log:2407–2413`); U1 PASS; U2 PASS в обоих вариантах — возвраты иконкой в тот же процесс (PID 72635) до срока, без нового `app_launch`: главный экран — G 19:35:49 MSK, открытый лист — G 19:36:55 MSK, обе с тем же ID/сроком и «источник активация». S22-04 снят как дефект приложения: ошибка исходной процедуры прогона 2 (`simctl launch` уже запущенного приложения не породил сигнал активации `scenePhase`; штатный Home требовал подтверждённого свайпа). Ветвь 218:7 — уточнённый U2, без правки приложения, без A14. Артефакт: `finance-stage22-run3-iphoneair`.

### Прогон 4 — итоговая проверка v3 (stage-tester): BLOCKED

- Ревизия `stage-22-v3`; сборка 1.0 (22), Xcode 27.3 (27C47), Debug; `git diff --check` чист.
- Файлы и решения: пакет цикла 2 — точечная замена ассерсии A03 (`FinancePOCTests/BackgroundEventTests.swift:312` → `#expect(collisionLog.first?.resultText == "источник назначение: invalidData")`; сохранены единственный E, маркер 4242, отсутствие эффектов, неизменность диска). Приложение не менялось: `MissedEventActivationGate` и A14 не создавались.
- Условия и вердикты: T1 PASS (exit=0, 309/309; summary `--require` 18/18, exit=0) — A01–A13 Passed. R1–R3 PASS (правка теста изолирована; прежнее R2 и U2 прогона 3 актуальны для неизменного кода). B1/B2 PASS по актуальности прежних продуктов (изменился только тест; B2 `codesign --verify --deep --strict` проверен повторно). U1 PASS ×3 (S→X с дословной причиной — ограничение симулятора). **U2 NOT_RUN** — среда: на хосте нет доступного Simulator frontend, системный Home не доставляется (iPhone Duo, 18 Pro, Air — Home не подтверждён; 17e — остановлен из-за чужого pending, данные не тронуты; 18 Pro Max — предпроверка Home не прошла). Дефект приложения не воспроизведён; успешный U2 прогона 3 не подменяет назначенный итоговый прогон. H0–H3, P1 NOT_RUN — продукт владельцу не передавать.
- Группы ID: A01–A13 PASS; A14 не создавался (ветвь отклонена); B1, B2, T1, R1–R3, U1 PASS; U2 NOT_RUN (среда); H0–H3, P1 NOT_RUN (до полного технического вердикта).
- Проверенные методы (18): `BackgroundEventTests/{schedulesAfterCommit, replacesOnlyProcessedSlot, failedScheduleDoesNotSubmit, rejectionKeepsCatchUp, backgroundWinsOnce, foregroundWinsLateDelivery, earlyOrEmptyDoesNothing, expirationHasSingleWinner, failedRunCanCatchUp, twoExperimentsSurviveReload, registrationControlsSubmission}`, `MissedEventTests/{schedulesOnlyOnce, atDeadline, lateLaunchAndReactivation, restoredProcessedEventStaysProcessed}`, `WidgetSnapshotPublisherTests/{publishWritesSnapshotBeforeReloadRequest, publishRequestsReloadForBothWidgets, publishWithUnavailableContainerLogsFailureWithoutReload}`.
- Циклы: 2/2 (цикл 1 — S22-01/S22-02+A13; цикл 2 — S22-03). Прогон 3 — уточнение (цикл не расходовал), прогон 4 — повторная проверка. Третьего автоматического цикла нет.
- Дефекты: S22-01 (P0), S22-02 (P1), S22-03 (P1) — закрыты подтверждением; S22-04 (P2) — закрыт без правки кода (ошибка процедуры прогона 2, уточнённый U2 PASS в обоих вариантах). Открытых дефектов нет. Регрессий нет: A01–A12 актуальны, полный T1 подтвердил все 18 методов.
- Артефакты: T1 `/var/folders/f0/my0p3wrx0xs2mpz8qg6234200000gn/T/finance-ios-kc01erpk`; summary `/var/folders/f0/my0p3wrx0xs2mpz8qg6234200000gn/T/finance-ios-zjwsq3rr`; UI прогона 4 `/private/var/folders/f0/my0p3wrx0xs2mpz8qg6234200000gn/T/opencode/finance-stage22-run4-iphoneduo/`, `finance-stage22-run4b-iphone18pro/`, `finance-stage22-run4c-iphoneair2/`, `finance-stage22-run4d-iphone17e/`, `finance-stage22-run4e-iphone18promax/`.
- Открытые вопросы: для U2 нужен симулятор с подтверждённым Home и возвратом иконкой → повторить только U1→U2 на том же актуальном B1 (цикл не расходуется); затем H0–H3 (владелец, физический iPhone, `docs/SAFE_UPDATE.md` §§1–4) и P1 (внешняя копия, контрольные данные, дата окончания профиля — до 2026-12-27T09:37:56Z). D1 (`docs/POC.md`) и `completed` этапа — только после итогового PASS. Этап 23 — без P1 не начинать.

### Прогон 5 — повтор разблокировки U2 (stage-tester): BLOCKED

- Ревизия `stage-22-v3`; сборка 1.0 (22) — B1/B2 и T1 309/309, R1–R3 прогона 4 остаются актуальными, не повторялись. Исходники не менялись; цикл не расходован (повтор без правок).
- Условия: владелец сообщил о перезапуске Xcode, открытом симуляторе iPhone 18 Pro и подтверждённой кнопке Home (2026-12-24). Независимая проверка: iPhone 18 Pro booted, но графический Simulator frontend отсутствует — активны только headless-сервисы CoreSimulator; свайп и Home не свернули приложение, PID не изменился, springboard не подтверждён.
- Подготовка: прежний ID `16B96B9F-6C95-4A82-981B-94D626C7ACDC` штатно обработан один раз (баланс 7 229,16 ₽, 10 расходов); новый baseline без pending подтверждён. Последующая G относилась бы к обработанному старому ID и в U2 не засчитывается.
- Вердикт: **U1 NOT_RUN**, **U2 NOT_RUN** — новый опыт без успешной предпроверки Home не создавался (200:8: неподтверждённый Home — не доказательство сбоя активации). Ограничение среды, не дефект приложения; повторные попытки и смена устройств не выполнялись.
- Из прежнего: эталонный двухвариантный U2 прогона 3 и U1 прогона 4 остаются доказательствами поведения неизменного кода, но не заменяют требуемый итоговый U2.
- Артефакты: `/private/var/folders/f0/my0p3wrx0xs2mpz8qg6234200000gn/T/opencode/finance-stage22-run5-iphone18pro/` — baseline, экраны попыток Home, журнал и состояние.
- Открытые вопросы: разблокировка — доступный Simulator frontend с фактически доставляемым Home → повтор только U1→U2 на том же B1 (baseline без pending готов). H0–H3 и P1 не начинать; продукт владельцу не передавать. Третьего автоматического цикла нет.

### Диагностика после прогона 5 — DeviceHub, 20:39 MSK

- 2026-12-24, `stage-22-v3`, 1.0 (22), независимая диагностика `stage-tester` без управления UI и изменения кода. Этап BLOCKED, циклы 2/2, новых дефектов нет. B1/B2, T1 и R1–R3 — см. прогон 4; U1/U2 повторно NOT_RUN, H0–H3 и P1 не начаты.
- Обнаружение GUI и адресация PASS. Единственный Booted iPhone 18 Pro (iOS 27.3) совпал с профилем MobileBuild `stage22-run5`. В Xcode 27.3 окно «iPhone 18 Pro» (onscreen=1, 395×860) принадлежит DeviceHub, PID 83101 с 20:18:11, пользователь консоли совпадает. Вывод прогона 5 об отсутствии GUI ошибочен: отсутствие процесса `Simulator` недостаточно. PID FinancePOC после Home не проверен.
- В каталоге прогона 5 `P0-before-home.png` и `P1-home-check.png` показывают FinancePOC до и после двух свайпов и `button(home)`; журнал без новых строк. Отказ TCC для `axe` не найден. Причина не установлена. Логи в каталоге временных файлов OpenCode: `finance-shell-{z_5ovnz3,vd0zncxg,n8oplym8,ihyyztwr}.log`.
- До нового назначения проверить Home отдельно от свайпа, сохранить ответ каждой команды, свежие AX и кадр SpringBoard, сверить PID до и после возврата иконкой. При неудаче MobileBuild проверить доступность `DeviceInteraction` по инструкции UI-агента. Только после подтверждения перехода повторить U1→U2 на B1.

### Прогон 6 — разблокировка U2 (stage-tester): техническая часть PASS, ожидание владельца H0–H3/P1

- Ревизия `stage-22-v3`; сборка 1.0 (22); исходники не менялись; цикл не расходован (повтор без правок). Сообщение владельца 2026-12-25: инструкции ios-ui-tester исправлены; доступность среды и работу UI-агента проверяющий подтвердил независимо. Контекст — сохранённый раздел «Диагностика после прогона 5 — DeviceHub»: вывод прогона 5 об отсутствии GUI был ошибочным (окно iPhone 18 Pro принадлежит DeviceHub, PID 83101), причина сбоя Home через MobileBuild не установлена; после исправления инструкций UI-агента (DeviceInteraction) опыт прошёл.
- **U1: PASS** — новый ID `57231786-0BE4-4A99-BC9F-65052B3785ED`; видны «Ожидание», полный UUID, 12,34 ₽, срок до секунд, повтор недоступен. Журнал S→X; причина дословно `BGTaskScheduler is not available on this platform.` (ограничение симулятора). Нового расхода нет, баланс 7 229,16 ₽ при 10 расходах.
- **U2: PASS для обоих вариантов** — DeviceInteraction доставил Home и возврат тапом иконки в тот же процесс (PID 3365), без terminate/переустановки/перезапуска и без нового `app_launch`. Главный экран — одна G в `05:52:26Z`, открытый лист — вторая G в `05:52:40Z`; обе с тем же ID/сроком и «источник активация». Повторное открытие журнала без активации новых записей не создало.
- Итог технической части: все ветки PASS — B1/B2, T1 (309/309, 18/18 `--require`, прогон 4), R1–R3, U1–U2. S22-01/S22-02/S22-03 закрыты, S22-04 снят как ошибка прежней UI-процедуры. Циклы 2/2.
- Артефакты B1/B2: исходные временные каталоги очищены после перезапуска; для U использован установленный и ранее сверенный B1 1.0 (22) без переустановки. Подписанный продукт для владельца восстановлен из неизменной ревизии: `/var/folders/f0/my0p3wrx0xs2mpz8qg6234200000gn/T/finance-ios-gdop_82j/DerivedData/Build/Products/Debug-iphoneos/FinancePOC.app` — восстановление утраченного артефакта, не новая ветка проверок. Подпись: приложение и встроенный виджет 1.0 (22), `codesign --verify --deep --strict` успешен; Team/Bundle ID/App Group согласованы; профиль приложения 2026-12-20T09:37:56Z → 2026-12-27T09:37:56Z, виджета → 2026-12-27T09:37:59Z; итоговые plist сохраняют `[fetch]`, разрешённый identifier, scene manifest и Face ID.
- Артефакты UI: `/private/var/folders/f0/my0p3wrx0xs2mpz8qg6234200000gn/T/opencode/finance-stage22-run6-iphone18pro/` — экраны до/Home/после, AX и непрерывный журнал S→G→G. На симуляторе оставлен новый pending без обработки после D (ID из U1); данные не очищались.
- NOT_RUN: **H0–H3, P1** — требуются наблюдения владельца и сведения о фактически установленном продукте. Следующий безопасный шаг: H0 (стоп-правила; `docs/SAFE_UPDATE.md` §§1–4: страховочная копия, контрольные значения, установка поверх без удаления; способ установки и продукт — сообщить), далее H1, H2, H3 последовательно; P1 — `stage-tester` привязывает дату окончания профиля к фактически установленному продукту (параллельно с H1–H2 допустимо, обязательно до перехода к ожиданию). D1, F1, D2 — после результатов владельца и финального PASS.

### Опыт владельца H0 (2026-12-25): проверки подтверждены, записано

- 2026-12-25, ревизия `stage-22-v3`, устройство: физический iPhone владельца (модель и версия iOS не сообщены — получить в H1). Установка поверх действующей без удаления: сборка 1.0 (21) → 1.0 (22); способ установки явно не заявлен («ставил поверх», предложен Xcode ⌘R) — вопрос владельцу задан, нужен для P1.
- Контрольные значения до обновления (снимки, 09:04): метка `BA9E159C-A64E-4C38-8F2E-2AF3BD7CAE94`; баланс 3 203,16 ₽; журнал 198 (лимит 200); сборка 1.0 (21); первые записи списка 100,00 ₽ (23:24, `7654846D-0FFC-4EA1-B0FB-51F04A45625F`), 70,00 ₽ (23:42, `1EBDA06F-45DE-B974-D20EEE0C995C`); расходов по `app_launch`: 26. (Исправлено по S22-F1-01: в прежней записи ID был транскрибирован как 35-символьный `7654846D-0FFC-4EA1-B0FB-51F04A5625F`; фактический — 36-символьный, см. `stages/stage-13.md` и `stages/stage-19.md`.)
- Страховочная копия: `financepoc-backup-20261225-090453.json`, алерт «Копия сохранена», `backup_saved` 2026-12-25 09:04:53, сохранена вне контейнера.
- После обновления и перезапусков (09:06): метка, баланс и записи совпадают с записанными до обновления; сборка 1.0 (22); журнал 200 — достигнут лимит, старые записи усекаются. Свежие строки: `app_launch` 09:05:45 и 09:06:36 (сборка 1.0 (22), расходов: 26) и `test_event_foreground_check` в те же моменты с ID `00000000-0000-4000-8000-000000000021`, срок 24.12.2026 14:34:38, источник «активация».
- Контрольная запись: 200,00 ₽, ID `8122E6BC-7860-4737-9B19-A86A8F23200E` (09:07); баланс 3 003,16 ₽ (−200,00); перезапуск с иконки сохранил все ID, включая новый. Приложение открывалось только с иконки, отладчик не использовался.
- Стоп-правила не сработали: потери данных нет, ошибок подписи нет, неожиданного pending нет (…0021 — обработанное событие, не pending).
- Замечания для H1/H2: источник G при запуске — «активация»: проверка в `loadState` пропускается, пока фаза сцены ещё не активна, проверка идёт через `onChange` активации; контракт допускает оба источника G, дефектом не является, фиксировать как факт. Журнал на лимите 200: фрагменты опытов копировать через «Копировать» сразу.
- H0: наблюдения владельца подтверждают проверки этапа (версия, `app_launch`, данные до импорта, контрольная запись, перезапуск). Полная сверка — в F1 после H1–H3 и P1.
- Далее: владельцу выданы инструкции H1; P1 передан `stage-tester` (прогон 7, параллельно с H1–H2).

### Прогон 7 — P1 (stage-tester): PASS

- Ревизия `stage-22-v3`; ручная фаза; исходники не менялись, цикл не расходовался. P1: **PASS**, дефектов нет. B1/B2, T1, R1–R3, U1–U2 остаются актуальными, не повторялись.
- Связь с фактической установкой подтверждена независимо: `Run-FinancePOC-2026.12.25_09-05-26-+0300.xcresult` — успешный `Run` на физическом iPhone 14 Pro с тем же UDID, который подключён; `devicectl` подтверждает установленный FinancePOC 1.0 (22). Время запуска совпадает с H0, дополнительный вопрос владельцу о способе установки не требуется (установка через Xcode, 2026-12-25 09:05:26 +0300).
- Профиль приложения: `/Users/sergeyluzhin/Library/Developer/Xcode/DerivedData/FinancePOC-fqhgngbreaptspeysshkupoqudbe/Build/Products/Debug-iphoneos/FinancePOC.app/embedded.mobileprovision` — CreationDate `2026-12-20T09:37:56Z`, ExpirationDate `2026-12-27T09:37:56Z` (UTC).
- Профиль расширения: `…/FinancePOC.app/PlugIns/FinancePOCWidget.appex/embedded.mobileprovision` — CreationDate `2026-12-20T09:37:59Z`, ExpirationDate `2026-12-27T09:37:59Z` (UTC).
- Доказательство установки: `/Users/sergeyluzhin/Library/Developer/Xcode/DerivedData/FinancePOC-fqhgngbreaptspeysshkupoqudbe/Logs/Launch/Run-FinancePOC-2026.12.25_09-05-26-+0300.xcresult`, `startedTime=2026-12-25T09:05:26.617+0300`, `status=succeeded`. H0 подтверждён журналом (раздел «Опыт владельца H0»).
- NOT_RUN: **H1–H3** — ожидаются последовательные наблюдения владельца; инструкции H1 выданы 2026-12-25. При любой новой установке P1 актуализировать по новому продукту. Затем D1/D2 и итоговая F1.

### Прогон 8 — дополнение v4 (stage-tester): U3/U4/V0 PASS, ожидание согласования границ

- Ревизия `stage-22-v4`; исходники и тесты не менялись, цикл не расходовался (2/2). B1/B2, T1, R1–R3, U1–U2, H0, P1 не повторялись. H1 не начинался.
- **U3: PASS** — прежний pending прогона 6 `57231786-0BE4-4A99-BC9F-65052B3785ED` сохранился. P с источником «активация» в `2026-12-25T07:15:50Z`, позже D `05:54:58Z`; один расход 1234 коп. с `createdAt=D`. Независимая сверка JSON: 10→11 расходов, баланс 722916→721682 коп. (7 216,82 ₽), старые записи и метка неизменны; публикация R3 один раз. Холодный перезапуск: новый PID, `app_launch→G`, без нового S/P/расхода/публикации.
- **U4: PASS** — один алерт успеха и один `backup_saved` в `2026-12-25T07:19:02Z`; `financepoc-backup-20261225-101902.json`, `formatVersion=1`, `exportedAt=2026-12-25T07:19:02Z`; `snapshot` полностью равен состоянию после U3/U4; импорт не выполнялся.
- Артефакты U3/U4: `/private/var/folders/f0/my0p3wrx0xs2mpz8qg6234200000gn/T/opencode/finance-stage22-run8-iphone18pro/` — baseline/final App Group, непрерывные журналы, скриншоты, `U4-exported-copy.json`, путь к копии вне контейнера.
- **V0: PASS** — установка соответствует H0/P1: FinancePOC 1.0 (22), `builtByDeveloper=true`, iPhone 14 Pro, iOS 27.3.1 (24C101); срок профиля приложения до `2026-12-27T09:37:56Z`, расширения до `2026-12-27T09:37:59Z`; новой установки нет. Автоматически читается `Documents/diagnostics-log.json` через `devicectl device copy from` (200 записей; подтверждены H0, `app_launch` сборки 22, исходные 27 расходов); локальный закрытый артефакт `/private/var/folders/f0/my0p3wrx0xs2mpz8qg6234200000gn/T/opencode/finance-stage22-run8-v0-iphone14pro/device-diagnostics-log.json`. Приложение не запускалось, UI не управлялся, на устройство не записывалось.
- V0 — пробелы: `appGroupDataContainer/.../app-state.json` отклонён политикой доступа (`error 11007`); внешняя копия H0 отсутствует в `Documents` приложения (`error 7005`). Одного автоматического канала недостаточно для полных V1–V3: для V3 нужен конкретный экспортированный файл в доступной Mac папке (например синхронизируемой) либо файл, точечно переданный владельцем; без доступа ко всем «Файлам».
- Уточнение метки: фактическая метка baseline по прогону 8 — `5B6FED3C-F8A8-4869-AE5E-25AEEABFE1C9`; в журнале H0 записана `BA9E159C-A64E-4C38-8F2E-2AF3BD7CAE94` со снимков владельца. На результат U3 не влияет; сверить метку при V3.
- Минимальное участие владельца (по проверенному каналу): H1 — назначить A → Home → открыть после окна + короткое подтверждение действия и времени; H2 — назначить B → смахнуть карточку → открыть после второго окна; H3 — выбрать папку экспорта и обеспечить доступ к одному файлу. Плюс один короткий ответ о глобальном/индивидуальном «Обновлении контента», энергосбережении, питании, сети и блокировке. Ручная сверка, копирование журнала и дополнительные перезапуски не требуются.
- Вердикт: U3/U4/V0 PASS, дефектов нет. NOT_RUN: **H1–H3, V1–V3** — до согласования границ участия и подтверждения доступа к внешней копии. Следующий шаг: `stage-executor` согласует границу одним вопросом (255:3).

### Согласование границ участия (2026-12-25): принято владельцем

- Ответ владельца на единый вопрос (255:3): «В целом приемлемо, только не знаю, как настроить синхронизируемую папку». Границы приняты: H1–H3 минимальным точечным форматом (назначение → Home/смахивание → открытие после срока; выбор папки экспорта) + один короткий ответ о настройках; ручная сверка, копирование журнала и лишние перезапуски не поручаются.
- Пояснение владельцу: настраивать синхронизируемую папку не требуется — после H3 достаточно передать один экспортированный файл на Mac любым простым способом (например AirDrop) и назвать путь/имя; доступ предполагается только к одному файлу, не ко всем «Файлам» (251:3).
- Запас срока подтверждён до выдачи H1: профиль приложения до `2026-12-27T09:37:56Z`, расширения до `2026-12-27T09:37:59Z` (UTC) — оба окна и H3 укладываются (257:2).
- Выдана минимальная инструкция H1 (261:2, без серии длинных протоколов); запрошен один короткий ответ о настройках окна (глобальное и индивидуальное «Обновление контента», энергосбережение, питание, сеть, блокировка — 263:2). Ожидается подтверждение владельца: действие и примерное время. После подтверждения — V1 автоматически (`stage-tester` читает журнал через подтверждённый канал V0).

### Опыт владельца H1 (2026-12-25): заявлен, ожидает автоматический V1

- Назначено A: ID `7DAFF495-D8C4-4558-B55C-B4E4C0DE5624`, срок 25.12.2026 10:53:58, 12,34 ₽ (снимок 10:51: «Ожидание», полный UUID, повтор недоступен). Владелец сразу ушёл на Home, карточку не смахивал.
- Журнал владельца (снимок, автоматическая сверка — V1): S `test_event_scheduled` и Q `bg_request_submitted` в `2026-12-25 10:50:58`, источник «назначение» — на устройстве запрос реально отправлен (в отличие от симулятора с X). Между Q и открытием B/F нет — старт в окне не наблюдался (допустимо, 300:2). Открытие с иконки `10:57:52`: `app_launch` (расходов: 27, метка `BA9E159C-A64E-4C38-8F2E-2AF3BD7CAE94`, сборка 1.0 (22)), `test_event_processed` источником «активация» ≥ D, `widget_snapshot_saved` (метка 8631A464, изменение 33) и `widget_timeline_reload_requested` (FinancePOCWidgetTest, FinancePOCKeypad).
- UI владельца (снимки 10:57–10:58): баланс 2 990,82 ₽ (−12,34 от 3 003,16); лист — «Обработано», «Обработано 25.12.2026 10:57:52», срок 10:53:58; расход 12,34 ₽ 10:53 с ID `7DAFF495-…`; контрольная метка `BA9E159C-…` в UI и журнале.
- Настройки окна владельцем не сообщены (вопрос повторён одним коротким вопросом; не блокер): из снимков — LTE, на зарядке, красный аккумулятор (вероятно, включён режим энергосбережения); «Обновление контента» неизвестно — обозначить явно при V1 (263:2).
- Расхождение метки: прогон 8 записал фактической `5B6FED3C-F8A8-4869-AE5E-25AEEABFE1C9`, UI и журнал H1 показывают `BA9E159C-…` — сверить при V1.
- Вопрос владельца «что из этого не смог бы сделать агент на симуляторе» отвечен в ответе: реальный BGTaskScheduler и поведение системы (симулятор его не имеет — дословный X), руки на физическом устройстве (инструменты агента — только симулятор), реальное течение времени окна, системный выбор папки в H3; остальное агент выполняет сам.
- Далее: V1 автоматически (`stage-tester`, прогон 9) по подтверждённому каналу V0; при PASS — выдача H2; H2 не начинать до закрытия V1.

### Прогон 9 — V1 (stage-tester): PASS, H2 разрешён

- Ревизия `stage-22-v4`; исходники и тесты не менялись, цикл не расходован (2/2). B1/B2, T1, R1–R3, U1–U4, H0, P1 не повторялись. H2 не начинался.
- Канал: свежий `diagnostics-log.json` автоматически получен с iPhone 14 Pro через `devicectl` (без запуска приложения, управления UI и записи); непрерывность с V0 подтверждена пересечением 193 записей, добавлено 7; установка 1.0 (22).
- A `7DAFF495-D8C4-4558-B55C-B4E4C0DE5624`: ровно одна S и одна Q в `10:50:58 MSK`, D `10:53:58 MSK`; между Q и открытием B/F нет — «старт не наблюдался за интервал 10:50:58–10:57:52 MSK» (допустимо, F не додумывается).
- Открытие иконкой `10:57:52 MSK`: `app_launch` (27 расходов) → ровно одно P источником «активация», `processedAt ≥ D`; 12,34 ₽ → один `widget_snapshot_saved` (`8631A464`, изменение 33) и один `widget_timeline_reload_requested` для обоих виджетов; второго P нет.
- Расход A с `createdAt=D` подтверждён кодом и UI (`MissedEventProcessor.swift:117-121`: расход создаётся из `event.dueAt` до сохранения, P — после commit); баланс 3 003,16 → 2 990,82 ₽ (−1234 коп.), число +1; «Обработано» = absence pending; полная сверка истории — V3.
- Условия H1: Home сразу после назначения, без смахивания карточки и отладчика; iPhone 14 Pro, iOS 27.3.1 (24C101), сборка 1.0 (22), LTE и зарядка по снимкам. Глобальное и индивидуальное «Обновление контента», блокировка и энергосбережение не подтверждены (красный аккумулятор доказательством режима не засчитан) — обозначены явно как неизвестные, не блокер.
- Метка: фактическая на iPhone — `BA9E159C-A64E-4C38-8F2E-2AF3BD7CAE94`; `5B6FED3C-F8A8-4869-AE5E-25AEEABFE1C9` — метка App Group симулятора iPhone 18 Pro из `baseline-app-state.json` прогона 8, разные метки разных установок, расхождения данных H1 нет.
- Артефакты: `/private/var/folders/f0/my0p3wrx0xs2mpz8qg6234200000gn/T/opencode/finance-stage22-run9-v1-iphone14pro/` — исходный журнал, `H1-journal-S-to-latest.json`, `H1-analysis.json`.
- Вердикт: **V1 PASS**, дефектов нет. **H2 разрешён к выдаче** исполнителем. H2/H3 и V2/V3 — NOT_RUN до действий владельца.

### Опыт владельца H2 (2026-12-25): заявлен, ожидает автоматический V2

- Назначено B: ID `240AE5BA-F080-4F22-94DB-8DE156194F11` (≠ A), срок 25.12.2026 11:11:51, 12,34 ₽ (снимок 11:08: «Ожидание», полный UUID, повтор недоступен; кнопка была доступна после «Обработано» A). Владелец сразу полностью закрыл приложение свайпом вверх по карточке в переключателе (жест подтверждён владельцем; по одному `app_launch` смахивание не выводится — 263:2). Отладчик не использовался.
- Журнал владельца (снимок, автоматическая сверка — V2): S `test_event_scheduled` и Q `bg_request_submitted` в `2026-12-25 11:08:51`, источник «назначение». Между Q и открытием B/F нет — старт не наблюдался за интервал 11:08:51–11:13:14. Открытие с иконки `11:13:14`: `app_launch` (расходов: 28, метка `BA9E159C-…`, сборка 1.0 (22)), `test_event_processed` источником «активация» ≥ D, `widget_snapshot_saved` (метка D3AE6DF4, изменение 34) и `widget_timeline_reload_requested` (FinancePOCWidgetTest, FinancePOCKeypad).
- UI владельца (снимки 11:13–11:14): баланс 2 978,48 ₽ (−12,34 от 2 990,82); расход B 12,34 ₽ 11:11 с ID `240AE5BA-…`; расход A 12,34 ₽ 10:53 (`7DAFF495-…`) и контрольный 200,00 ₽ 09:07 целы; лист B — «Обработано 25.12.2026 11:13:14»; кнопка «Запланировать через 3 минуты» снова доступна (слот свободен, pending нет).
- Условия: LTE, на зарядке по снимкам; глобальное/индивидуальное «Обновление контента», блокировка и энергосбережение остаются явно неизвестными (не блокер).
- Далее: V2 автоматически (`stage-tester`, прогон 10) по приёмке 265:1; при PASS — выдача H3 (последнее действие с данными: экспорт + один файл на Mac); H3 не выдавать до закрытия V2.

### Прогон 10 — V2 (stage-tester): PASS, H3 разрешён

- Ревизия `stage-22-v4`; исходники и тесты не менялись, цикл не расходован (2/2). Прежние ветки не повторялись. H3 не выдавался.
- Канал: свежий `diagnostics-log.json` автоматически получен через `devicectl` (без запуска приложения, управления UI и записи на iPhone); непрерывность с прогоном 9 — пересечение 194 записей, +6 новых; установка 1.0 (22).
- B `240AE5BA-F080-4F22-94DB-8DE156194F11`: ровно одна S и одна Q в `11:08:51 MSK`, D `11:11:51 MSK`; между Q и открытием B/F нет — «старт не наблюдался за интервал 11:08:51–11:13:14 MSK» (допустимо, F не додумывается).
- `app_launch` в `11:13:14 MSK` (28 расходов) → ровно одно P источником «активация», `processedAt ≥ D` → один `widget_snapshot_saved` (`D3AE6DF4`, изменение 34) и один `widget_timeline_reload_requested` для обоих виджетов; второго P нет.
- Расход B 1234 коп. с `createdAt=D`; баланс 2 990,82 → 2 978,48 ₽ (−1234 коп.), число +1; A `7DAFF495-…` сохранил ровно одно P, расход A и контрольный 200,00 ₽ целы; метка `BA9E159C-…`; полная сверка снимка — V3.
- Отсутствие pending: совокупность commit P, отсутствия нового pending-события в журнале и точечного UI владельца («Обработано», кнопка доступна).
- Условия: смахивание подтверждено владельцем и не выводится из `app_launch`; отладчик не использовался; iPhone 14 Pro, iOS 27.3.1 (24C101), LTE и зарядка. Глобальное/индивидуальное «Обновление контента», блокировка и энергосбережение — неизвестны, обозначены явно, не блокер.
- Артефакты: `/private/var/folders/f0/my0p3wrx0xs2mpz8qg6234200000gn/T/opencode/finance-stage22-run10-v2-iphone14pro/` — исходный журнал, `H2-journal-S-to-latest.json`, `H2-analysis.json`.
- Вердикт: **V2 PASS**, дефектов нет. **H3 разрешён к выдаче**. H3 и V3 — NOT_RUN до действий владельца.

### Опыт владельца H3 (2026-12-25): заявлен, ожидает автоматический V3

- Штатный «Экспорт копии в „Файлы“»: алерт «Копия сохранена» в 11:18 (снимок владельца), файл `financepoc-backup-20261225-111833.json`; имя новое, страховочная копия H0 не перезаписана.
- Файл предоставлен на Mac: `/Users/sergeyluzhin/Downloads/financepoc-backup-20261225-111833.json` (путь сообщил владелец; JSON вручную не открывался и не сверялся).
- UI при экспорте (снимок): баланс 2 978,48 ₽, метка `BA9E159C-A64E-4C38-8F2E-2AF3BD7CAE94`, сборка 1.0 (22); видны расходы 200,00 ₽ 09:07 (`8122E6BC-…`), 12,34 ₽ 10:53 (A `7DAFF495-…`), 12,34 ₽ 11:11 (B `240AE5BA-…`).
- Далее: V3 автоматически (`stage-tester`, прогон 11) по 267:1 — по файлу и журналу через `devicectl` (`backup_saved`); после PASS — D1 (`docs/POC.md` §§4–6, `project-context.md`), F1, D2.

### Прогон 11 — V3 (stage-tester): PASS, D1 разрешён

- Ревизия `stage-22-v4`; исходники и тесты не менялись, цикл не расходован (2/2). Прежние ветки не повторялись.
- Использован именно новый файл телефона `/Users/sergeyluzhin/Downloads/financepoc-backup-20261225-111833.json` (4706 байт, создан/изменён `2026-12-25T11:18:33+0300`, SHA-256 совпадает с закрытой рабочей копией); копия H0/U4 и снимок App Group как замена не использовались.
- Журнал через `devicectl` (без запуска приложения и управления UI): непрерывность с прогоном 10 — пересечение 199 записей, одна новая: `backup_saved` в `08:18:33Z` = `11:18:33 MSK` с точным именем файла.
- Файл: `formatVersion=1`, `exportedAt=2026-12-25T08:18:33Z`; `snapshot.testEvent` — B `240AE5BA-…`, D `08:11:51Z`, `processedAt=08:13:14Z`, pending отсутствует.
- 29 расходов, все ID уникальны; A `createdAt=07:53:58Z` (= `10:53:58 MSK`) и B `08:11:51Z` (= `11:11:51 MSK`) по одному разу, по 1234 коп.; контрольный расход H0 `8122E6BC-…` один раз, 20000 коп.
- Относительно базы после H0: 27→29 расходов (+2), баланс 300316→297848 коп. (−2468); пересчёт `1000000 − Σ amountMinor = 297848` = 2 978,48 ₽; расход H0 повторно не учитывался. Метка `BA9E159C-A64E-4C38-8F2E-2AF3BD7CAE94`.
- Контрольный набор (метка, начальный остаток, все ID/суммы/даты, баланс, событие B, сборка 1.0 (22), привязка P1) сохранён локально с правами `600`: `/Users/sergeyluzhin/Downloads/financepoc-stage22-control-set.json`. Доказательства отдельно: `/private/var/folders/f0/my0p3wrx0xs2mpz8qg6234200000gn/T/opencode/finance-stage22-run11-v3-iphone14pro/` (`phone-export.json`, `device-diagnostics-log.json`, `H3-journal-A-to-backup.json`, `V3-analysis.json`).
- Вердикт: **V3 PASS**, дефектов нет. **D1 разрешён `stage-executor`**, затем независимая **F1** и оформление D2. P1 прогона 7 актуален, новой установки нет; к ожиданию истечения переходить только после итогового F1.

### D1 (stage-executor, 2026-12-25): матрица v4 связана с доказательствами

- Автоматические проверки (агент): B1/B2, T1 309/309 и A01–A13 (прогон 4), R1–R3 (прогоны 4, 6), U1–U2 (прогон 6), U3–U4 (прогон 8), V0 (прогон 8), V1 (прогон 9), V2 (прогон 10), V3 (прогон 11), P1 (прогон 7).
- Точечные действия владельца (жесты, не анализ): H0 (установка поверх, страховочная копия, контрольный расход), H1 (опыт A: назначить → Home → открыть после срока), H2 (опыт B: назначить → смахнуть карточку → открыть после срока), H3 (экспорт копии и передача одного файла на Mac). Анализ журнала, расчёты и сверки владельцу не поручались.
- `docs/POC.md`: §4 — строка POC-11, часть 2 PASS; §5 — факт запуска, границы наблюдения и решение сохранить идемпотентную догоняющую обработку; §6 — подраздел POC-11 часть 2 с отдельными строками обоих опытов, автоматической частью, экспортом и контрольным набором.
- `project-context.md` → «Сборка и проверки»: постоянная граница проверок (агент автоматизирует доступные проверки и анализ; владелец выполняет только незаменимые точечные действия на iPhone).
- Контрольный набор и артефакты: пути в сводке «Прогон 11»; журнал этапа — сводки прогонов 1–11 и разделы «Опыт владельца H0/H1/H2/H3».

### Прогон 12 — F1 (stage-tester): FAIL, две документационные неточности; исправлены исполнителем

- Ревизия `stage-22-v4`; исходники и тесты не менялись; цикл не расходовался. Доказательства полны по всем ID матрицы v4 (B1/B2, T1 309/309 и 18/18 обязательных методов, R1–R3, U1–U4, H0–H3, V0–V3, P1, D1; A14 неприменим); жесты владельца отделены от автоматических V0–V3; контрольный набор (права `600`, SHA-256 источника, `formatVersion=1`, `exportedAt`, 29 расходов, баланс 297848 коп., событие B) совпадает с новой телефонной копией; привязка к P1 прогона 7 корректна; технические источники предшествуют D1 и после прогонов 4/6 не менялись; новых сборок и автотестов не требуется.
- Дефект **S22-F1-01 (P2, документация)**: в записи H0 (`stages/stage-22.md`, строка контрольных значений) ID транскрибирован как 35-символьный `7654846D-0FFC-4EA1-B0FB-51F04A5625F`; фактический ID — `7654846D-0FFC-4EA1-B0FB-51F04A45625F` (36 символов, внешняя копия и журналы этапов 13/19). Ошибка транскрипции, не потеря данных.
- Дефект **S22-F1-02 (P2, документация)**: `docs/POC.md` §6 и `project-context.md` утверждали чтение «состояния» устройства через `devicectl`; фактически прочитан только `Documents/diagnostics-log.json` (`app-state.json` App Group отклонён политикой, `error 11007`), итоговое состояние получено из переданной на Mac внешней копии.
- Исправления (исполнитель, без расходования цикла): ID в записи H0 исправлен с пометкой об отклонении; формулировка `devicectl` в `docs/POC.md` и `project-context.md` сужена до диагностического журнала с указанием источника итогового состояния (внешняя копия); постоянная граница участия владельца не менялась.
- Регрессия: повторить только F1 по исправленным строкам и полноте ссылок (прогон 13); новых автотестов и расходования цикла исправлений не требуется.
- Ограничения этапа (F1): фоновый запуск не наблюдался в обоих окнах; «Обновление контента», блокировка и энергосбережение неизвестны; симулятор не имеет `BGTaskScheduler`; журнал ограничен 200 записями; прямой доступ к App Group на iPhone недоступен. Это не гарантия фоновой доставки и не дефекты реализации.
- D2: NOT_RUN — до устранения S22-F1-01/S22-F1-02 и повторного итогового F1 PASS.

### Прогон 13 — F1 (stage-tester): итоговый PASS этапа 22

- Ревизия `stage-22-v4`; ограниченный повтор F1; исходники и тесты не менялись, сборки и автотесты не повторялись, цикл не расходовался; `git diff --check` чист.
- **S22-F1-01 закрыт**: `stages/stage-22.md:353` содержит фактический 36-символьный ID `7654846D-0FFC-4EA1-B0FB-51F04A45625F`, совпадающий с внешней копией, `stages/stage-13.md:237` и `stages/stage-19.md:142`; прежняя транскрипция явно отмечена.
- **S22-F1-02 закрыт**: `docs/POC.md:392` точно различает чтение `Documents/diagnostics-log.json` через `devicectl`, отказ доступа к App Group (`error 11007`) и итоговое состояние из внешней копии на Mac; `project-context.md:40` ограничен диагностическим журналом и разбором копий, без истории и результатов в карте.
- Подтверждены: полнота ссылок и отсутствие новых неточностей в записи H0, `docs/POC.md` §§4–6 и `project-context.md`; граница участия владельца не изменилась; выводы прогона 12 в силе — B1/B2, T1 309/309 и A01–A13, R1–R3, U1–U4, H0–H3, V0–V3, P1, D1 закрыты доказательствами, A14 неприменим; жесты владельца отделены от автоматического анализа; технические доказательства актуальны.
- Контрольный набор `/Users/sergeyluzhin/Downloads/financepoc-stage22-control-set.json`: права `600`, состав и привязка к P1 прогона 7, содержимое соответствует телефонной копии. Открытых дефектов нет.
- Ограничения: фоновый запуск не наблюдался в обоих окнах; часть системных настроек неизвестна; симулятор не имеет `BGTaskScheduler`; журнал ограничен 200 записями; прямой доступ к App Group на iPhone недоступен. **PASS подтверждает этап, не гарантию фоновой доставки.**
- Вердикт: **итоговый PASS этапа 22**. D2 разрешён.

### D2 (stage-executor, 2026-12-25): итог и переход

- Этап 22 завершён после итогового F1 PASS (прогон 13). Циклы 2/2; открытых дефектов нет: S22-01–S22-03 закрыты, S22-04 снят, S22-F1-01/S22-F1-02 закрыты.
- Итог по поручению владельца 2026-12-25 (агент проверяет автоматически, владелец — только незаменимые точечные действия): техническая часть v3 (B1/B2, T1 309/309, A01–A13, R1–R3) + дополнение v4 (U3/U4, V0–V3, P1) + точечные действия владельца (H0–H3). Прежняя инструкция H1 отозвана.
- Оба опыта: запрос `BGTaskScheduler` на устройстве реально отправлен (Q по обоим ID); фоновый запуск в окнах не наблюдался (допустимо, не SLA); идемпотентная догоняющая обработка при активации сработала ровно один раз по каждому ID; экспорт и контрольный набор подтвердили состояние (29 расходов, баланс 2 978,48 ₽, метка `BA9E159C-…`).
- Ссылки: доказательства — `stages/stage-22.md` (сводки прогонов 4, 6–13 и разделы «Опыт владельца H0/H1/H2/H3»); контрольный набор — `/Users/sergeyluzhin/Downloads/financepoc-stage22-control-set.json` (права `600`); P1 — прогон 7 (профиль приложения до `2026-12-27T09:37:56Z`, расширения до `2026-12-27T09:37:59Z`, UTC).
- Переход: этап 23 (обновление после истечения подписи) — со ссылками на контрольный набор V3 и P1; не начинать без отдельного `/execute-stage`.
