# Этап 17 — Быстрый расход из виджета · POC-06

План составлен: 2026-12-20 (stage-planner). Исполнитель: субагент-исполнитель этапа + пользователь (обязательное участие — **вся ручная фаза на физическом iPhone**: установка, тапы по виджету, наблюдение форм и журнала). Агент ручные проверки на устройстве выполнять не может.

## Текущее продолжение — исправление кнопки, итерация 3, `in_progress`

**Пользователь о 1.0 (13): «Открывается только приложение».** Форма не появилась; кнопку нужно исправить. Состояние приложения, журнал и причина отказа неизвестны. Не ждать уточнений для начала исправления. На 1.0 (12) ссылка подтверждена без регистрации схемы; исходная кнопка запустила приложение без формы, в журнале только `app_launch` (§14.1). Это не данные журнала сборки 13. Дерево чистое по сообщению главного агента; проверить перед правками.

1. Выполнить план исправления ниже, затем §§6.4–6.6 на новой сборке. Не менять архитектуру, маршрут ссылки, раскладку, подпись, модель данных, снимок и публичные контракты. §§1–5, 6.0–6.3 и 8–12 — исторический план, не задания для повторного выполнения.
2. По ответу дополнить §§7 и 14, разделяя сборки, факт и ожидание. Если данных не хватает, запросить только пропущенные наблюдения. При отказе сохранить точные симптомы, не начинать новую переделку без решения пользователя.
3. До подтверждения оставить этап `in_progress`, `docs/POC.md` не менять. После проверок согласовать итог POC-06 с пользователем, оформить матрицу и раздел 6 протокола, обновить версию документа и контрольные документы. `completed` — только при выполнении критериев и обязательных проверок. Этап 18 не начинать.

**Текущий путь в коде.** `FinancePOCWidget/TestWidgetView.swift`: `Button(intent:)` отдельно от `.widgetURL`. `OpenQuickExpenseWidgetIntent.swift`: `perform()` вызывает `try? markerStore.writeMarker()`; `WidgetLaunch.swift`: `WidgetLaunchMarkerStore` хранит `widget-launch-marker.json` в App Group и пытается удалить его при чтении. `FinancePOC/AppDelegate.swift`: `applicationDidBecomeActive` вызывает обработку маркера; `WidgetLaunchHandling.swift`: `consumeLaunchMarker` при наличии даты пишет событие и вызывает `QuickExpenseRouter.openQuickExpense()` (`QuickExpenseRouter.swift`); общая форма — `ContentView.swift`, публикация — `WidgetSnapshotPublisher.swift`. Доставка вызова активации и порядок записи/чтения на iPhone не доказаны; отсутствие события само по себе не устанавливает причину.

**Проверки.** `FinancePOC.xcodeproj/project.xcproj`: `FinancePOC` и `FinancePOCWidget` — 1.0 (13), iOS 27.0, Swift 5.0, `MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES`. Общая схема `FinancePOC` включает обе цели и `FinancePOCTests` (Debug). В `FinancePOCTests/WidgetLaunchTests.swift` уже есть Swift Testing `@Test` на однократное чтение, отсутствие маркера/контейнера, журнал и открытие формы. По `state.md` сборка, 201/201 тестов и повторная проверка `stage-tester` — `PASS`; при актуализации не запускались. При необходимости исполнитель сверяет доступные устройства и повторяет Build/Test в Xcode (§9: команды и назначения требуют проверки перед запуском). Автотесты не заменяют ручную фазу.

### Исправление для 1.0 (14)

1. **Проверить жизненный цикл.** В `FinancePOC/MyApp.swift` используется SwiftUI `App` с `WindowGroup` и `@UIApplicationDelegateAdaptor`, проект генерирует манифест сцен. Для сцен нельзя полагаться на `UIApplicationDelegate.applicationDidBecomeActive` как на сигнал активации. `ContentView.swift` уже вызывает `loadState()` в `.task`, а `refreshState()` — при переходе `scenePhase` в `.active`. Текущий `.onChange` не запрашивает начальное значение. Возможны пропуск активации и запись маркера уже после чтения. Это гипотезы, не установленная причина.
2. **Разделить компиляцию, не тип интента.** В `project.xcproj` файл `OpenQuickExpenseWidgetIntent.swift` уже входит в обе цели через `membership-exceptions`. Специального флага нет. Предлагается добавить только цели `FinancePOC` условие `SWIFT_ACTIVE_COMPILATION_CONDITIONS = $(inherited) FINANCEPOC_APP` для Debug и Release, сохранив унаследованный `DEBUG`. Установить `CURRENT_PROJECT_VERSION = 14` приложению и расширению. Не переносить роутер в расширение.
3. **Прямой путь.** В существующем `@MainActor perform()` сохранить `openAppWhenRun = true` и общий контракт. Под `#if FINANCEPOC_APP` вызвать новый метод `WidgetLaunchHandling` с подставляемыми журналом и роутером. По образцу `OpenQuickExpenseIntent.requestOpen(router:)` записать `widget_launch_requested` с «виджет-кнопка (интент)» и отличимым `resultText`, например `perform: app`, затем вызвать `router.openQuickExpense()` на `.shared`, без записи маркера. Ошибка журнала не должна блокировать форму. До `setUIReady(true)` запрос отложен; готовый UI открывает общую `.sheet`. Не сохранять расход из интента. Флаг различает бинарники, но не выбирает процесс, в котором iOS выполнит интент.
4. **Резерв только для расширения.** В `#else` оставить запись маркера App Group, без ссылок на типы приложения. Не потреблять остаток неудачного тапа сборки 13 как новый запрос: например, использовать для обеих сторон новое общее имя файла через существующий `fileName`, старый файл не читать. Вынести потребление из `AppDelegate.applicationDidBecomeActive` в одну точку SwiftUI: отдельный `.onChange(of: scenePhase, initial: true)` с проверкой `.active` в `ContentView`, не меняя существующий порядок загрузки и обновления состояния. Не дублировать обработку в делегате; не трогать уведомления и `performActionFor`. Для поздней записи предусмотреть ограниченную повторную проверку в рамках той же активной фазы с отменой при её завершении, прекращением после успеха и отбрасыванием просроченного маркера. Не вводить постоянный опрос. Проверить, что при обычном открытии после отмены или обновления не всплывает старая форма. Временное окно — мера против гонки, не гарантия доставки.
5. **Регрессия Swift Testing** в `FinancePOCTests/WidgetLaunchTests.swift`: заменить очистку реального App Group в `performReturnsResultWithoutThrowing` проверкой прямой ветви. Проверить фактическую связку `perform()` → запрос, изолировать и восстановить состояние `.shared` либо подставить зависимости без изменения контракта интента. Для нового обработчика использовать свежий `QuickExpenseRouter` и тестовый журнал: готовый UI, запрос до готовности, повторная готовность после закрытия, один журнал кнопки без ссылки, отсутствие повторной формы. Временный каталог и управляемое время для резервной ветви: свежий маркер один раз, поздняя запись, пропуск старого файла/просроченного запроса, отсутствие контейнера и отмена повторной проверки. Сохранить регрессию URL и тесты роутера.
6. **Проверить исполнителю** (планировщик команды не запускал): `xcodebuild -project FinancePOC.xcodeproj -target <цель> -configuration <конфигурация> -showBuildSettings` для обеих целей в Debug/Release — версия 14, флаг только в приложении. Собрать схему `FinancePOC` с расширением для iOS, проверить извлечение метаданных App Intents, выполнить все `FinancePOCTests` на доступном симуляторе через Test в Xcode. Параметры CLI и доступность назначения перепроверить. Зафиксировать результаты отдельно от 201/201 сборки 13, проверить `git diff --check`, получить независимый отчёт `stage-tester` по правилам проекта. Не более двух циклов исправлений и перепроверки.
7. **Приёмка на устройстве:** выполнить §§6.4–6.6. Если снова откроется только приложение, уточнить состояние и точные свежие строки журнала, отдельно проверить запоздалое открытие. Не считать доступность типа в двух целях доказательством выполнения `perform()` в приложении. При необходимости иного механизма доставки остановиться для согласования.

## 1. Цель и границы

**Цель (дословно из `plan.md`, этап 17):**
1. Проверить открытие общей формы по нажатию на виджет. Если поддерживается, отдельно проверить интерактивную кнопку через App Intent.
2. Проверить холодный запуск, возврат из фона, отмену и сохранение. При отсутствии App Groups испытать доступный маршрут запуска без показа суммы.

**Проверка (дословно):** «для каждого варианта отметить способ запуска, число форм и записей. Сохранение создаёт один расход; при наличии снимка итог совпадает с приложением. Различать переход по ссылке и работающую интерактивную кнопку».

**Примечание к п.2:** App Groups уже подтверждены рабочими на этапах 15–16 (POC-04 — PASS, физический iPhone, Personal Team; снимок читается виджетом, `WidgetSnapshotStore`). Ветка «при отсутствии App Groups» — **неприменима**; оба варианта запуска открывают общую форму этапа 10 без передачи и показа суммы (форма пустая, `prefill` не используется).

### Карта объёма этапа: (A) агент / (B) пользователь / (C) протокол

**(A) Что реализует агент (код + автотесты):**
- Вариант А — тап по виджету: `.widgetURL(...)` на содержимом виджета + обработка URL в приложении (`.onOpenURL` в `MyApp`) → существующий роутер `QuickExpenseRouter` (отложенный запрос этапа 10 переиспользуется как есть).
- Вариант Б — интерактивная кнопка: перевод `TestWidget` с `StaticConfiguration` на `AppIntentConfiguration` (kind не меняется) + `Button(intent:)` в содержимом виджета + приём запуска на стороне приложения (AppDelegate: `shortcutItem` в `didFinishLaunchingWithOptions` и `performActionFor`) с журналированием фактического типа (инструментализация неопределённости §3.2).
- Единый источник URL/идентификаторов (общий файл с membership-exceptions — прецедент `WidgetKind.swift` этапа 15).
- Новая константа журнала `widget_launch_requested` — различает «виджет-ссылка» и «виджет-кнопка (интент)» в журнале (требование «различать переход по ссылке и работающую интерактивную кнопку»).
- Bump `CURRENT_PROJECT_VERSION` 11 → 12 обоим таргетам (правило этапа 09: установка поверх).
- Модульные автотесты (разбор URL, отрицательные сценарии, запрос роутеру, тип шортката, контракт интента) + регрессия существующих 185 тестов.

**(B) Что проверяет пользователь на iPhone (пошагово — §6):** установка 1.0 (12); тап по виджету при убитом приложении и при свёрнутом; интерактивная кнопка (если отрисовалась и сработала) — те же состояния; отмена; сохранение; сверка числа форм, числа записей, журнала и снимка; фиксация наблюдений дословно.

**(C) Как фиксируется результат (§7 → `docs/POC.md`):** после подтверждений пользователя — строка POC-06 матрицы раздела 4 + запись раздела 6 «POC-06 …» (по форме существующих записей) + шапка версии 0.8 → 0.9. Итоговую формулировку статуса выбирает пользователь (прецеденты POC-02/03/05: «PASS», «PASS + «Ограничения»», «Частично: часть 1 …»). До подтверждения `docs/POC.md` не изменяется.

### Границы (что НЕ входит в этап 17)
- Замеры реальных задержек WidgetKit, серии изменений, `.atEnd` — **этап 18** (POC-15).
- Запуск с экрана блокировки, Control Center — **этап 19** (POC-09).
- Изменение текстов/раскладки виджета из этапа 16 (`WidgetText.bodyText(snapshotState:)` не трогается; кнопка добавляется отдельно — см. риск §11.4 про место в `systemSmall`).
- Policy timeline `.never` (`TestWidgetProvider.swift` строка 20) — без изменений; после сохранения работает существующий publisher этапа 16.
- Публичные контракты `QuickExpenseRouter` (методы не меняются, используется существующий `openQuickExpense()`), `Expense`/`ExpenseStore`/`AppStateStore`/`Backup*`, интенты `OpenQuickExpense*`/`SaveQuickExpense*` (сигнатуры не трогаются), формат снимка `WidgetSnapshot`, entitlements, `REGISTER_APP_GROUPS`, значение `kind`, схема `FinancePOC` — без изменений.
- Регистрация URL-схемы в Info.plist — **не включается в этот этап по умолчанию**: гипотеза «`widgetURL` работает без `CFBundleURLTypes`» проверяется ручной фазой (§6); если не подтверждается — способ регистрации при `GENERATE_INFOPLIST_FILE = YES` требует отдельной проверки и, вероятно, согласования с пользователем (§3.1 п.4, §11.1).
- Комментарии в коде запрещены, идентификаторы английские; никаких git add/commit/push (`AGENTS.md`). Не трогать `xcuserstate`, `.DS_Store`. Этапы 18+ не планировать.
- Симулятор и успешная сборка не доказывают поведение на устройстве (`plan.md`): интерактивность виджета проверяется только на iPhone; до подтверждения пользователя этап остаётся `in_progress`.

## 2. Факты из проекта (прочитаны планировщиком 2026-12-20)

### Проект и подпись — `FinancePOC.xcodeproj/project.xcproj` (JSON-формат Xcode 27.3)
- Таргеты: `FinancePOC` (`application`), `FinancePOCTests` (`bundle.unit-test`, `TEST_HOST` — приложение), `FinancePOCWidget` (`app-extension`).
- Приложение (строки 68–106): `GENERATE_INFOPLIST_FILE = "YES"` (строка 77) — **своего Info.plist у таргета приложения нет, в сгенерированном нет ключей `CFBundleURLTypes`** (grep по `FinancePOC/` не нашёл ни `onOpenURL`, ни регистрации схем); `CURRENT_PROJECT_VERSION = "11"` (строка 72); `IPHONEOS_DEPLOYMENT_TARGET = "27.0"` (строка 89); `SWIFT_VERSION = "5.0"`, `SWIFT_DEFAULT_ACTOR_ISOLATION = "MainActor"` (строка 101), `SWIFT_APPROACHABLE_CONCURRENCY = YES` (строка 100), `SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES` (строка 103 — каждый файл импортирует то, что использует).
- Расширение (строки 129–156): `GENERATE_INFOPLIST_FILE = "NO"` + `INFOPLIST_FILE = FinancePOCWidget/Info.plist` (строки 141–142); `CURRENT_PROJECT_VERSION = "11"` (строка 140); deployment target 27.0; MainActor-изоляция по умолчанию.
- Членство файлов (строки 31–47): folder-группа `FinancePOCWidget` → таргет `FinancePOCWidget`; `membership-exceptions` — `WidgetKind.swift`, `WidgetSnapshot.swift`, `WidgetText.swift` включены в таргет приложения. Folder-группа `FinancePOC` → таргет `FinancePOC` (строка 17) — новые файлы приложения членятся автоматически. **Новый общий файл этапа (см. §3.3) потребует новой записи в `membership-exceptions`** — CLI-рецепт этапов 15–16: `xcodeproj group include <file> --group FinancePOCWidget --target FinancePOC`.
- Проектный уровень: `DEVELOPMENT_TEAM = "KGDQ4LAGJX"` (строка 193). Схема `FinancePOC` (`xcshareddata/xcschemes/FinancePOC.xcscheme`) — единственная; новых таргетов нет, правки схемы не требуются.

### Код: роутер и маршруты открытия формы
- `FinancePOC/QuickExpenseRouter.swift` (строки 9–58): `@Observable final class QuickExpenseRouter`, `static let shared`; `openQuickExpense()` — при `isUIReady` открывает форму, иначе ставит отложенный запрос (`hasPendingRequest`); `setUIReady(_:)` — выполняет отложенный запрос один раз; `openQuickExpense(prefill:)`; `isFormPresentedBinding()`; `closeForm()`. Механизм отложенного запроса **покрывает холодный запуск и возврат из фона без изменений** (этап 10, контракты не трогаются).
- `FinancePOC/ContentView.swift`: `quickExpenseRouter = QuickExpenseRouter.shared` (строка 5); `quickExpenseRouter.setUIReady(store != nil)` при загрузке состояния (строка 202); кнопка «+» вызывает `openQuickExpense()` (строка 314); `.sheet(isPresented: quickExpenseRouter.isFormPresentedBinding())` с `AddExpenseSheetView` (строки 321–341).
- `FinancePOC/MyApp.swift` (строки 1–11): `@main`, `WindowGroup { ContentView() }`, `@UIApplicationDelegateAdaptor(AppDelegate.self)`. **Обработчиков URL нет** — `.onOpenURL` добавляется (минимальное изменение `MyApp`).
- `FinancePOC/AppDelegate.swift` (строки 4–31): `didFinishLaunchingWithOptions` (назначает delegate уведомлений); `userNotificationCenter`-колбэки; статический хелпер `eventId(from:)`. **Обработчиков `shortcutItem` нет** — добавляются (§3.2).
- `FinancePOC/OpenQuickExpenseIntent.swift`: `openAppWhenRun = true`, `@MainActor static func requestOpen(router:)` — вызывает `router.openQuickExpense()`; протестирован (`OpenQuickExpenseIntentTests.swift`: контракт + маршрутизация через свежий роутер, `@Suite(.serialized)` для `.shared`-тестов).
- `FinancePOC/DiagnosticLog.swift`: `DiagnosticEvent` — константы `appLaunch/expenseSaved/saveFailed/.../widgetSnapshotSaved/widgetTimelineReloadRequested` (строки 20–33); `DiagnosticLaunchSource` — `.xcode/.icon/.unknown`; `FileDiagnosticLogStore(directoryURL:)`, retention 200.

### Код: виджет
- `FinancePOCWidget/TestWidget.swift` (строки 4–14): `kind = WidgetKind.test`; **`StaticConfiguration`**; `supportedFamilies([.systemSmall])`; `configurationDisplayName("Тестовый виджет FinancePOC")`.
- `FinancePOCWidget/TestWidgetProvider.swift`: `TestWidgetEntry { date, body }` (строки 4–7); `getTimeline` — policy `.never` (строка 20), чтение через `WidgetSnapshotStore`.
- `FinancePOCWidget/TestWidgetView.swift` (строки 4–16): `Text(entry.body)` + `containerBackground` — **интерактивных элементов нет**; `.widgetURL` и `Button(intent:)` добавляются сюда (или в обёртку — на исполнителя).
- `FinancePOCWidget/WidgetKind.swift`: `WidgetKind.test = "FinancePOCWidgetTest"` — единый источник kind; **значение kind не меняется** (размещённый виджет пользователя сохраняет размещение).
- `FinancePOCWidget/WidgetSnapshot.swift`: `WidgetSharedStorage.appGroupIdentifier = "group.com.sergeyluzhinpersonalteam.FinancePOC"`; `containerURL()` — App Groups подтверждены рабочими (этапы 15–16).
- `FinancePOCWidget/FinancePOCWidgetBundle.swift`: `@main`, один виджет `TestWidget()`.
- `FinancePOC/WidgetSnapshotPublisher.swift` (этап 16): публикация снимка + reload после сохранения формы/интента — используется для сверки «итог совпадает с приложением» без изменений.

### Тесты
- `FinancePOCTests/` — 16 файлов, **185 тестов** (PASS на iPhone 18 Pro / iOS 27.3, 2026-12-20). Практика: Swift Testing (`import Testing`, `@testable import FinancePOC`, `@Test`/`#expect`, `@Suite(.serialized)` при работе с `QuickExpenseRouter.shared`), DI через init-параметры, временные каталоги, фейки-протоколы.
- `QuickExpenseRouterTests.swift` — 8 тестов роутера (отложенный запрос, однократность, игнор при открытой форме). `OpenQuickExpenseIntentTests.swift` — контракт + маршрутизация (4 теста). `SaveQuickExpenseIntentTests.swift` — 16 тестов (контракт интента — прецедент для тестов нового интента).
- Тестовый таргет видит код приложения (`@testable import FinancePOC`) и общие файлы через `membership-exceptions` (`WidgetSnapshotPublisherTests` и др.).

### Состояние репозитория и устройства
- `state.md` (2026-12-20): HEAD `1eccda9` (этап 15 закоммичен пользователем); изменения этапа 16 **не закоммичены** — исполнитель на шаге 0 фиксирует факт (`git status`, `git log -1`) и сообщает о расхождениях; работа пользователя не перезаписывается.
- На iPhone установлена сборка **1.0 (11)** с размещённым малым виджетом (этапы 14–16). Этап 17 ставит **1.0 (12)** поверх (приложение не удалять; данные должны пережить установку — правило этапа 09).
- Профиль Personal Team: истечение **2026-12-27T09:37:56Z** (`state.md`); ручная фаза — в окне. При переустановке дата может быть пересоздана — фиксировать фактическую (правило этапа 09).
- Устройство (по `docs/POC.md` строки 82–85): iPhone 14 Pro (iPhone15,2), iOS 27.0 (24A437); Mac — MacBook Pro (Mac14,9), macOS 27.3 (26C62), Xcode 27.3 (27C47), iOS SDK 27.3.

### Требования `docs/POC.md`
- Матрица раздела 4, строка POC-06 (строка 50): «Интерактивность виджета | Запустить действие быстрого расхода из виджета; сделать сохранение | Открыта форма или поддержанный сценарий; одна запись и согласованные данные | **Не проверено**».
- Раздел 6 (строки 103–112): для каждого опыта — PASS/PARTIAL/FAIL/BLOCKED, условия, шаги, ожидание/факт, фактическое время, ошибки, доказательство (демо-данные), последствия. Итоговый статус выбирает пользователь (прецеденты POC-02/03/05/08/10).
- Шапка версии: 0.8 (строка 3) → 0.9 после внесения POC-06 (прецедент 0.7→0.8 этапа 16).

### Внешние факты (по документации; веб-поиск планировщику недоступен — 403; **не доказательство для проекта**, проверить исполнителем компилятором/сборкой/ручной фазой)
- `widgetURL(_:)` (SwiftUI/WidgetKit, iOS 14+): задаёт URL, активируемый при нажатии на виджет; работает и с `StaticConfiguration`. **Гипотеза:** кастомная схема НЕ требует регистрации `CFBundleURLTypes` в Info.plist, т.к. виджет — часть того же приложения и запуск обрабатывает WidgetKit/SpringBoard. Не проверено — это один из экспериментов этапа (§6.1); план Б — регистрация (§3.1 п.4).
- `AppIntentConfiguration` (WidgetKit, iOS 17+): конфигурация виджета с поддержкой интерактивности; инициализатор `AppIntentConfiguration(kind:intent:provider:content:)`, где `intent` — тип, соответствующий `AppIntentConfigurationIntent`. `Button(intent:)` внутри интерактивного виджета выполняет App Intent. Deployment target проекта 27.0 — доступность API не ограничена версией. Точные сигнатуры/требования к `TimelineEntry` (возможно, `Codable`) — проверить компилятором (§11).
- `UIApplicationLaunchOptionsKey.shortcutItem` / `application(_:performActionFor:shortcutItem:)` (UIKit): классический мост запуска приложения через ярлык/интент с уведомлением приложения о типе (`UIApplicationShortcutItem.type`). Поведение при запуске App Intent с `openAppWhenRun = true` из кнопки интерактивного виджета (в каком процессе исполняется `perform()`, какой тип приходит) — **не подтверждено**; этап 17 измеряет это на устройстве (§3.2, §6.4).

## 3. Решения этапа 17

### 3.1 Вариант А — тап по виджету (`widgetURL` → deep link → роутер)

1. **Единый источник URL — новый общий файл `FinancePOCWidget/WidgetLaunch.swift`** (таргет расширения по folder-группе + включение в таргет приложения через `membership-exceptions`; прецедент `WidgetKind.swift`, этап 15 §3.3). Эскиз (точная форма — на исполнителя; требования обязательны):

```swift
import Foundation

enum WidgetLaunch {
    static let urlScheme = "financepoc"
    static let quickExpenseHost = "quick-expense"

    static var quickExpenseURL: URL {
        URL(string: "\(urlScheme)://\(quickExpenseHost)")!
    }

    static func isQuickExpenseRequest(_ url: URL) -> Bool {
        url.scheme == urlScheme && url.host == quickExpenseHost
    }
}
```

   Инварианты: одна константа схемы/пути; обе стороны (виджет и приложение) ссылаются на неё; literal `financepoc://quick-expense` зафиксирован тестом (регрессия расхождения виджет↔приложение). Схема/путь — предложение; исполнитель может уточнить (инвариант: схема уникальна, не пересекается с чужой; имя на английском).
2. **Виджет:** в `TestWidgetView` (или обёртке контента) добавить `.widgetURL(WidgetLaunch.quickExpenseURL)`. Работает и с текущим `StaticConfiguration`, и после перевода на `AppIntentConfiguration` (§3.2) — тап вне кнопки = ссылка.
3. **Приложение:** в `MyApp` добавить `.onOpenURL` к `WindowGroup`, делегирующий в хелпер `WidgetLaunchHandling` (§3.4). Cold launch: URL доставляется после запуска; роутер этапа 10 откладывает запрос до готовности UI (механизм уже протестирован — `QuickExpenseRouterTests`); возврат из фона: `onOpenURL` срабатывает у работающего приложения. **Изменений в `QuickExpenseRouter` нет.**
4. **Регистрация `CFBundleURLTypes` — вне объёма по умолчанию.** Гипотеза: не требуется (§2, внешние факты). Если ручная фаза покажет, что тап не запускает приложение: зафиксировать дословно (результат-ограничение платформы — допустимый результат `plan.md`); способ добавления массивного ключа в генерируемый Info.plist (`GENERATE_INFOPLIST_FILE = YES`; `INFOPLIST_KEY_*`-настройки не выражают массивы) — **требует отдельной проверки исполнителем и, вероятно, согласования с пользователем** (возможная замена на реальный `INFOPLIST_FILE` таргета приложения — нетривиальное изменение конфига; без согласования не выполняется).

### 3.2 Вариант Б — интерактивная кнопка (`AppIntentConfiguration` + `Button(intent:)`)

1. **Перевод `TestWidget` с `StaticConfiguration` на `AppIntentConfiguration`** (`kind: WidgetKind.test` — значение не меняется; размещение пользователя сохраняется по kind). Риск: смена типа конфигурации у размещённого виджета может дать устаревшее/пустое состояние после установки — ручная фаза проверяет отображение сразу (§6.0); фолбэк — пользователь переразмещает виджет из галереи (наблюдение фиксируется); план Б-2 — отдельный второй виджет с новым kind (информационный нетронут; пользователь добавляет новый из галереи) — только если перевод сломал размещение и переразмещение не помогло.
2. **Конфигурационный интент — новый файл `FinancePOCWidget/TestWidgetConfigurationIntent.swift`** (только таргет расширения; membership-exceptions не нужны): минимальный тип `TestWidgetConfigurationIntent: AppIntentConfigurationIntent` (title «Тестовый виджет FinancePOC», `openAppWhenRun = false`). Точный состав требований протокола — по компилятору.
3. **Интент кнопки — новый общий файл `FinancePOCWidget/OpenQuickExpenseWidgetIntent.swift`** (таргет расширения + `membership-exceptions` в таргет приложения — тип должен резолвиться в обоих бинарниках):

```swift
import AppIntents

struct OpenQuickExpenseWidgetIntent: AppIntent {
    static var title: LocalizedStringResource = "Быстрый расход из виджета"
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        .result()
    }
}
```

   `perform()` — намеренно no-op: файл компилируется в оба таргета, поэтому не может ссылаться на типы приложения (`QuickExpenseRouter` и т.п.). Реакцию приложения обеспечивает п.4. Интент не участвует в «Командах» как конфигурация и не дублирует `OpenQuickExpenseIntent` (тот остаётся нетронутым).
4. **Приём запуска на стороне приложения — `AppDelegate`** (минимальное изменение):
   - `didFinishLaunchingWithOptions`: извлечь `launchOptions?[.shortcutItem] as? UIApplicationShortcutItem` → передать `type` в хелпер (§3.4).
   - `application(_:performActionFor:shortcutItem:completionHandler:)`: тот же хелпер (теплый запуск); `completionHandler(true)`.
   - **Инструментализация неопределённости:** хелпер журналирует ПОЛУЧЕННЫЙ тип в любом случае (узнал — открыл форму; не узнал — только запись). Если система пришлёт иной тип (имя типа интента с неймспейсом/без — поведение не подтверждено), ручная фаза дословно снимет фактический тип из журнала, и константа сверки корректируется исполнителем (открытый вопрос §12). Если приложение вообще не запустилось — в журнале пусто; фиксируется как наблюдение.
5. **Кнопка в `TestWidgetView`:** `Button(intent: OpenQuickExpenseWidgetIntent())` с подписью «Быстрый расход» (подпись — решение исполнителя; инвариант: русская, без идентификаторов). Визуальная отрисовка кнопки ≠ работа интента: критерий «работает» — запись журнала `widget_launch_requested` («виджет-кнопка (интент)») + открытая форма (ручная фаза §6.4).
6. **План Б при неработающем шорткат-механизме** (фиксируется как результат; итерация — по решению пользователя): `perform()` пишет маркер запуска в App Group-контейнер (`WidgetSharedStorage.containerURL()`, отдельный файл, consumption-once), приложение читает маркер при активации (`ContentView` уже имеет refresh по активации). Механизм детерминирован и тестируем, но добавляет файл состояния — вне объёма первого прогона.
7. **Что проверить компилятором (открытые технические риски, §11.3):** требования `AppIntentConfiguration` к `TimelineEntry` (возможно, `TestWidgetEntry` нужно сделать `Codable` — поля `date`/`body` уже кодированы); точный протокол `AppIntentConfigurationIntent`; поведение `.widgetURL` внутри интерактивного виджета.

### 3.3 Общие файлы и членство

| Файл | Таргет(ы) | Изменение проекта |
|---|---|---|
| `FinancePOCWidget/WidgetLaunch.swift` (новый) | расширение + приложение | `membership-exceptions` (CLI `xcodeproj group include`) |
| `FinancePOCWidget/OpenQuickExpenseWidgetIntent.swift` (новый) | расширение + приложение | `membership-exceptions` (CLI) |
| `FinancePOCWidget/TestWidgetConfigurationIntent.swift` (новый) | только расширение | автоматически (folder-группа) |
| `FinancePOC/WidgetLaunchHandling.swift` (новый) | только приложение | автоматически (folder-группа) |
| `FinancePOCTests/WidgetLaunchTests.swift` (новый) | только тесты | автоматически (folder-группа) |

Протокол неудачных попыток CLI — как на этапах 15–16: две неудачные попытки → откат собственных правок `project.xcproj` → план Б (константы в существующем общем файле `WidgetSnapshot.swift`) / сообщение пользователю с GUI-инструкцией.

### 3.4 Хелперы и журнал (приложение)

Новый файл **`FinancePOC/WidgetLaunchHandling.swift`** (таргет приложения):

```swift
import Foundation

enum WidgetLaunchHandling {
    static let widgetButtonShortcutType = "OpenQuickExpenseWidgetIntent"

    static func handleURL(
        _ url: URL,
        diagnostics: any DiagnosticLogPersisting,
        router: QuickExpenseRouter = .shared
    ) {
        guard WidgetLaunch.isQuickExpenseRequest(url) else { return }
        appendEntry(event: DiagnosticEvent.widgetLaunchRequested, availability: "виджет-ссылка", resultText: url.absoluteString, diagnostics: diagnostics)
        router.openQuickExpense()
    }

    static func handleShortcutType(
        _ type: String,
        diagnostics: any DiagnosticLogPersisting,
        router: QuickExpenseRouter = .shared
    ) {
        let recognized = type == widgetButtonShortcutType
        appendEntry(event: DiagnosticEvent.widgetLaunchRequested, availability: "виджет-кнопка (интент)", resultText: recognized ? type : "неизвестный тип \(type)", diagnostics: diagnostics)
        if recognized {
            router.openQuickExpense()
        }
    }

    private static func appendEntry(...) { /* FileDiagnosticLogStore-паттерн: loadEntries + suffix(retentionLimit) + saveEntries — как SaveQuickExpenseIntent.appendDiagnostic (строки 147–162) */ }
}
```

- Вызовы: `MyApp` — `.onOpenURL { url in WidgetLaunchHandling.handleURL(url, diagnostics: FileDiagnosticLogStore(directoryURL: ...)) }`; `AppDelegate` — оба колбэка с `shortcutItem.type`. `FileDiagnosticLogStore(directoryURL:)` создаётся на месте (прецедент `SaveQuickExpenseIntent.perform`, строки 30–34); `router` — параметр со значением `.shared` для тестируемости (прецедент `OpenQuickExpenseIntent.requestOpen`).
- Новая константа в `DiagnosticEvent` (`FinancePOC/DiagnosticLog.swift`, строки 20–33): `widgetLaunchRequested = "widget_launch_requested"` (практика этапов 13/15/16). `resultText` различает механизмы: «виджет-ссылка» (URL) и «виджет-кнопка (интент)» (тип шортката; при неизвестном типе — фактическое значение для отладки §3.2 п.4).
- Неизвестные URL молча игнорируются (паритет поведения роутера/уведомлений); неизвестный тип шортката — только запись журнала (намеренно: инструментализация).
- Число форм/записей: `openQuickExpense()` сам не создаёт запись и игнорируется при открытой форме (гарантии роутера этапа 10, тесты есть) — критерий «одно открытие = одна форма» выполняется существующим механизмом.

### 3.5 Версия проекта
- `CURRENT_PROJECT_VERSION` `"11"` → `"12"` обоим таргетам (`project.xcproj` строки 72, 140) через CLI `xcodeproj` (прецеденты 15–16). Значения совпадают (правило этапа 14). `MARKETING_VERSION = "1.0"` — без изменений. Сборка на iPhone: **1.0 (12)**.

### 3.6 Что НЕ меняется (границы контрактов)
- `QuickExpenseRouter` (методы и семантика), `NotificationEventRouter`, `LocalNotificationCoordinator`, `OpenQuickExpenseIntent`, `OpenQuickExpensePrefilledIntent`, `SaveQuickExpenseIntent` (сигнатуры), `Expense`/`ExpenseStore`/`ExpenseFormModel`, `AppStateSnapshot`/`AppStatePersisting`/`FileAppStateStore`, `Backup*`, `DiagnosticEntry` (добавляется одна константа события — практика этапов 06/13/15/16).
- `WidgetSnapshot` (version 1), `widget-snapshot.json`, `WidgetSnapshotPublisher`, entitlements, `REGISTER_APP_GROUPS`, значение `kind`, `configurationDisplayName`, policy `.never`, `TestWidgetProvider.getTimeline`, схема `FinancePOC`, `FinancePOCWidget/Info.plist`.
- `WidgetText.bodyText(snapshotState:)` — формат «Изм. №N · время»/баланс/метка (тесты этапа 16) не затрагиваются.

## 4. Связанные файлы

| Файл | Роль в этапе 17 |
|---|---|
| `plan.md` | Требования этапа 17 и проверка («способ запуска, число форм и записей», «один расход», «различать ссылку и кнопку»), правила статусов и iPhone-доказательств |
| `AGENTS.md` | Язык, идентификаторы, запрет комментариев, минимальные изменения, запрет git-коммитов |
| `state.md` | Checkpoint после этапа 16 (профиль до 2026-12-27T09:37:56Z; этап 16 не закоммичен); исполнитель обновляет после этапа |
| `stages/stage-17.md` | Этот файл: §§1–12 план; §7 — временное место данных POC-06 до внесения в протокол; §§13–14 — отчёты |
| `FinancePOC.xcodeproj/project.xcproj` | Изменение: bump `CURRENT_PROJECT_VERSION` 11 → 12 обоим таргетам; два новых файла в `membership-exceptions` (§3.3). Правки — CLI `xcodeproj`; протокол неудачных попыток — §3.2 этапа 15 |
| `FinancePOCWidget/WidgetLaunch.swift` | **Новый общий файл**: `WidgetLaunch` — URL запуска и разбор (§3.1) |
| `FinancePOCWidget/OpenQuickExpenseWidgetIntent.swift` | **Новый общий файл**: интент кнопки, `openAppWhenRun = true`, no-op `perform()` (§3.2) |
| `FinancePOCWidget/TestWidgetConfigurationIntent.swift` | **Новый файл (расширение)**: конфигурационный интент для `AppIntentConfiguration` (§3.2) |
| `FinancePOC/WidgetLaunchHandling.swift` | **Новый файл (приложение)**: `handleURL`/`handleShortcutType` — журнал + запрос роутеру (§3.4) |
| `FinancePOC/DiagnosticLog.swift` | Изменение: одна константа `widgetLaunchRequested` (§3.4) |
| `FinancePOC/MyApp.swift` | Изменение: `.onOpenURL` (§3.1 п.3) |
| `FinancePOC/AppDelegate.swift` | Изменение: `shortcutItem` в `didFinishLaunchingWithOptions` + `performActionFor` (§3.2 п.4) |
| `FinancePOCWidget/TestWidget.swift` | Изменение: `StaticConfiguration` → `AppIntentConfiguration` (kind не меняется; §3.2 п.1) |
| `FinancePOCWidget/TestWidgetView.swift` | Изменение: `.widgetURL(...)` + `Button(intent:)` (§3.1 п.2, §3.2 п.5) |
| `FinancePOCWidget/TestWidgetProvider.swift` | Возможно: конформность `TestWidgetEntry` (Codable и т.п.) — только если требует компилятор (§3.2 п.7); policy `.never` не трогать |
| `FinancePOCWidget/WidgetKind.swift`, `WidgetSnapshot.swift`, `WidgetText.swift`, `FinancePOCWidgetBundle.swift`, `Info.plist` (расширение) | Без изменений |
| `FinancePOC/QuickExpenseRouter.swift`, `ContentView.swift`, интенты, `ExpenseStore.swift`, `AppStateStore.swift`, `Backup*`, `NotificationEventRouter.swift`, `LocalNotificationCoordinator.swift`, `WidgetSnapshotPublisher.swift` | Read-only: контракты не меняются |
| `FinancePOCTests/WidgetLaunchTests.swift` | **Новый файл тестов** (§8.1) |
| `FinancePOCTests/` (прочие 16 файлов, 185 тестов) | Read-only: регрессия |
| `docs/POC.md` | Изменение **после подтверждений пользователя** (§5 шаг 7): строка POC-06 матрицы + запись раздела 6 + шапка 0.9; до этого не изменяется |

## 5. Ход выполнения

### Шаг 0 (агент). Старт
1. `git status` / `git log -1` — зафиксировать стартовое состояние (ожидаемо: `develop`; изменения этапа 16 могут быть не закоммичены — это работа пользователя, не перезаписывать; `xcuserstate`/`.DS_Store` не трогать и не индексировать). Расхождения — сообщить пользователю.
2. В `plan.md`: этап 17 → `in_progress`. Обновить `state.md`.

### Шаг 1 (агент). Разведка (до любых правок)
1. Прочитать файлы §2 этого плана (`MyApp.swift`, `AppDelegate.swift`, `QuickExpenseRouter.swift`, `ContentView.swift` (разделы 200–345), `OpenQuickExpenseIntent.swift`, `TestWidget.swift`, `TestWidgetView.swift`, `TestWidgetProvider.swift`, `DiagnosticLog.swift`, `project.xcproj`, тесты `QuickExpenseRouterTests`/`OpenQuickExpenseIntentTests`/`SaveQuickExpenseIntentTests`); сверить с фактом (ориентир — код, не номера строк).
2. Проверить CLI: `/Applications/Xcode.app/Contents/Developer/usr/bin/xcodeproj help` (доступность подтверждена этапами 15–16).
3. Зафиксировать в отчёте §13: фактические сигнатуры `AppIntentConfiguration`/`AppIntentConfigurationIntent` (по заголовочным контекстам/компилятору), выбранную форму `TestWidgetEntry` (нужна ли `Codable`).

### Шаг 2 (агент). Проект
1. CLI `xcodeproj`: bump `CURRENT_PROJECT_VERSION` → `12` обоим таргетам; включение двух новых общих файлов в таргет приложения (`group include WidgetLaunch.swift ...`, `group include OpenQuickExpenseWidgetIntent.swift ...`).
2. Проверки: `xcodebuild -list` (схема/таргеты видны); `xcodebuild -showBuildSettings` обоих таргетов (`CURRENT_PROJECT_VERSION = 12`); `git diff project.xcproj` — минимальный, относимый к этапу.
3. При двух неудачных попытках — откат собственных правок `project.xcproj` и план Б §3.3 / сообщение пользователю с GUI-инструкцией (прецедент этапа 15 §3.2).

### Шаг 3 (агент). Код
Порядок: `DiagnosticLog.swift` (константа события) → `WidgetLaunch.swift` (общий) → `OpenQuickExpenseWidgetIntent.swift` (общий) → `TestWidgetConfigurationIntent.swift` → `WidgetLaunchHandling.swift` → `MyApp.swift` (`.onOpenURL`) → `AppDelegate.swift` (shortcutItem) → `TestWidget.swift` (`AppIntentConfiguration`) → `TestWidgetView.swift` (`widgetURL` + кнопка) → при необходимости `TestWidgetProvider.swift` (конформность entry). Без комментариев в коде, идентификаторы английские, каждый файл импортирует используемое (`SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY`). Тесты — §8 (писать параллельно/сразу после кода).

### Шаг 4 (агент). Сборка и автотесты
Команды — §9. Ожидание: BUILD SUCCEEDED (0 предупреждений Swift); entitlements в подписанных продуктах (`codesign -d --entitlements :-` для `.app` и `.appex`: application-groups у обоих); `.appex` в `PlugIns/`; TEST SUCCEEDED (185 существующих + новые, все зелёные). Статусы честно `PASS`/`FAIL`; при `FAIL` — до двух циклов «исправление → повторный прогон» (`AGENTS.md`).

### Шаг 5 (агент). Вызов `stage-tester`
Отдельный субагент `stage-tester`, дождаться отчёта. Проверяет: контракты не тронуты (регрессия зелёная; `QuickExpenseRouter`, сигнатуры интентов, `WidgetText` не изменены); единый источник URL/идентификатора (нет дублирующихся literal); `widget_launch_requested` пишется до запроса роутеру и различает механизмы; неизвестные URL игнорируются без записи; `kind` и policy `.never` не изменились; bump версии 12 совпадает у таргетов; членство в таргетах без мусора в диффе/бандле; статусы честные. Дефекты — до двух циклов «исправление → повторное тестирование».

### Шаг 6 (агент → пользователь). Установка и ручная фаза
1. Пользователь устанавливает сборку **1.0 (12)** на iPhone из Xcode **поверх** (приложение не удалять; данные должны пережить установку). При ошибке подписи/установки — дословный текст и компонент (приложение/расширение).
2. Выдать пользователю §6 как пошаговую инструкцию с ожидаемыми результатами; дождаться отчёта. До фактических наблюдений этап — `in_progress`.

### Шаг 7 (агент). Протокол и завершение
1. По отчёту пользователя заполнить §7 этого файла (дословные цитаты — практика 12А/12Б/13/14/15/16).
2. **Внесение в `docs/POC.md`** — после фактических проверок: строка POC-06 матрицы + запись раздела 6 «POC-06 — Интерактивность виджета …» по данным §7 (для каждого варианта: способ запуска, число форм, число записей, сверка снимка) + шапка версии 0.8 → 0.9. Итоговую формулировку статуса согласовать с пользователем (прецеденты POC-02/03/05: двухчастный формат допустим — «ссылка — PASS, кнопка — результат X»; «FAIL» не присваивается без факта; воспроизводимое ограничение платформы — допустимый исследовательский результат с доказательством).
3. `plan.md` этап 17 → `completed` только после подтверждений пользователя с iPhone и выполнения §10; иначе `in_progress` или исследовательский результат/`blocked` (§11).
4. Обновить `state.md`: сводка этапа (что сработало: ссылка/кнопка; фактический тип шортката; находки для продукта), следующий шаг — этап 18 (`pending`, отдельное планирование через stage-planner); напоминание про профиль 2026-12-27T09:37:56Z.
5. Никаких git-коммитов.

## 6. Ручная фаза на физическом iPhone (инструкция для пользователя)

Устройство: iPhone 14 Pro, iOS 27.0 (24A437); сборка FinancePOC **1.0 (12)**. Данные условные. Скриншоты — только демо-данные; реальные суммы и данные аккаунта не фиксировать. Все «зафиксируй»-пункты — данные для §7 и протокола POC-06. Перед каждым «холодным» опытом приложение полностью закрывается смахиванием в app-switcher (не просто сворачивается).

### 6.0 Подготовка и установка
1. В Xcode выбрать scheme `FinancePOC`, устройство — iPhone; собрать и установить (**⌘R**), приложение **не удалять**. **Зафиксируй дословно** любую ошибку подписи/профиля (текст Xcode, какой компонент — приложение или расширение `.appex`). При успехе — зафиксировать отсутствие ошибок.
2. Открыть приложение: сверить «Сборка: 1.0 (12)», ту же контрольную метку и то же число записей/баланс, что до установки (правило этапа 09). **Записать** метку, число записей N и баланс.
3. Посмотреть на размещённый виджет: **(а)** отображается ли он без ошибок после обновления (после смены типа конфигурации возможно устаревшее/пустое состояние — **зафиксируй дословно**, что видно; если виджет «сломался» — переразместить из галереи и зафиксировать это как наблюдение, не дефект); **(б)** видна ли новая кнопка «Быстрый расход» и не обрезался ли текст (баланс / «Изм. №N» / «Метка: …»). Скриншот виджета.
4. **Если кнопка не отрисовалась** — зафиксировать дословно и пропустить 6.4–6.5 (отметив «кнопка не отрисована» в таблице §7); варианты А (6.1–6.3) выполнить в полном объёме.

### 6.1 Вариант А — тап по виджету, холодный запуск
1. Полностью закрыть приложение (app-switcher). **Записать** число записей N и баланс в приложении (если помнишь) — для сверки.
2. Тапнуть по тексту виджета (НЕ по кнопке). **Ожидание:** приложение запускается, на секунду показывается баланс, затем открывается **одна** форма быстрого расхода; расход не создан. **Зафиксируй дословно:** запускалось ли приложение; одна ли форма; что показано. Скриншот формы.
3. Нажать «Отмена». **Зафиксируй:** форма закрыта, записей не добавилось (N тот же).
4. Открыть приложение → «Открыть журнал»: **зафиксируй** строки запуска и `widget_launch_requested` (availability «виджет-ссылка», URL в resultText) — дословно или пометку «сохранено в журнале».
5. **Если приложение не запустилось (ничего не произошло):** зафиксируй дословно — это результат-ограничение гипотезы «widgetURL без регистрации схемы» (§3.1 п.4); обходные пути не пробовать.

### 6.2 Вариант А — тап по виджету, свёрнутое приложение
1. Запустить приложение с иконки (баланс виден), затем на домашний экран (приложение в фоне, не закрывать).
2. Тапнуть по виджету. **Ожидание:** приложение возвращается на передний план и открывается **одна** форма. **Зафиксируй:** сработало ли, одна ли форма; журнал (`widget_launch_requested`).
3. Ввести условную сумму 850 ₽ → «Отмена». **Зафиксируй:** записей не добавилось.

### 6.3 Вариант А — тап + сохранение (ключевой критерий POC-06)
1. Повторить тап по виджету (холодный или из фона — выбери одно состояние и укажи в отчёте) → форма открылась.
2. Ввести условную сумму **850 ₽** → «Сохранить». **Ожидание:** ровно **одна** новая запись; баланс уменьшился на 850 ₽; в журнале `expense_saved`; виджет обновился (механизм этапа 16): новый «Изм. №N+1», баланс = балансу приложения. **Зафиксируй:** число новых записей, баланс до/после, номер изменения на виджете, совпадение с приложением; журнал. Скриншот виджета.
3. Перезапустить приложение с иконки: запись и баланс сохранились. **Зафиксируй.**

### 6.4 Предлагаемая сборка 1.0 (14) — кнопка и отмена
1. Записать контрольную метку, число расходов N и баланс B. Установить из Xcode на iPhone **поверх**, не удаляя приложение. Проверить «1.0 (14)», отсутствие самопроизвольной формы, сохранность данных, видимость кнопки и исходный номер изменения снимка M (это не число расходов). Только демо-данные. При расхождении данных остановиться.
2. **Холодный запуск:** смахнуть приложение из переключателя, один раз нажать именно «Быстрый расход», не текст виджета. Ожидается одна общая форма без создания расхода. Нажать «Отмена»: форма закрылась, N и B прежние.
3. **Фон:** свернуть приложение без завершения. Независимо повторить один тап по кнопке и отмену, проверить те же условия.
4. Для каждого опыта отдельно сообщить время, запуск, число форм, изменение числа расходов и баланса, свежие строки журнала дословно. Ожидается один `widget_launch_requested` — «виджет-кнопка (интент)», прямой вызов `perform: app` либо «маркер запуска виджета <дата-время>», без `expense_saved`. Только `app_launch`, «виджет-ссылка», отсутствие формы или её появление лишь при следующей активации не подтверждают маршрут. Не компенсировать отказ повторными тапами; отметить, если форма появилась с опозданием.

### 6.5 Вариант Б — кнопка + сохранение (если кнопка сработала в 6.4)
1. В рабочем состоянии (указать каком) один тап по кнопке → одна форма → **850 ₽** → один раз «Сохранить». Ожидание: N+1, баланс B−850 ₽, одна публикация нового снимка. Сравнить фактические баланс и «Изм. №» виджета с приложением и исходным M; записать результат после обновления. Если снимок не обновился, отметить это отдельно, не сохранять повторно. Если форма не открылась ни в одном состоянии, сохранение — `NOT_RUN`, ссылкой не заменять.
2. Убедиться: за один тап кнопки не создаётся две записи и не открываются две формы (открыть журнал: один `widget_launch_requested`, один `expense_saved`).

### 6.6 Итог и целостность
1. Открыть приложение обычным способом без виджета: новой формы и повторного расхода нет, метка и прежние расходы сохранены, число и баланс учитывают только фактическое сохранение. При потере данных, дублях или самопроизвольном изменении остановиться и сообщить дословно.
2. Если на любом шаге возникла ошибка подписи/sandbox/устройства — дословный текст, этап отказа (сборка/установка/отрисовка/тап/запуск).
3. Итог для протокола (§7): по каждому варианту (А-ссылка, Б-кнопка) × состоянию (убитое/свёрнутое): способ запуска, число форм, число записей, журнал, результат; отдельно — отрисовка кнопки vs её срабатывание; сверка снимка с приложением; поведение отмены; наблюдения (размещение виджета, обрезка текста в `systemSmall`).

## 7. Протокол испытаний POC-06 (заполняется агентом по отчётам пользователя; временное место данных до внесения в раздел 6 `docs/POC.md`)

**Частично заполнено.** Ниже факты 1.0 (12) и 1.0 (13), затем план проверок 1.0 (14). Итог POC-06 пока не согласован.

### 7.1 Матрица вариантов (операционализация проверки `plan.md`)

| Вариант | Состояние приложения | Способ запуска | Число форм | Число записей | Журнал | Результат |
|---|---|---|---|---|---|---|
| А — ссылка (`widgetURL`) | убито | тап по виджету (6.2) | 1 | 0 (опыт без сохранения; отмена — 6.1) | `widget_launch_requested` «виджет-ссылка» (строка пользователя — 6.1) | **РАБОТАЕТ**; форма через ~0.1 с |
| А — ссылка | свёрнуто | тап по виджету (6.1) | 1 | 0 (отмена) | та же запись | **РАБОТАЕТ** |
| А — ссылка + сохранение 850 ₽ | (не указано пользователем) | тап → «Сохранить» (6.3) | 1 | +1 | `expense_saved`; снимок обновлён | **РАБОТАЕТ**; виджет: «8430,00 ₽ Изм №2 . 20.12 21:51...» (метка обрезана) |
| Б — кнопка (интент) | убито | тап по кнопке | **0** | 0 | только `app_launch` (§14.1) | **НЕ СРАБОТАЛА**: приложение открылось на главную, форма не открылась |
| Б — кнопка (интент) | свёрнуто | тап по кнопке | — | — | — | не проверялся (вариант Б не сработал в убитом состоянии) |
| Б — кнопка + сохранение 850 ₽ | — | — | — | — | — | пропущен (кнопка не открывает форму — логика §6.0 п.4) |
| Отмена (А и Б) | — | «Отмена» в форме (6.1) | — | 0 | — | **РАБОТАЕТ** (для А) |

На 1.0 (12) виджет обновился сам, без ошибок; кнопка видна в две строки, строка метки обрезается. Баланс 8430,00 ₽ и «Изм №2» подтверждены для ссылки, не для новой кнопки.

**1.0 (13), кнопка — `FAIL` по открытию формы:** 0 форм, приложение открылось. Состояние, журнал и число записей не сообщены; не распространять результат на оба состояния.

| 1.0 (14), iPhone | Формы / новые расходы | Журнал и фактические данные | Статус |
|---|---|---|---|
| Тап по кнопке, состояние не указано | форма появилась / неизвестно | приложение и форма, §14.1 | `PASS` только для открытия |
| Кнопка: холодный запуск, отмена | — | — | `NOT_RUN` |
| Кнопка: фон, отмена | — | — | `NOT_RUN` |
| Кнопка: сохранение 850 ₽, сверка снимка | — | — | `NOT_RUN` |
| Обычное открытие, целостность | — | — | `NOT_RUN` |

### 7.2 Итоги для протокола (после фактических проверок)
Свести отдельно ссылку и исходную кнопку на 1.0 (12), кнопку с маркером на 1.0 (13) и исправление на 1.0 (14). Указать устройство, ОС, способ запуска, состояние, число форм и новых расходов, отмену, сохранение, журнал, сверку снимка и целостность. Не выводить процесс исполнения `perform()` из одного лишь запуска приложения.

## 8. Тесты

Новые тесты в `FinancePOCTests/` (Swift Testing, практика проекта: `import Testing`, `@testable import FinancePOC`, DI через init-параметры, `@Suite(.serialized)` при работе с `.shared`). Имена тестов — предложения; исполнитель может уточнять в рамках ролей.

### 8.1 `FinancePOCTests/WidgetLaunchTests.swift` (новый файл)
1. `quickExpenseURLIsStableLiteral` — `WidgetLaunch.quickExpenseURL.absoluteString == "financepoc://quick-expense"` (регрессия расхождения виджет↔приложение; единый источник §3.1).
2. `quickExpenseURLIsRecognized` — `WidgetLaunch.isQuickExpenseRequest(WidgetLaunch.quickExpenseURL) == true`; разбор через `URL(string: WidgetLaunch.quickExpenseURL.absoluteString)` (round-trip).
3. `foreignURLsAreIgnored` — `https://financepoc/quick-expense`, `otherapp://quick-expense`, `financepoc://other`, `financepoc:` (nil-разбор) — `isQuickExpenseRequest == false`.
4. `handleURLRequestsFormAndLogsWidgetLink` — свежий `QuickExpenseRouter` + `setUIReady(true)` + фейковый `DiagnosticLogPersisting`: `handleURL(quickExpenseURL, ...)` → `isFormPresented == true`; в журнале ровно одна запись `widget_launch_requested` с availability «виджет-ссылка» и URL в resultText.
5. `handleURLBeforeUIReadyDefersRequest` — запрос до готовности UI: форма закрыта; после `setUIReady(true)` открыта (паритет отложенного запроса этапа 10).
6. `handleUnknownURLIsSilentlyIgnored` — чужой URL: без записи в журнале, форма не открывается.
7. `handleShortcutTypeRecognizedOpensFormAndLogs` — ожидаемый тип: форма открыта; запись «виджет-кнопка (интент)».
8. `handleUnknownShortcutTypeIsLoggedWithoutOpeningForm` — неизвестный тип: запись есть (фактический тип в resultText — инструментализация §3.2 п.4), форма закрыта.
9. `widgetButtonIntentContract` — `OpenQuickExpenseWidgetIntent.openAppWhenRun == true`, title «Быстрый расход из виджета» (прецедент `OpenQuickExpenseIntentContractTests`).
10. `widgetButtonIntentPerformIsNoOpAndReturnsResult` — `try await OpenQuickExpenseWidgetIntent().perform()` не бросает (контракт no-op `perform()`; поведение устройства — только ручная фаза).

### 8.2 Что НЕ покрывается автотестами (ограничение зафиксировать честно)
- Фактический запуск приложения по `widgetURL` (нужна ли регистрация схемы), отрисовка и срабатывание `Button(intent:)` в WidgetKit, доставка `shortcutItem` и фактический тип, поведение размещённого виджета после смены типа конфигурации — **только устройство/ручная фаза** (§6); в тестах подменяются хелперы/протоколы (практика DI проекта; прецедент §8.3 этапа 16).
- Реальный App Group-контейнер и подпись — артефакты `codesign` (§9) и ручная фаза.
- `AppDelegate`-методы как точки вызова UIKit (тестируется статическая логика `WidgetLaunchHandling`; прецедент: `AppDelegate.eventId` — статический хелпер).

### 8.3 Регрессия
- Существующие 185 тестов — без изменений и зелёные (контракты не меняются; `QuickExpenseRouter`, `WidgetText`, интенты не тронуты).
- Итоговое число тестов сообщит исполнитель (185 + новые); прогон — §9.

## 9. Команды проверки

Проверенные прогоны этапов 05–16 (планировщик shell не запускал — исполнитель подтверждает доступность инструментов фактом; параметры по файлам проекта §2):
```
xcodebuild -list -project FinancePOC.xcodeproj
xcodebuild build -project FinancePOC.xcodeproj -scheme FinancePOC -destination 'generic/platform=iOS' -allowProvisioningUpdates
xcodebuild test -project FinancePOC.xcodeproj -scheme FinancePOC -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```
- CLI правок: `/Applications/Xcode.app/Contents/Developer/usr/bin/xcodeproj` (`setting set`, `group include` — синтаксис §§13.1–13.2 `stages/stage-15.md`); доступность/версию подтвердить исполнителем.
- Проверка entitlements после сборки: `codesign -d --entitlements :-` для `.app` и `.appex` — у обоих `com.apple.security.application-groups` с `group.com.sergeyluzhinpersonalteam.FinancePOC`; Team `KGDQ4LAGJX` (как на этапах 15–16).
- Встраивание расширения: `find` по продуктовой директории `.app` — наличие `PlugIns/FinancePOCWidget.appex`.
- `xcodebuild -showBuildSettings` обоих таргетов — `CURRENT_PROJECT_VERSION = 12`.
- Имя симулятора сверять через `xcrun simctl list devices available` (iPhone 18 Pro / iOS 27.3 — PASS-прогон этапов 14–16; iPhone 17 Pro не подходит: iOS 26.0 < 27.0 — прецедент этапов 11/12).
- Ожидание: BUILD SUCCEEDED (0 предупреждений Swift); TEST SUCCEEDED — все существующие 185 тестов + новые зелёные.
- `git diff --check` — чисто. Ожидаемый состав диффа: `project.xcproj` (bump версии; два новых файла в `membership-exceptions`), новые `FinancePOCWidget/WidgetLaunch.swift`, `FinancePOCWidget/OpenQuickExpenseWidgetIntent.swift`, `FinancePOCWidget/TestWidgetConfigurationIntent.swift`, `FinancePOC/WidgetLaunchHandling.swift`, `FinancePOCTests/WidgetLaunchTests.swift`; изменённые `FinancePOC/DiagnosticLog.swift`, `FinancePOC/MyApp.swift`, `FinancePOC/AppDelegate.swift`, `FinancePOCWidget/TestWidget.swift`, `FinancePOCWidget/TestWidgetView.swift` (возможно `TestWidgetProvider.swift` — только если требует компилятор); документы: `stages/stage-17.md`, `plan.md`, `state.md`. `docs/POC.md` — только шаг 7 (после подтверждений). Прочий код приложения не изменяется.
- **Требует проверки исполнителем:** версия/синтаксис CLI `xcodeproj`; точное имя симулятора; фактические сигнатуры `AppIntentConfiguration`/`AppIntentConfigurationIntent` и требования к `TimelineEntry` (подтверждаются сборкой); поведение `widgetURL` без регистрации схемы, доставка `shortcutItem` и фактический тип (подтверждаются только ручной фазой §6); доступность `Scene.onOpenURL` у `WindowGroup` (подтверждается сборкой).

## 10. Критерии приёмки этапа 17 (операционализация проверки из `plan.md`)

Этап 17 выполняется полностью, когда:
1. **Для каждого варианта отмечены способ запуска, число форм и записей** (§6, таблица §7.1): вариант А (тап/ссылка) и вариант Б (кнопка/интент) × состояния (убитое/свёрнутое); для Б — отдельно «кнопка отрисована» и «кнопка реально срабатывает» (журнал + форма).
2. **Открытие общей формы:** тап по виджету открывает форму этапа 10 (роутер, отложенный запрос — cold launch и возврат из фона); одна форма на один тап (гарантии роутера + наблюдение).
3. **Сохранение создаёт один расход** (каждый успешный маршрут: форма после тапа / после кнопки — ровно одна запись, баланс уменьшился); **при наличии снимка итог совпадает с приложением** (номер изменения/баланс виджета = приложению; publisher этапа 16 работает без изменений).
4. **Отмена не создаёт записей** (А и Б).
5. **Холодный запуск и возврат из фона проверены** для доступного(ых) маршрута(ов); недоступный вариант зафиксирован как воспроизводимое ограничение с доказательством (допустимый результат `plan.md`: доказательство + вывод; это не `PASS` функции).
6. **Ссылка и кнопка различимы**: журнал `widget_launch_requested` с разными availability; в протоколе явно разведены «переход по ссылке» и «работающая интерактивная кнопка».
7. **Код и автотесты**: сборка PASS (0 предупреждений); тесты PASS (185 + новые); контракты не тронуты; единый источник URL/идентификаторов; bump версии 12 совпадает у таргетов; `stage-tester` отчитался; статусы честные (`PASS`/`FAIL`/`NOT_RUN`).
8. **Протокол**: POC-06 внесён в `docs/POC.md` (строка матрицы + раздел 6 + шапка 0.9) по фактическим данным и решению пользователя; чек-лист «Решение о переходе» не отмечен (этап 25).

**Условия завершения:**
- 17 → `completed`: пункты 1–8 выполнены, пользователь подтвердил наблюдения с iPhone (правило `plan.md`: обязательный результат с iPhone; симулятор/сборка не доказывают).
- 17 → `in_progress`: агентская часть готова/проверена, отчёта с iPhone нет (ожидаемое состояние сразу после шага 6).
- 17 → исследовательский результат/`blocked`: если один из вариантов не работает на устройстве — допустимый результат `plan.md` (воспроизводимое ограничение платформы с доказательством: дословные отчёты + журнал + скриншоты), но закрытие этапа как «ограничение» только после: (а) доказательства; (б) вывода (что именно недоступно и почему — для решения этапа 25); (в) согласования с пользователем итоговой формулировки POC-06 (возможен двухчастный формат: ссылка — PASS, кнопка — ограничение; пользователь выбирает). Код реализованного варианта остаётся в проекте (тестируется). Обходные пути без согласования запрещены.

## 11. Риски и блокеры

1. **`widgetURL` может не запустить приложение без регистрации `CFBundleURLTypes`** — главный экспериментальный риск варианта А (гипотеза «регистрация не нужна» не проверена; веб-поиск планировщику недоступен). Митигация: ручной опыт §6.1 с честной фиксацией; план Б — регистрация: способ добавления массивного ключа при `GENERATE_INFOPLIST_FILE = YES` требует отдельной проверки исполнителем; возможная замена на реальный `INFOPLIST_FILE` таргета приложения — нетривиальное изменение конфига, **выполняется только после проверки и согласования с пользователем**.
2. **Смена `StaticConfiguration` → `AppIntentConfiguration` у размещённого виджета** может дать устаревшее/пустое состояние на устройстве. Митигация: kind не меняется; проверка §6.0 п.3; фолбэк — переразмещение; план Б-2 — второй виджет с новым kind (информационный нетронут).
3. **Неопределённости App Intents/WidgetKit на iOS 27** (не подтверждены для этой связки): в каком процессе исполняется `perform()` кнопки; приходит ли `shortcutItem` и с каким типом; требования `AppIntentConfiguration` к `TimelineEntry`. Митигация: no-op `perform()` + инструментализация (журналирование фактического типа §3.2 п.4); ошибки компилятора — следовать рекомендациям компилятора (фиксировать в отчёте §13); отсутствие результата кнопки — допустимый исследовательский результат с планом Б (§3.2 п.6, маркер в App Group).
4. **Место в `systemSmall`**: кнопка + три строки текста (раскладка этапа 16) могут тесниться — текст может обрезаться. Митигация: зафиксировать наблюдение (§6.0 п.3); правку `WidgetText` в этом этапе не выполнять (контракт тестов этапа 16); при необходимости — отдельное решение пользователя.
5. **Personal Team / бесплатная подпись**: интерактивные виджеты не требуют дополнительных entitlements (гипотеза; проверится сборкой+установкой); поведение на iOS 27.0 у Personal Team не проверено ранее — это предмет этапа. Профиль подписи истекает **2026-12-27T09:37:56Z**: установка и ручная фаза — в окне; при задержке свыше ~5 дней и отказе запуска — риск сценария этапа 23; этап не начинать без актуального окна без ведома пользователя (прецедент этапа 15 §11.5). При переустановке дата может быть пересоздана — фиксировать фактическую.
6. **Bump версии 11 → 12 обоим таргетам обязателен** для установки поверх (правило этапа 09; правило этапа 14: значения совпадают). Расхождение — дефект настройки (проверка `-showBuildSettings`, §9).
7. **Конкурентность**: `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` (все три таргета), `SWIFT_APPROACHABLE_CONCURRENCY = YES`. Хелперы/интенты по умолчанию MainActor-изолированы; `perform()` — `@MainActor` (прецедент существующих интентов). При изоляционных ошибках компилятора — следовать рекомендациям компилятора (фиксировать в отчёте §13); не вводить обходные `nonisolated(unsafe)` без необходимости (прецедент этапа 16 §11.7).
8. **CLI-правка `project.xcproj`** (bump версии; два файла в `membership-exceptions`): протокол двух неудачных попыток и откат (прецедент этапа 15 §3.2); план Б — константы в существующем общем файле.
9. **Смешение объёмов этапов 17/18/19**: замеры задержек/серии — этап 18; экран блокировки — этап 19. Не подменять объём «заодно» (`AGENTS.md`: минимальные изменения).
10. **Незакоммиченный этап 16** (работа пользователя): исполнитель не выполняет git-операции; при расхождении ожиданий — сообщить пользователю (шаг 0).
11. **Симулятор/сборка не доказывают поведение на устройстве** (`plan.md`): интерактивность виджета проверяется только на iPhone; до отчёта пользователя этап честно `in_progress`. В симуляторе прогоняются только юнит-тесты.

## 12. Открытые вопросы (не блокеры; решения исполнителя фиксируются в отчёте §13)

- Схема/путь URL запуска (предложение `financepoc://quick-expense`) — исполнитель может уточнить (инварианты: единый источник, стабильный literal + тест, уникальная схема).
- Подпись кнопки («Быстрый расход» — предложение) и её размещение в `systemSmall` — исполнитель (инвариант: русская подпись, текст виджета не обрезается критично — наблюдение §6.0).
- Фактический тип шортката, приходящий от системы — измеряется ручной фазой (§6.4); при расхождении с константой `widgetButtonShortcutType` исполнитель корректирует константу (единственное допустимое исправление без повторного планирования).
- Нужна ли `Codable`-конформность `TestWidgetEntry` и точный состав `TestWidgetConfigurationIntent` — по компилятору (шаг 1).
- Вариант реализации: перевод существующего `TestWidget` (предпочтительно) vs второй виджет с новым kind — по факту наблюдения §6.0 (план Б-2).
- Итоговая формулировка статуса POC-06 в матрице/разделе 6 (`PASS`/«PASS + «Ограничения»»/двухчастный формат/иное) — выбирает пользователь на шаге 7 (прецеденты POC-02/03/05/08/10).
- Нужна ли регистрация `CFBundleURLTypes` — решается фактом ручной фазы §6.1; при необходимости — отдельное согласование способа (§3.1 п.4).

## 13. Отметка о выполнении агентской части (заполняется исполнителем)

**Статус: агентская часть выполнена 2026-12-20 (исполнитель). Ручная фаза §6 не проведена.**

### 13.1 Шаги и проверки (факт)

**Шаг 0 — стартовое состояние.** `git log -1`: `e10352c` («Этап 16 — Обновление после сохранения») — расхождение с `state.md` (ожидался `1eccda9`, этап 16 «не закоммичен»): пользователь закоммитил этап 16 сам; изменения этапов 15–16 в рабочем дереве отсутствуют. `git status --short` на старте: изменён только `xcuserstate` (состояние Xcode пользователя, не трогался и не индексируется). `plan.md`: этап 17 → `in_progress`.

**Шаг 1 — разведка (фактические сигнатуры SDK 27.3, подтверждены компилятором).**
- `WidgetKit.AppIntentConfiguration<Intent, Content>`: `init<Provider>(kind: String, intent: Intent.Type = Intent.self, provider: Provider, content: @escaping (Provider.Entry) -> Content) where Intent == Provider.Intent, Provider: AppIntentTimelineProvider` (swiftinterface, строка 88).
- `AppIntents.WidgetConfigurationIntent: AppIntent` с `associatedtype NeverResult == Never` и дефолтным `perform()`; требуемых параметров нет.
- `AppIntentTimelineProvider`: требует `placeholder(in:)`, `snapshot(for:in:) async`, `timeline(for:in:) async`; `recommendations()` и `relevance()` — дефолтные реализации. `TestWidgetEntry` — `Codable` НЕ требуется (компилятор не требовал).
- `Scene.onOpenURL` в SDK 27.3 ОТСУТСТВУЕТ — `onOpenURL(perform:)` доступен только как модификатор `View` (SwiftUI/SwiftUICore). Адаптация: `.onOpenURL` применён к `ContentView` внутри `WindowGroup`; холодный запуск покрывается буферизацией URL-контекстов сценой + отложенным запросом роутера этапа 10 (до `setUIReady`).
- CLI `xcodeproj` доступен; синтаксис `setting set <key> <value> --target` и `group include <file> --group --target` подтверждён help.
- Симулятор `iPhone 18 Pro` доступен (`simctl list`).

**Шаг 2 — проект (CLI, все правки с первой попытки).** `CURRENT_PROJECT_VERSION` 11 → 12 обоим таргетам (Debug+Release); `WidgetLaunch.swift` и `OpenQuickExpenseWidgetIntent.swift` включены в таргет `FinancePOC` через `membership-exceptions` (CLI `group include`). `xcodebuild -list`: схема `FinancePOC` и три таргета видны. `git diff project.xcproj` минимален (6 строк).

**Шаг 3 — код.** Порядок из плана §5 шаг 3; без комментариев, идентификаторы английские. Отклонения от эскиза плана (все — следствия факта SDK, зафиксированы в §13.2).

**Шаг 4 — сборка и автотесты.**
- Итерации сборки (исправления в ходе реализации, не циклы stage-tester): (1) FAIL — `AppIntentTimelineProvider` требует `placeholder(in:)` → добавлен; (2) FAIL — `WindowGroup.onOpenURL` отсутствует → перенесён на `ContentView` (View-модификатор); (3) BUILD SUCCEEDED, но 1 предупреждение — `launchOptions[.shortcutItem]` deprecated iOS 26 → путь удалён (`performActionFor` покрывает запуск и передний план, предупреждений не даёт); (4) **PASS — 0 предупреждений**.
- `codesign -d --entitlements :-`: `com.apple.security.application-groups` = `group.com.sergeyluzhinpersonalteam.FinancePOC` у `.app` и `.appex`; Team `KGDQ4LAGJX`. `.appex` — в `PlugIns/` продукта.
- `-showBuildSettings`: `CURRENT_PROJECT_VERSION = 12` у обоих таргетов.
- Автотесты `xcodebuild test` (iPhone 18 Pro simulator): **PASS — 196/196** (185 регрессия + 11 новых: `WidgetLaunchURLTests` 3, `WidgetLaunchHandlingURLTests` 3, `WidgetLaunchHandlingShortcutTests` 2, `OpenQuickExpenseWidgetIntentContractTests` 3). Прогон с первого успешного запуска тестов; цикл исправлений тестов не потребовался.
- `git diff --check`: **OK**.

### 13.2 Решения исполнителя (открытые вопросы §12)

1. **Схема URL:** `financepoc://quick-expense` (предложение плана принято); literal зафиксирован тестом `quickExpenseURLIsStableLiteral`; единый источник `WidgetLaunch` (общий файл, оба таргета).
2. **Кнопка:** подпись «Быстрый расход», `.bordered` + `.controlSize(.small)`, под текстом в `VStack` (spacing 8); текст виджета не тронут (`WidgetText.bodyText` без изменений). Место в `systemSmall` — наблюдение ручной фазы §6.0 п.3.
3. **`TestWidgetEntry`:** без `Codable` (компилятор не требует).
4. **`TestWidgetConfigurationIntent`:** `title` «Тестовый виджет FinancePOC», `openAppWhenRun = false`; дефолтный `perform()` протокола `WidgetConfigurationIntent` (явная реализация не нужна).
5. **`.onOpenURL` — отклонение от плана:** Scene-модификатора нет в SDK 27.3 → применён View-модификатор к `ContentView`. Механизм доставки холодного запуска (буферизация сценами URL-контекстов) подтверждается только ручной фазой §6.1.
6. **`TestWidgetProvider` — отклонение от эскиза «getTimeline не трогать»:** протокол обязан сменить `TimelineProvider` → `AppIntentTimelineProvider` (требование `AppIntentConfiguration`); логика и policy `.never` перенесены дословно (`makeEntry`, `Timeline(entries:policy:.never)`), `placeholder` сохранён как в старом провайдере.
7. **`AppDelegate` — отклонение от плана §3.2 п.4:** путь `launchOptions[.shortcutItem]` удалён (deprecated iOS 26; требование 0 предупреждений приёмки). Оставлен `application(_:performActionFor:shortcutItem:completionHandler:)` — по документации UIKit вызывается «in the foreground or on launch», предупреждений компилятор не даёт. Полный переход на UIScene-жизненный цикл (`ConnectionOptions.shortcutItem` / `UIWindowSceneDelegate.windowScene(_:performActionFor:)`) отклонён: требует сцен-делегата, конфликтующего с управлением сценами SwiftUI при `UIApplicationDelegateAdaptor` (риск сломать весь жизненный цикл приложения ради непроверенной гипотезы)._delivery_ `shortcutItem` для кнопки App Intents — та же неопределённость, что и в плане: измеряется ручной фазой §6.4; если система не шлёт ничего — журнал пуст, это наблюдение и данные для плана Б (§3.2 п.6).
8. **`widgetButtonShortcutType = "OpenQuickExpenseWidgetIntent"`** — константа сверки; при расхождении с фактическим типом из журнала ручной фазы исполнитель корректирует константу (единственное допустимое исправление без повторного планирования, §12).
9. **Фейк в тестах:** `FakeDiagnosticLogStore` (в файле тестов, по прецеденту `FakeTimelineReloader`).
10. **`configurationDisplayName`/`description` виджета:** не менялись (минимальное изменение; «Этап 15 PoC» в description остаётся как есть).
11. **Граничный кейс `financepoc:`** (§8.1 п.3 плана): по замечанию stage-tester добавлен в `foreignURLsAreIgnored` — `URL(string: "financepoc:")` парсится в валидный URL с пустым host (пометка плана «nil-разбор» неточна); кейс даёт `isQuickExpenseRequest == false`. Повторный прогон тестов — 196/196 PASS.

### 13.3 Статус критериев §10 (агентская часть)

- Пункт 7 (код и автотесты): сборка **PASS** (0 предупреждений); тесты **PASS 196/196**; контракты не тронуты (регрессия 185 зелёная; `QuickExpenseRouter`, `ContentView`, `WidgetText`, интенты, `WidgetSnapshot` — вне диффа); единый источник URL — `WidgetLaunch`, дублирующихся literal нет; bump версии 12 совпадает у таргетов; `git diff --check` OK. Отчёт stage-tester — §13.4.
- Пункты 1–6 (ручная фаза): **NOT_RUN** — ожидаемо до отчёта пользователя с iPhone.
- Пункт 8 (протокол `docs/POC.md`): **NOT_RUN** — после подтверждений пользователя (§5 шаг 7).

### 13.4 Отчёт stage-tester

- 1-й прогон: **FAIL** — 1 minor-дефект: `state.md` не обновлён как checkpoint (AGENTS.md §3; §5 шаг 0 п.2 плана). Вся техническая часть подтверждена независимыми прогонами PASS: сборка 0 предупреждений; 196/196 тестов (все 4 новые сюиты зелёные); entitlements и `PlugIns` на месте; версия 12 у обоих таргетов; контракты, kind, policy `.never`, единый источник URL, membership-exceptions — соответствуют; `docs/POC.md` не изменён; статусы честные. Замечание (не дефект): граничный кейс `financepoc:` из §8.1 п.3 не покрыт тестом; пометка плана «nil-разбор» неточна (URL парсится с пустым host).
- Исправления: перезаписан `state.md`; кейс `financepoc:` добавлен в `foreignURLsAreIgnored` (§13.2 п.11); повторный прогон автотестов — **196/196 PASS**.
- 2-й прогон: **PASS** — дефектов нет (critical/minor); `state.md` соответствует факту (HEAD, этап, состав файлов, отклонения, проверки); кейс зелёный; структура §13.2 не повреждена; статусы честные; `git diff --check` чисто.
- Цикл исправлений: **1 из 2** (`AGENTS.md`). Визуальный запуск в симуляторе — NOT_RUN, освобождён заданием (интерактивность виджета проверяется только ручной фазой на iPhone).

### 13.5 Итерация 2 — план Б: маркер запуска в App Group (кнопка виджета)

**Основание:** ответ пользователя о проверке журнала (§14.1, итерация 1 → 2): записи «виджет-кнопка (интент)» нет — `shortcutItem` для App Intents-кнопки виджета не доставляется. Реализован план Б (§3.2 п.6) — детерминированный канал через App Group-контейнер (доступ подтверждён этапами 15–16).

**Реализация:**
- `FinancePOCWidget/WidgetLaunch.swift` (общий файл, членство уже настроено): `WidgetLaunchMarker` (`Codable`, `writtenAt`), `WidgetLaunchMarkerError.missingContainer`, `WidgetLaunchMarkerStore` — `writeMarker(writtenAt:)` (атомарная запись `widget-launch-marker.json` в контейнере App Group) и `consumeMarker()` (чтение + удаление — consumption-once; nil при отсутствии/повреждении/недоступном контейнере).
- `OpenQuickExpenseWidgetIntent.perform()`: пишет маркер в контейнер (`try?` — процесс расширения не может писать в журнал приложения; сам маркер и есть наблюдаемый канал). Тип и `openAppWhenRun` не изменились.
- `WidgetLaunchHandling.consumeLaunchMarker(diagnostics:router:markerStore:)`: маркер есть → журнал `widget_launch_requested`, availability «виджет-кнопка (интент)», resultText «маркер запуска виджета <дата-время>» → `router.openQuickExpense()`; маркера нет → молча (ежедневная активация без тапа не засоряет журнал).
- `AppDelegate.applicationDidBecomeActive` → потребление маркера: покрывает холодный запуск (после `didFinishLaunchingWithOptions`) и возврат из фона; отложенный запрос роутера этапа 10 покрывает случай «UI ещё не готов». `ContentView` не тронут (read-only контракт).
- `performActionFor`/`handleShortcutType` сохранены без изменений: механизм измерен и не подтвердил работающую доставку для этой связки, но безвреден, протестирован и продолжает журналировать любой доставленный шорткат (защита от различий версий iOS).
- Версия `CURRENT_PROJECT_VERSION` 12 → 13 обоим таргетам (CLI, первая попытка); установка на iPhone — только поверх.

**Известное ограничение (зафиксировано честно):** гонка при холодном запуске — система может начать запуск приложения параллельно с выполнением `perform()`; запись маркера — маленький атомарный файл, фактически завершается раньше `applicationDidBecomeActive`, но гарантии нет. Если кнопка не откроет форму и на 1.0 (13) — подозревать в первую очередь эту гонку (расширение: повторная проверка маркера с задержкой).

**Тесты (+5, всего 201):** `WidgetLaunchMarkerStoreTests` (запись→чтение один раз; чтение без маркера; контейнер недоступен — бросок/nil) и `WidgetLaunchHandlingMarkerTests` (маркер → форма + запись журнала «виджет-кнопка (интент)»; без маркера — тишина). Фактическая доставка маркера между процессами (extension → app) — только ручная фаза §6.4.

**Проверки итерации 2:** сборка `xcodebuild build` — **PASS** (0 предупреждений); автотесты `xcodebuild test` (iPhone 18 Pro) — **PASS — 201/201** (все 5 сюит `WidgetLaunch*` зелёные); `CURRENT_PROJECT_VERSION = 13` у обоих таргетов — **PASS**; `git diff --check` — **OK**.

**Отчёт stage-tester итерации 2:**
- 1-й прогон: **FAIL** — 2 minor-дефекта: (1) `state.md` не обновлён итерацией 2 (устаревший checkpoint: HEAD, версия, число тестов, следующий шаг); (2) тест `performReturnsResultWithoutThrowing` вызывал реальный `perform()`, оставивший `widget-launch-marker.json` в НАСТОЯЩЕМ контейнере App Group симулятора (`group.com.sergeyluzhinpersonalteam.FinancePOC`, контейнер `1188B5AA-FE66-41DD-8412-3A6CCE3C0043`) — риск потребления протухшего маркера следующим запуском. Все технические критерии 1–10 подтверждены независимыми прогонами PASS: сборка 0 предупреждений; 201/201 (30 сюит); версия 13 обоим таргетам; контракты не тронуты; маркер-стор проверен тестами, изолированным харнессом на реальном файле (consumption-once, битый/пустой файл → nil, без `.tmp`-остатков) и частично рантаймом в симуляторе (два холодных запуска без краша, «Сборка: 1.0 (13)», молчаливый путь без маркера); codesign-артефакт устройства с application-groups; §§13.5/14.1 без посторонних вставок.
- Исправления: (1) `state.md` перезаписан по факту итерации 2; (2) тест теперь потребляет маркер через `WidgetLaunchMarkerStore.consumeMarker()` после `perform()` (без literal-дублей; паритет с прецедентом «без остатков» этапа 15). Контроль: после свежего прогона `xcodebuild test` (201/201, 0 предупреждений) в контейнере `1188B5AA-...` файлов маркера нет (проверено `find` + `plutil` — контейнер идентифицирован как группа FinancePOC).
- 2-й прогон: **PASS** — дефектов нет; `state.md` соответствует факту (HEAD `943f208`, версия 13, 201/201, план Б, следующий шаг); очистка маркера в тесте подтверждена (независимый `find` по контейнеру `1188B5AA-...` — 0 совпадений); §13.5/§14.1 согласованы; статусы честные (этап `in_progress`, кнопка на 1.0 (13) — NOT_RUN, ручная фаза).
- Цикл исправлений: **1 из 2** (`AGENTS.md`).

### 13.6 Итерация 3 — 1.0 (14)

Прямой запрос из `perform()` в приложении; расширение пишет отдельный маркер v2. SwiftUI `.task(id: scenePhase)` вместо ручного управления задачей в `.onChange`: начальная проверка и отмена при смене фазы, до четырёх повторов через 250 мс, возраст маркера до 10 с. При показе формы перечитывается журнал. Версия и флаги, сборка, метаданные двух целей, подписи и App Group, 203/203 теста и `git diff --check` — PASS. Независимый stage-tester: BLOCKED из-за ручной фазы, дефектов не найдено; после отчёта получено подтверждение открытия без детализации (§14.1).

## 14. Отметка о завершении этапа (заполняется после ручных проверок)

**Статус: ручная фаза начата — итерация 1 (2026-12-20); НЕ завершена: вариант А подтверждён, вариант Б (кнопка) не сработал, ожидается проверка журнала и исправление.**

### 14.1 Дословные отчёты пользователя (ручная фаза §6)

Итерация 1 — сообщение пользователя 2026-12-20 (дословно):

> 6.0) Приложение обновил. Установка прошла успешно. Старый виджет тоже обновился сам. На нем появилась кнопка Быстрый расход. Я попробовал нажать на эту кнопку - она просто открывает само приложение на главной странице, но если нажать на сам виджет, но не на кнопку в нем, то открывается приложение с формой ввода нового расхода.
>
> 6.1) При нажатии на сам виджет, не на кнопку, как уже сказал ранее открывается приложение и спустя примерно 0.1 секунду открывается форма добавления нового расхода. Если нажать отмена, то новых расходов не добавляется. В журнале добавляется событие 2026-12-20 21:47:50 | unknown | widget_launch_requested |  | виджет-ссылка | financepoc://quick-expense
>
> 6.2) Тап по виджету с закрытым приложением работает. Точно также открывается приложение и отображается форма добавления расхода
>
> 6.3) Если нажать на виджет и в форме добавления расхода добавить расход, то все сохраняется корректно. Виджет обновляется. Дословная надпись на виджете: "8430,00 ₽ Изм №2 . 20.12 21:51..." остальной текст обрывается. Потом кнопка на которой в две строки написано Быстрый расход
>
> 6.4) При нажатии на кнопку Быстрый расход просто открывается приложение. Никаких форм добавления расхода или чего-то еще нет. Здесь видимо баг, нужно переделать.

Примечания исполнителя к итерации 1:
- 6.5 пропущен (кнопка не открывает форму — логика §6.0 п.4); 6.6 в полном объёме не заявлен, STOP-правило не сработало («все сохраняется корректно»).
- Гипотеза §3.1 п.4 подтверждена: `widgetURL` работает БЕЗ регистрации `CFBundleURLTypes` (опыты 6.1–6.3, сборка 1.0 (12)).
- Вариант Б: приложение запускается (`openAppWhenRun = true` сработал — «открывает само приложение на главной странице»), но форма не открылась. Для различения причин нужна проверка журнала: есть ли запись `widget_launch_requested` с availability «виджет-кнопка (интент)» после тапа по кнопке (6.4). Запрошено у пользователя (итерация 2):
  - запись есть, resultText «неизвестный тип X» → система доставила шорткат с иным типом → исправление: корректировка константы `widgetButtonShortcutType` (§12 — допустимо без повторного планирования);
  - записи нет → механизм `shortcutItem` для кнопки App Intents не срабатывает → план Б (§3.2 п.6): `perform()` пишет маркер запуска в App Group-контейнер (consumption-once), приложение читает маркер при активации. Пользовательская команда на переделку получена («нужно переделать»); выбор механизма — по факту проверки журнала.
- Наблюдение §11.4 реализовалось: в `systemSmall` с кнопкой строка метки обрезается; баланс и «Изм №N» видны (сверка достаточна). `WidgetText` в этом этапе не меняется (контракт тестов этапа 16); улучшение раскладки — отдельное решение пользователя после протокола.
- «Изм №2» и баланс 8430,00 ₽ зафиксированы дословно как факт наблюдения пользователя; интерпретация (счётчик снимков) — вне объёма этапа, данных для выводов недостаточно.

**Проверка журнала после кнопки (итерация 1 → 2), дословно (сообщение пользователя 2026-12-20):**

> После нажатия на кнопку в виджете Быстрый расход в журнале появилась только следующая запись: 2026-12-20 22:00:54 | icon | app_launch |  | состояние загружено | метка BA9E159C-A64E-4C38-8F2E-2AF3BD7CAE94, расходов: 6, сборка 1.0 (12)

Вывод: записи `widget_launch_requested` с availability «виджет-кнопка (интент)» НЕТ — `shortcutItem` при запуске App Intents-кнопки виджета не доставляется (`app_launch` — единственный след запуска; source «icon», поскольку детектор не отличает запуск с виджета от запуска с иконки). Подтверждён путь «записи нет» → план Б (§3.2 п.6). Решение пользователя на переделку получено ранее («Здесь видимо баг, нужно переделать»).

**Итерация 2, сборка 1.0 (13), ответ пользователя о кнопке:**

> Открывается только приложение

Форма не появилась. Требуется исправление; журнал и различия холодного запуска и фона не уточнены.

**Итерация 3, сборка 1.0 (14), ответ пользователя о кнопке:**

> Теперь по кнопке открыается приложение и форма добавления расхода в нем. Это буквально тоже самое если нажать на сам виджет. В чем тогда смысл функционала? Ты уверен, что в целом данный этап изначально выполнялся верно? Мне кажется это должно выглядеть как-то по другому. Например форма ввода расхода непосредственно в самом виджете

Открытие формы подтверждено без уточнения состояния и журнала. По кнопке не подтверждены отмена, сохранение, сверка снимка и итоговая целостность. Изменение назначения кнопки не согласовано.

### 14.2 Заполненная матрица §7.1 и итоги §7.2
См. §7.1. Ссылка и кнопка дают одинаковый видимый результат открытия. Поле с системной клавиатурой на домашнем экране не входит в поддерживаемую [интерактивность WidgetKit](https://developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities).

### 14.3 Решение пользователя и завершение
Заполняется: выбранная формулировка статуса POC-06; внесение в `docs/POC.md` (матрица + раздел 6 + шапка 0.9); статус этапа в `plan.md` (`completed`/`in_progress`/исследовательский результат); обновлённый `state.md` (следующий шаг — этап 18).
