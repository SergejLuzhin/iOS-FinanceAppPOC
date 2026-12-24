# Этап 20 — Face ID и системный запасной способ входа · POC-12

## Краткое задание исполнителю

- FinancePOC — SwiftUI-прототип быстрого ввода условных расходов на iPhone с Personal Team.
- Проверь, можно ли защитить форму при любом её открытии и возврате из фона, какой ценой по времени и с каким системным запасным путём.
- Сейчас «+», оба открывающих интента и виджет сходятся в одном роутере и одном `.sheet`; подтверждения внутри приложения нет.
- Включаемый тестовый режим должен переживать холодный старт. До успеха доступен только экран проверки, после — одна запрошенная форма.
- Не блокируй весь экран баланса, не меняй фоновые записи, виджеты, хранилище и форматы. Собственного PIN нет.
- Начни с `FinancePOC/QuickExpenseRouter.swift` → `setUIReady(_:)`, `openQuickExpense`, `closeForm()`; параллельно передай тесты по `stage-20-v1`.
- Остались реализация, независимая техническая проверка, опыты владельца на iPhone и оформление POC-12. Архитектурных блокеров не выявлено.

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

1. `stage-executor` координирует этап, учитывает переданное чистое исходное дерево и последующие правки. Сразу назначает `stage-test-writer` новые проверки; сам меняет приложение и Xcode, не читает создаваемые тесты до окончания реализации.
2. `stage-test-writer` независимо пишет только назначенные тесты, передаёт ревизию, соответствие ID методам и пробелы. `stage-executor` сверяет с контрактом по отчёту и **сразу** передаёт обе части `stage-tester`, в том числе после исправлений. Никаких предварительных сборок, запусков, подготовки симулятора или установки на телефон исполнителем.
3. `stage-tester` отвечает за среду, сборки, автотесты, проверку исходников и артефактов, подпись, сводный независимый отчёт. Ревью можно начать параллельно сборке. После сборки приложение на выделенном симуляторе устанавливает и запускает только `ios-ui-tester` по поручению `stage-tester`; при раздельных симуляторах UI можно проверять параллельно тестам. Не смешивать состояние двух прогонов.
4. После проверки доступной технической части `stage-executor` даёт короткие инструкции по одному блоку. Только пользователь устанавливает на iPhone и выполняет ручные опыты. `stage-executor` документирует факты и решения; `stage-tester` независимо сверяет дополненный протокол и все критерии перед закрытием. Повторять технические прогоны после одних документальных правок не требуется при подтверждённой неизменности проверенного кода, конфигурации и сборки.

Все шесть видов проверки обязательны: изменяются код, настройки и видимый путь пользователя, а поведение датчика, разрешений, системного кода, внешних входов и время на устройстве симулятор не доказывает. Дополнительные варианты и условия их применимости указаны у сценариев. Новые модульные тесты не заменяют запуск прежних.

### Карта чтения по ролям

**Навигация по этому файлу:**

- `stage-planner`, подготовка / уточнение — «Краткое задание исполнителю», «Ограничения, решения и блокеры», «Контракт реализации и тестов»; при дефекте — «Исправление» и относящиеся к ID «Результаты и доказательства».
- `stage-executor`, подготовка / реализация — задание, «Стратегия выполнения», своя карта, «Ревизия и владельцы», «API и поведение», «Реализация», «Ограничения, решения и блокеры»; при передаче — «Матрица ID».
- `stage-test-writer`, реализация / исправление — «Контракт реализации и тестов», при возврате только «Исправление» и затронутые ID.
- `stage-tester`, техническая проверка / повтор — контракт, «Критерии приёмки», «Сборка и автотесты», «Ревью», «UI на симуляторе», «Исправление»; документация — «Ручные испытания на iPhone», «Оформление и завершение», фактические результаты.
- `ios-ui-tester`, UI — «UI на симуляторе» и полученные от `stage-tester` сборка, выделенный симулятор и ID.
- `stage-executor`, исправление — «Исправление», факты дефекта, затронутые ID и соответствующий шаг реализации; ручная фаза / документация — «Критерии приёмки», «Ручные испытания на iPhone», «Оформление и завершение», «Результаты и доказательства».

Ниже формат: **применимость | путь от корня → участок | действие**. «Новый файл» означает назначение, не входное чтение.

#### stage-planner — подготовка и уточнение

- обязательное | `AGENTS.md` → §§1–4; `plan.md` → правила и этап 20; `state.md` → точка продолжения | выбрать этап, проверить ограничения; исходно 19 завершён, 20 `pending`.
- обязательное | `project-context.md` → «Приложение и навигация», «Сборка и проверки»; `docs/POC.md` → POC-12, POC-09; `docs/PRD.md` → NFR-08, AC-19 | отделить проверку формы от полной защиты продукта; сверить маршруты и тестовую доступность с исходниками ниже.
- по условию | `state.md` → `evidence` этапа 20 | при продолжении сопоставить новую информацию только с относящимися к ней результатами. Не переносить счётчики этапа 19.

#### stage-executor — реализация

- обязательное | `FinancePOC/QuickExpenseRouter.swift` → `QuickExpenseRouter` | связать отложенный и прямой запросы, предзаполнение, привязку и все способы закрытия с одним допуском.
- обязательное | `FinancePOC/ContentView.swift` → `loadState()` (конец), `body` (панель, первая `.sheet`, `scenePhase`), `AddExpenseSheetView`, `DiagnosticEntryAppender.append` | поставить проверку в единственном месте показа и перед сохранением; сохранить черновик, не потерять обновление состояния и прежнюю диагностику.
- обязательное | `FinancePOC.xcodeproj/project.xcproj` → настройки целей `FinancePOC`, `FinancePOCWidget` | указать причину Face ID в генерируемом plist приложения и синхронно поднять обе версии сборки.
- новый файл | `FinancePOC/ExpenseAuthentication.swift` → типы проверки и адаптер `LAContext` | код только цели приложения.
- новый файл | `FinancePOC/ExpenseAuthenticationView.swift` → `ExpenseAuthenticationView` | тестовый экран внутри существующего окна.
- по условию | `FinancePOC/DiagnosticLog.swift` → `DiagnosticLogPersisting`, `DiagnosticEntry`, `DiagnosticLaunchSourceDetector` | если расходится интерфейс записи; `event` уже строка, `experimentId` необязателен, отдельный файл в Documents, лимит 200.
- по условию | `FinancePOC/ExpenseStore.swift` → `ExpenseFormModel`; `FinancePOC/OpenQuickExpenseIntent.swift`, `FinancePOC/OpenQuickExpensePrefilledIntent.swift` → `requestOpen`; `FinancePOC/WidgetLaunchHandling.swift` → `handleURL`, `handleButton`, `checkLaunchMarker` | если не сохраняется черновик или воспроизводится обход конкретного входа. Установленные связи приведены в «Реализации».
- по условию | ссылки Apple в «Реализации» | при отличии SDK или уточнении системного поведения, не как условие старта.

#### stage-test-writer — реализация и исправление

- обязательное | `FinancePOCTests/QuickExpenseRouterTests.swift` → `QuickExpenseRouterTests`; `FinancePOCTests/OpenQuickExpensePrefilledIntentTests.swift` → `QuickExpenseRouterPresentationBindingTests` | стиль Swift Testing и действующая семантика привязки.
- обязательное | `FinancePOCTests/WidgetLaunchTests.swift` → `FakeDiagnosticLogStore`, `WidgetLaunchHandlingURLTests` | переиспользовать доступную в тестовой цели фикстуру и отделить событие виджета от результата LA.
- по условию | `FinancePOCTests/OpenQuickExpenseIntentTests.swift` → `performOpensSharedRouterForm` | при конфликте тестов за `.shared`; новые тесты обязательно изолированы. При дефекте сверять только исходный сценарий и соседние регрессии.
- новый файл | `FinancePOCTests/QuickExpenseAuthenticationTests.swift` → `QuickExpenseAuthenticationTests` и локальные подмены | только новые ID контракта.

#### stage-tester — проверка и ревью

- обязательное | `plan.md` → «Как выполнять план», этап 20; `FinancePOC.xcodeproj/xcshareddata/xcschemes/FinancePOC.xcscheme` → `BuildAction`, `TestAction`; `FinancePOC.xcodeproj/project.xcproj` → `files`, `targets`, `build-settings` | независимо подтвердить критерии, состав реально собранных целей, подпись и запуск тестовой цели.
- обязательное | `FinancePOC/QuickExpenseRouter.swift` → допуск; `FinancePOC/ExpenseAuthentication.swift` → адаптер; `FinancePOC/ExpenseAuthenticationView.swift` → кнопки; `FinancePOC/ContentView.swift` → `.sheet`, фазы и сохранение; `FinancePOCTests/QuickExpenseAuthenticationTests.swift` → все новые методы | после передачи проверить реализацию и тесты независимо, включая отрицательные эффекты.
- обязательное | `FinancePOC/MyApp.swift` → `onOpenURL`; `FinancePOC/WidgetLaunchHandling.swift` → обращения к роутеру; `FinancePOC/OpenQuickExpenseIntent.swift`, `FinancePOC/OpenQuickExpensePrefilledIntent.swift` → `perform()` | проследить реальные пути к общей проверке, не полагаться на название теста.
- по условию | `FinancePOC/FinancePOC.entitlements`, `FinancePOCWidget/FinancePOCWidget.entitlements` → App Groups; `FinancePOCWidget/TestWidgetView.swift` → `widgetURL` | при расхождении прав или входа с артефактом.
- обязательное при итоговой сверке | `docs/POC.md` → §§4, 6 POC-12; `stages/stage-20.md` → «Результаты и доказательства» | различить доказательства симулятора и устройства, фактическое использование кода и успех общей политики.

#### ios-ui-tester — UI

- обязательное | `stages/stage-20.md` → «UI на симуляторе» | исполнить самостоятельно по переданному назначению; исходники для штатных действий не требуются.
- по условию | `FinancePOC/ExpenseAuthenticationView.swift` → видимые названия действий | при отличиях подписей сверить их со сборкой и сообщить тестировщику.

#### stage-executor — исправление, ручная фаза и документация

- по условию | `stages/stage-20.md` → запись дефекта, ID, счётчик | для исправления открыть только затронутый участок по карте реализации.
- обязательное | `docs/SAFE_UPDATE.md` → §§1–4; `plan.md` → примечание этапа 09 об истечении | до установки дать владельцу стоп-правила и запросить контрольные значения.
- обязательное | `docs/POC.md` → шапка, §4 POC-12, §6 «Результаты», POC-09; `project-context.md` → «Приложение и навигация», «Сборка и проверки» | оформить новый опыт и актуализировать фактические ссылки.
- обязательное | `AGENTS.md` → §§3–4; `plan.md` → этап 20; `state.md` → текущая фаза | пауза либо итог после записи доказательств.

## Контракт реализации и тестов

### Ревизия и владельцы

`stage-20-v1` · `parallel`. Символы определены заранее, файлы не пересекаются. Это единственный контракт. Только `stage-planner` меняет его с повышением ревизии при изменении API, поведения, сценариев или назначения файлов.

- `stage-executor`: изменить `FinancePOC/QuickExpenseRouter.swift`, `FinancePOC/ContentView.swift`, `FinancePOC.xcodeproj/project.xcproj`; создать `FinancePOC/ExpenseAuthentication.swift`, `FinancePOC/ExpenseAuthenticationView.swift`. Документация — `docs/POC.md`, `project-context.md`, служебные итоги `stages/stage-20.md` (только результаты), `plan.md`, `state.md`.
- `stage-test-writer`: создать **только** `FinancePOCTests/QuickExpenseAuthenticationTests.swift`. Действующие тесты не менять. `FinancePOCTests` — размещённая в приложении цель, папка подключается целиком, `ENABLE_TESTABILITY=YES` в Debug, `@testable import FinancePOC` открывает `internal`, но не `private`. Не добавлять общих файлов расширению или публичных точек доступа.

### API и поведение

Модуль `FinancePOC`, доступ `internal`, изоляция `@MainActor` для роутера, адаптера, протокола и вызываемых точек маршрутизации (по настройке цели или явно). Если не указано иначе, вызовы синхронные, не `throws`, без `mutating`. Используются `Foundation`, `SwiftUI`, `LocalAuthentication`. Объявления ниже фиксируют интерфейс, не готовую реализацию.

**Существующее, `FinancePOC/QuickExpenseRouter.swift`.** `QuickExpensePrefill: Equatable`, `init(title: String, amountMinor: Int)`. `@Observable final class QuickExpenseRouter`, `init()`, `static let shared: QuickExpenseRouter`, `var isFormPresented: Bool`, `private(set) var prefill: QuickExpensePrefill?`, `func setUIReady(_ isReady: Bool) -> Void`, `func openQuickExpense() -> Void`, `func openQuickExpense(prefill: QuickExpensePrefill) -> Void`, `func isFormPresentedBinding() -> Binding<Bool>`, `func closeForm() -> Void`. Ограничить запись `isFormPresented` до `private(set)`. **Это флаг предъявления окна запроса**, а не разрешение создать или показать поля. Так сохраняются привязка, отложенный запрос и тесты, включая `perform()` на `.shared`. Единственный допуск к самой форме и действию сохранения — новое `canAccessForm`.

**Новое, `FinancePOC/ExpenseAuthentication.swift`:**

```swift
enum ExpenseAuthOutcome: String, Equatable, Sendable {
    case success, cancelled, denied, unavailable, notEnrolled, lockedOut
    case noPasscode, fallbackRequested, interrupted, failed
}

@MainActor protocol ExpenseAuthenticationContext: AnyObject {
    func canEvaluate(_ policy: LAPolicy, error: inout NSError?) -> Bool
    func evaluate(_ policy: LAPolicy, reason: String, reply: @escaping @MainActor (Bool, (any Error)?) -> Void) -> Void
    func invalidate() -> Void
}
```

`@MainActor final class SystemExpenseAuthenticationContext: ExpenseAuthenticationContext`, `init()` создаёт один новый `LAContext`, методы как в протоколе. Для каждой принятой попытки фабрика создаёт новый объект. Ответ адаптер возвращает на `MainActor`; для тестов допустим синхронный ответ, управляемое удержание и вызов старого ответа. Реальный системный диалог не вызывать из тестов.

**Новое, `FinancePOC/QuickExpenseRouter.swift`, внутри `QuickExpenseRouter`:**

```swift
init(defaults: UserDefaults?, diagnostics: (any DiagnosticLogPersisting)?, makeContext: @escaping @MainActor () -> any ExpenseAuthenticationContext)
private(set) var isProtectionEnabled: Bool
private(set) var isAuthenticating: Bool
private(set) var lastAuthOutcome: ExpenseAuthOutcome?
var canAccessForm: Bool { get }
func enableProtection() -> Void
func disableProtectionAndClose() -> Void
func setScenePhase(_ phase: ScenePhase) -> Void
func authenticate(using policy: LAPolicy) -> Void
```

- Существующий `init()` — независимый экземпляр без сохраняемых настроек, по умолчанию выключено. `.shared` использует новый инициализатор с `.standard`, прежним `FileDiagnosticLogStore` в Documents и системной фабрикой. Считать только флаг `quickExpenseProtectionEnabled` при создании, **до** обработки холодного входа, отсутствие ключа — выключено. `nil` у зависимостей — флаг только в памяти или нет журнала. Начально UI не готов, фаза неактивна, окно закрыто, допуска, попытки и результата нет. Не сохранять разрешение, черновик или ответ LA в настройках.
- `enableProtection()` в покое на активном готовом главном экране сохраняет `true`, не открывает окно и не вызывает LA. Повтор ничего не запускает. Выключение — только явным `disableProtectionAndClose()` **внутри уже подтверждённой активной защищённой формы**: закрыть и очистить запрос без сохранения расхода, сохранить `false`. Пока вход не подтверждён, отключение недоступно и вызов ничего не меняет. Не оставлять на главном экране переключатель обхода.
- При выключенном режиме сохраняется прежний путь: готовое окно допускает форму без LA. При включённом — один запрос, в том числе до готовности UI, удерживает первый набор параметров до закрытия. Повторы не подменяют его. `setUIReady(true)` предъявляет одно окно; без запроса ничего не делает. `canAccessForm` требует готового UI, предъявленного окна и при включённой защите **текущего** успеха в активной сцене. Предзаполнение может находиться в памяти роутера, но не попадает на экран проверки, в доступность или диагностику LA.
- Только явное нажатие из активного защищённого окна без допуска и без текущей попытки начинает проверку. `B` = `.deviceOwnerAuthenticationWithBiometrics`, `D` = `.deviceOwnerAuthentication`; других политик не запускать. Одна проверка `canEvaluate` для выбранной политики; при `false` сразу отказ, без `evaluate`. При `true` один `evaluate` с той же политикой и непустой русской причиной без параметров расхода. Доступность не равна успеху. До ответа `isAuthenticating == true`, `lastAuthOutcome == nil`. Нет автоматического перехода на D, автоповтора или запроса при запуске с иконки.
- Только `(true, nil)` текущей попытки — `.success`. Для ошибок домена LA: `userCancel` → `.cancelled`, `authenticationFailed` → `.denied`, `biometryNotAvailable` → `.unavailable`, `biometryNotEnrolled` → `.notEnrolled`, `biometryLockout` → `.lockedOut`, `passcodeNotSet` → `.noPasscode`, `userFallback` → `.fallbackRequested`, `systemCancel` / `appCancel` → `.interrupted`. Прочее, `false` без ошибки и противоречивый успех с ошибкой — `.failed`. Не выводить отказ в разрешении из одного кода недоступности. После завершения `isAuthenticating == false`, `lastAuthOutcome` отражает исход; при неуспехе остаётся экран проверки с явным повтором, D или закрытием, без тайного допуска.
- `.inactive` скрывает поля и запрещает действия, но не отменяет LA: системный диалог сам может менять фазу. Успех в `.inactive` виден как допуск только при `.active`, если не было `.background`. Фон отзывает успех и прерывает незавершённую попытку, при возврате остаётся тот же запрос за экраном проверки, без автозапуска LA. Уже введённый черновик живёт только в памяти этого окна, снова доступен лишь после нового успеха. `closeForm()`, закрытие привязкой, `setUIReady(false)` при открытом окне сбрасывают запрос, допуск, предзаполнение, результат и черновик. До первого `true` простое отсутствие готовности не исполняет запрос.
- При прерывании сначала лишить попытку права на ответ, затем вызвать `invalidate()` один раз у незавершённого контекста. Нужна идентичность попытки, а не только `isAuthenticating`. Повторный или запоздалый ответ, включая вызванный `invalidate()`, ничего не меняет даже во время новой попытки. Завершившийся контекст не переиспользовать.
- Эффект журнала **J**: на каждую принятую попытку при наличии хранилища ровно одна итоговая строка `experimentId = "POC-12"`, `event = "expense_authentication"`, `availability = "biometrics"` для B или `"deviceOwner"` для D (запрошенная политика, не доказанный метод), `resultText = outcome.rawValue`. Существующие дата и источник запуска; без произвольных ошибок, параметров формы, кода или биометрических данных. Писать при завершении, в том числе отказе на `canEvaluate` и прерывании (`interrupted`), не при показе, нажатии до принятия, повторе, отзыве уже полученного успеха или позднем ответе. Ошибка журнала не даёт разрешения, не вызывает повторную проверку и не подменяет исход. При аварийном завершении процесса не обещать финальной строки.

**Существующие зависимости для матрицы** (статические методы без создания экземпляра):

- `FinancePOC/OpenQuickExpenseIntent.swift` → `OpenQuickExpenseIntent`: `static func requestOpen(router: QuickExpenseRouter) -> Void`; `FinancePOC/OpenQuickExpensePrefilledIntent.swift` → `OpenQuickExpensePrefilledIntent`: `static func requestOpen(router: QuickExpenseRouter, prefill: QuickExpensePrefill) -> Void`. В существующем тесте `OpenQuickExpenseIntent().perform()` — `@MainActor func perform() async throws -> some IntentResult`.
- `FinancePOCWidget/WidgetLaunch.swift` включён в `FinancePOC`: `WidgetLaunch` → `static var quickExpenseURL: URL { get }`. `FinancePOC/WidgetLaunchHandling.swift` → `WidgetLaunchHandling`: `static func handleURL(_ url: URL, diagnostics: any DiagnosticLogPersisting, router: QuickExpenseRouter = .shared) -> Void`.
- `FinancePOC/DiagnosticLog.swift` → `DiagnosticLogPersisting: Sendable`, `func loadEntries() -> DiagnosticLogLoadResult`, `func saveEntries(_ entries: [DiagnosticEntry]) throws -> Void`; читать `DiagnosticEntry.event: String`, `experimentId`, `availability`, `resultText: String?`. В модуле `FinancePOCTests`, `FinancePOCTests/WidgetLaunchTests.swift` → `final class FakeDiagnosticLogStore`, `init()`, `private(set) var entries: [DiagnosticEntry]`. Допустима локальная бросающая подмена протокола.

### Матрица ID

`T` = новый `FinancePOCTests/QuickExpenseAuthenticationTests.swift`, тип `QuickExpenseAuthenticationTests`; `T.method` ниже — точный метод этого типа. Все новые ID пишет `stage-test-writer`, проверяет исполнение `stage-tester`. `R` — свежий роутер с отдельным `UserDefaults(suiteName:)` на UUID (очистить только свою область), `FakeDiagnosticLogStore()` и фабрикой управляемых контекстов со счётчиками, порядком вызовов и сохранёнными ответами. Если не сказано иначе: `setScenePhase(.active)`, `setUIReady(true)`, `enableProtection()`, запрос ещё не предъявлен. `P` = `QuickExpensePrefill(title: "Test", amountMinor: 85_000)`. `J(B, …)` и `J(D, …)` проверять по всем полям выше и точному количеству. Тесты без задержек, `.shared`, реальных файлов расходов и диалогов. Наборы ошибок можно параметризовать.

| ID | Критерий plan.md | Реальный символ | Исходное состояние и вход | Вызов | Ожидаемый результат, ошибка и побочные эффекты | Тестовый файл и тип.метод |
|---|---|---|---|---|---|---|
| A01 | 20.2, режим | `QuickExpenseRouter.enableProtection`, `canAccessForm` | Новая область, режим выключен | Открыть, закрыть, включить дважды, пересоздать R с той же областью, открыть | Сначала прежняя форма; затем защита включена, доступа нет; ни контекста, ни J | T · `T.modeSurvivesRestartWithoutAccess` |
| A02 | 20.2, «Команды» | `OpenQuickExpenseIntent.requestOpen`, `setUIReady` | Защита сохранена, новый R до готовности | Запрос ×2, B до готовности, готовность ×2, B до активации, активировать | До готовности окна нет, далее одно окно без допуска; автоматических и преждевременных вызовов LA и J нет | T · `T.coldIntentWaitsForExplicitAuthentication` |
| A03 | 20.1–2, успех | `QuickExpenseRouter.authenticate(using:)` | «+» через `openQuickExpense()` | B, ещё B и D до ответа, затем успех B, повтор ответа и B | Один контекст, проверка → вызов B, до ответа доступа и J нет; после один допуск, только J(B, success) | T · `T.onlyCurrentSuccessGrantsAccessOnce` |
| A04 | 20.1, отмена и отказ | `authenticate(using:)`, `lastAuthOutcome` | Окно с P, B доступна | B → `false` и по очереди `userCancel`, `authenticationFailed`, `userFallback`, `systemCancel`, `appCancel` на свежих R | Точное соответствие исходов; нет допуска, D и повтора; по одной J, P не подменено | T · `T.rejectedRepliesKeepFormLocked` |
| A05 | 20.1, недоступность | `authenticate(using:)`, `ExpenseAuthenticationContext.canEvaluate` | Окно, B недоступна | Для `biometryNotAvailable`, `biometryNotEnrolled`, `biometryLockout` вернуть `false` с ошибкой | Нет `evaluate` и допуска, J(B, unavailable / notEnrolled / lockedOut) соответственно; не запускать D | T · `T.unavailableBiometryDoesNotEvaluate` |
| A06 | 20.1, запасной путь | `authenticate(using:)` | После отказа B | Явно D → успех | Два разных контекста, D проверена и вызвана один раз; J(B, denied) → J(D, success), одна разрешённая форма | T · `T.deviceOwnerNeedsSeparateSuccess` |
| A07 | 20.1, нет кода / отмена | `authenticate(using:)` | Отдельно D недоступна или доступна | `passcodeNotSet` на проверке; `userCancel` на ответе | Соответственно 0 или 1 `evaluate`, J(D, noPasscode / cancelled), допуска нет | T · `T.deviceOwnerFailureNeverUnlocks` |
| A08 | 20.1, неизвестный сбой | `authenticate(using:)` | Открыто окно | B: `false` без ошибки на проверке или ответе, чужой домен с кодом LA, `true` с ошибкой | Каждый вариант закрыт для ввода, по одной J(B, failed), повтор возможен только явно | T · `T.ambiguousResultsFailClosed` |
| A09 | 20.2, предзаполнение | `OpenQuickExpensePrefilledIntent.requestOpen`, `isFormPresentedBinding` | До готовности P, затем другой набор | Готовность, повтор при проверке и после успеха, закрыть через `wrappedValue = false`, открыть через `true` | Только P для первого допуска; затем `prefill == nil`, новый запрос закрыт для ввода, J(B, success) одна | T · `T.prefillBelongsToOneProtectedRequest` |
| A10 | 20.2, виджет | `WidgetLaunchHandling.handleURL` | Один валидный `WidgetLaunch.quickExpenseURL` | Обработать с R и тем же журналом, отменить B, закрыть | Одна `widget_launch_requested` → J(B, cancelled), нет доступа и иных строк; повтор готовности не открывает окно | T · `T.widgetLinkCannotBypassAuthentication` |
| A11 | 20.2, системная пауза | `setScenePhase`, `canAccessForm` | B выполняется | `.inactive`, успех, `.active` дважды | В неактивной фазе нет доступа; затем допуск один, без отмены и второго контекста, J(B, success) одна | T · `T.inactiveDefersAccessWithoutRestart` |
| A12 | 20.2, фон | `setScenePhase`, `authenticate(using:)` | Уже подтверждён P | `.inactive` → `.background` → `.active`, затем новая B | Сразу нет доступа, тот же запрос и P; нет автоматической LA и лишней J; доступ лишь после второго успеха, две J(B, success) | T · `T.backgroundRevokesGrantUntilNewSuccess` |
| A13 | 20.2, гонка | `setScenePhase`, `authenticate(using:)` | B удерживает ответ | В фон дважды, вернуть, начать D, доставить старый успех B, затем отмену D | Одно прерывание и `invalidate`, поздний ответ не разблокирует и не завершает D; только J(B, interrupted) → J(D, cancelled) | T · `T.lateSuccessCannotCompleteNextAttempt` |
| A14 | 20.2, закрытие | `closeForm`, `isFormPresentedBinding`, `setUIReady` | P, попытка B начата | Отдельно закрытие, сброс привязки, потеря готовности; `invalidate` возвращает `appCancel`, затем старый успех, повтор готовности | Окно закрыто, P, исход и допуск сброшены, один `invalidate`, только J(B, interrupted); запроса не осталось | T · `T.dismissalInvalidatesBeforeCallback` |
| A15 | 20.2, запрет обхода | `disableProtectionAndClose()` | Защита включена | Вызвать до запроса, на экране проверки, в попытке и в `.inactive` после успеха; затем активно после успеха | До последнего вызова режим сохранён; последний закрывает и очищает, новый R с той же областью без защиты; только J за попытку | T · `T.onlyAuthorizedFormCanDisableProtection` |
| A16 | 20.1, ошибка диагностики | `authenticate(using:)` | Журнал бросает при записи | B → отказ, затем явная D → успех | Результаты не зависят от записи, два обращения к сохранению, нет самоповторов или досрочного доступа | T · `T.diagnosticFailureDoesNotDecideAccess` |
| R01 | 20.2, регрессия | `QuickExpenseRouter.setUIReady` | `init()`, запрос до UI | Готовность, закрыть, повторить готовность | Нет повторного предъявления | существующий `FinancePOCTests/QuickExpenseRouterTests.swift` · `QuickExpenseRouterTests.deferredRequestExecutesOnlyOnceOnRepeatedUIReady` |
| R02 | 20.2, реальный интент | `OpenQuickExpenseIntent.perform()` | `.shared`, UI готов | `try await` вызов | Окно запрошено; это не доказательство допуска | существующий `FinancePOCTests/OpenQuickExpenseIntentTests.swift` · `OpenQuickExpenseIntentRoutingTests.performOpensSharedRouterForm` |
| R03 | 20.2, привязка | `isFormPresentedBinding()` | Обычный режим с P | Сброс привязки | Окно и P сброшены | существующий `FinancePOCTests/OpenQuickExpensePrefilledIntentTests.swift` · `QuickExpenseRouterPresentationBindingTests.dismissingThroughBindingClearsPrefill` |

## Реализация

1. Начать с роутера. Сохранить одну точку приёма обоих вариантов запроса, различать ожидающий запрос без параметров и отсутствие запроса. Не связывать готовность хранилища с активностью сцены. Настроить `.shared` до первого интента; не восстанавливать разрешение из настроек. Свести завершение попытки, запись J через `DiagnosticEntryAppender.append` и инвалидирование к однократным переходам на главном акторе.
2. В `ExpenseAuthentication.swift` обернуть системные методы без собственных механизмов аутентификации. Для ответа подходит `LAContext.evaluatePolicy(_:localizedReason:) async throws -> Bool` с возвратом результата на главном акторе. Не вызывать `canEvaluatePolicy` из системного блока ответа и не кэшировать его результат. Отдельно обрабатывать ошибку проверки доступности. В `project.xcproj` только приложению с `GENERATE_INFOPLIST_FILE=YES` задать `INFOPLIST_KEY_NSFaceIDUsageDescription`, например «Face ID нужен, чтобы подтвердить открытие формы быстрого расхода». Обеим целям поднять `CURRENT_PROJECT_VERSION` с 19 до 20 при неизменной базе, сохранить `MARKETING_VERSION=1.0`, Team, Bundle ID, группы и подпись.
3. В `ContentView` добавить компактное действие в панель, не вытесняя существующие список и диагностику: включение с пояснением границ режима и необходимости доступного системного способа; при включении видимый признак защиты. Путь к тестовому экрану — «+» или внешний запрос. Внутри **первого существующего** `.sheet` показывать `ExpenseAuthenticationView` с объяснением, действиями «Проверить биометрию», «Подтвердить через iOS» (возможен код устройства), «Отмена», состоянием ожидания и понятным результатом неуспеха. Не называть вторую кнопку принудительным вводом кода. Выход из проверки закрывает запрос; системная отмена не запускает новый диалог.
4. В этом же окне только при допуске строить `AddExpenseSheetView`. Вынести состояние введённого названия и `ExpenseFormModel` на время жизни окна выше условной ветки; инициализировать один раз из исходного запроса, не повторять при смене фазы или перерисовке, очищать при закрытии. При `.inactive` сразу скрыть защищённые поля, в том числе для доступности и взаимодействия; не ограничиваться размытой накладкой. Перед `formModel.save(into:)` синхронно проверить актуальный допуск и активность для защищённого режима. Сохранить существующий путь записи и отмены. Выключение с явным предупреждением о закрытии без сохранения — отдельное действие в подтверждённой форме.
5. Передать начальный `scenePhase` при подключении UI и все изменения, не оставлять ранний `guard phase == .active` перед уведомлением роутера. Сохранить `refreshState()` при активации и проверку маркера виджета. Обработать свайп и программное закрытие без сброса уже следующего запроса. Проверено: `ContentView` — единственное место создания `AddExpenseSheetView`; `OpenQuickExpenseIntent` и `OpenQuickExpensePrefilledIntent` вызывают роутер, `MyApp.onOpenURL` ведёт к `WidgetLaunchHandling.handleURL`, там и в `handleButton`/`handleShortcutType` вызывается `openQuickExpense()`. Менять вызывающие стороны не нужно.
6. Сверить ID и отдать техническую проверку по стратегии. Оформлять результат POC-12 только по наблюдениям. Код и тесты без комментариев, идентификаторы английские, интерфейс русский.

Основания по Apple: [NSFaceIDUsageDescription](https://developer.apple.com/documentation/bundleresources/information-property-list/nsfaceidusagedescription), [биометрическая политика](https://developer.apple.com/documentation/localauthentication/lapolicy/deviceownerauthenticationwithbiometrics), [политика владельца](https://developer.apple.com/documentation/localauthentication/lapolicy/deviceownerauthentication), [проверка доступности](https://developer.apple.com/documentation/localauthentication/lacontext/canevaluatepolicy(_:error:)), [оценка политики](https://developer.apple.com/documentation/localauthentication/lacontext/evaluatepolicy(_:localizedreason:reply:)), [инвалидирование](https://developer.apple.com/documentation/localauthentication/lacontext/invalidate()). На iOS D может начать с биометрии, а `invalidate()` прерывает незавершённую проверку и делает контекст непригодным для повторного использования.

## Критерии приёмки

| ID | Обязательный результат и доказательство | Ответственный за подтверждение |
|---|---|---|
| K1 | Новая сборка содержит ключ с объяснением, подписана с расширением и устанавливается без потери данных: B1–B2, H0 | `stage-tester` — артефакты; пользователь — установка и сверка |
| K2 | Тестовый экран, раздельные успех, отмена, отказ, недоступность и запасной путь: A03–A08, A16, U2, H1–H3; фактический способ и ошибки указаны без догадок | `stage-tester` — тесты и ревью; `ios-ui-tester` — UI; пользователь — системные исходы |
| K3 | Все пути к форме защищены, холодный запрос не теряется, до допуска и при отмене нет расхода, после успеха одна форма: A01–A02, A09–A10, A15, R01–R03, V1, U1–U2, H1, H4–H5 | `stage-tester` — логика и связи; `ios-ui-tester` — видимость; пользователь — внешние входы |
| K4 | Повторная активация не даёт обхода или дублей, черновик не утрачен, запись только по явному действию: A11–A14, V2, H6–H7, сравнение ID, журнала и баланса | `stage-tester` — переходы и ревью; пользователь — эффект на iPhone |
| K5 | Протокол с затратами времени, ценой запасного пути, ограничениями и доказательствами для POC-12, матрица и карта согласованы с фактами | `stage-executor` — запись; `stage-tester` — независимая итоговая сверка |

### Сборка и автотесты

- **B1, обязательно, `stage-tester`.** Подтвердить доступные Xcode/SDK, схему `FinancePOC` проекта `FinancePOC.xcodeproj`, конфигурацию Debug и подходящий симулятор. В проекте Swift 5.0, `MainActor`, приложение и расширение — iOS 27.0, у тестов нет собственного переопределения проектной 27.3. Сверить эффективные параметры, выбрать совместимый runtime. Собрать симуляторную версию и выполнить весь `FinancePOCTests` (Swift Testing, `TestAction` с `skipped=NO`). Сохранить фактические параметры, результаты сборки, предупреждения, число выполненных/пропущенных, соответствие ID конкретным методам и вариантам, ссылку на отчёт/результат прогона. Не полагаться на историческое число тестов.
- **B2, обязательно, `stage-tester`.** Собрать подписанный вариант `iphoneos` для установки пользователем. Проверить готовые plist приложения и встроенного `PlugIns/FinancePOCWidget.appex`: непустая причина Face ID именно в приложении, версии совпадают, прежние идентификаторы, встраивание, подписи, согласованные Team и App Groups, актуальные даты профилей. Сообщить сборку и срок годности, не публиковать профили, секреты и идентификаторы устройств. Если Xcode переподписал при пользовательской установке, сверить именно установленный вариант по соответствующему продукту сборки. Фактические команды, назначения и параметры подписи определяет `stage-tester`; не снимать требования при ошибке среды.

### Ревью

- **V1, обязательно, `stage-tester`.** Независимо проследить от каждого доступного входа до построения полей и до кнопки записи; проверить отсутствие второго незащищённого пути, обхода при выключении режима, преждевременной инициализации из настроек с неверным флагом и утечки предзаполнения. Сверить реальные `LAContext`, выбор политики, обработку ошибки, отсутствие повторного использования и принудительного открытия по `canEvaluate`. Проверить, что тесты проверяют и количество вызовов, а не только итоговый `Bool`.
- **V2, обязательно, `stage-tester`.** Сопоставить закрытие, фон, `.inactive`, поздние ответы и списание с A11–A16. Для каждого непринятого действия — ноль строк J, для принятой попытки — одна после исхода при исправном журнале. Проверить, что результат LA сам не вызывает `ExpenseFormModel.save`, `AddExpensePersistence.persistNewExpense`, `expense_saved`, публикацию снимка или перезагрузку timeline по источнику «форма». Отделять `app_launch`, `widget_launch_requested` и штатную подготовку клавиатуры при запуске. После явного успешного сохранения `FinancePOC/WidgetSnapshotPublisher.swift` → `publish` запрашивает обновление дважды (`WidgetKind.test`, затем `WidgetKind.keypad`), но пишет одну общую строку о запросе. Зафиксировать файлы/символы и вывод по эффектам. Показ полей, фактические действия SwiftUI, системный диалог и интеграция записи проверяются U/H: приватные обработчики и распознавание недоступны тестовой цели, не раскрывать их ради теста.

### UI на симуляторе

`ios-ui-tester` получает от `stage-tester` совместимый выделенный симулятор с изолированными демо-данными и сборку B1. Не стирать устройства и пользовательские данные. Установить, открыть, проверить версию. Начинать с выключенной защитой в чистом тестовом окружении. Для каждого ID вернуть шаги, экран/дерево доступности до и после, значения, результат, путь к обезличенным доказательствам или точное препятствие.

1. **U1, обязательно.** Зафиксировать баланс и список, открыть «+» без защиты, убедиться в одной обычной форме, ввести 850, отменить. Исходные данные не изменились. Включить тестовую защиту; виден её статус, нет самопроизвольного запроса LA.
2. **U2, обязательно.** Перезапустить без удаления, открыть «+». Видны объяснение и оба способа, нет полей «Название», «Сумма» и действия «Сохранить» даже в дереве доступности. Запросить B; на симуляторе без регистрации получить недоступность, при системном диалоге отменить. Проверить безопасный результат, отсутствие автоматического D, закрыть экран, повторно открыть и смахнуть. Не появилось формы ввода или записи, баланс не изменился, журнал содержит один итог принятой попытки и ни одного `expense_saved` за опыт. Если среда не даёт пройти конкретный системный исход, описать фактически доступную ветвь; отсутствие возможности выполнить обязательный UI не выдавать за успех.
3. **U3, дополнительно** при доступной управляемой симуляции Face ID: смоделировать несовпадение и совпадение раздельно, проверить повторную блокировку при уходе домой с черновиком, явную повторную проверку и отмену. Полезно для поиска вспышки полей, потери черновика и циклов показа до выдачи шагов владельцу. Не засчитывать за H.

### Ручные испытания на iPhone

Все H обязательны на реальном iPhone в пределах доступных возможностей. `stage-executor` передаёт шаги порциями, пользователь выполняет и сообщает факты. Не путать системную разблокировку телефона, разрешение на Face ID и оценку LA приложением. Не записывать лицо, код, экран ввода кода, реальные суммы, данные аккаунта или профили. Для сравнения достаточно времени по секундомеру/оценки с указанием метода и обезличенных строк журнала.

**H0 — до и после установки.** До обновления узнать фактическую сборку и срок старого профиля, если доступен; не переносить дату давнего профиля из протокола. На старой сборке записать метку, число `N`, первый/последний ID, баланс `S`, сделать и найти внешнюю копию через «Файлы». Если профиль уже истёк, нет проверенной копии или есть риск утраты — остановиться до решения владельца, сохранить доступные доказательства для POC-02 согласно примечанию этапа 09; не менять часы. После B2 пользователь устанавливает поверх без удаления с теми же Team и Bundle ID, закрывает и открывает без отладчика. До любого импорта сверить всё с исходным, новую версию и `app_launch`. Любая потеря/расхождение — стоп, не восстанавливать для сокрытия дефекта. Обязательную контрольную запись после обновления совместить с H1.

**H1 — базовый путь и успех.** Записать модель, iOS/сборку, дату и исходные разрешения. Без защиты замерить «+» → готовые поля, отменить. Включить защиту, «+» → объяснение → B, при первом запросе разрешить Face ID, пройти распознавание. До успеха полей нет, после — одна пустая форма, сам успех не списывает деньги. Ввести 850 ₽, сохранить один раз. Ожидаются `N+1`, один новый ID, `S−850 ₽`, прежняя метка; после перезапуска с иконки всё совпадает, режим включён, форма сама не появляется. Это новая база сравнений.

**H2 — отмена и отказ раздельно.** Открыть защищённый запрос. Отменить системную проверку до успешного распознавания, затем закрыть экран приложения; вернуться из фона. Нет полей, отложенного допуска или новой записи. Отдельно проверить непризнание владельца без серии попыток до блокировки, отметить точную реакцию iOS, сообщение и итог приложения. Если система даёт только повтор или отмену, не называть это полученным `authenticationFailed`. Отдельно зафиксировать отказ в доступе приложению в H3. Не вводить неверный код и не провоцировать блокировку устройства.

**H3 — недоступность и системный запасной путь.** Только с согласия владельца записать исходное состояние и временно запретить Face ID **только FinancePOC**, если такой системный переключатель доступен. Не удалять биометрию, не отключать и не менять код или защиту телефона. Повторить B, зафиксировать недоступность, причину и отсутствие формы. Явно выбрать D: сначала отменить системный запрос, затем повторить и при предложении ввести правильный код только в системном интерфейсе. Отметить, предлагался ли код, каким способом реально прошла проверка, сколько заняла, открылась ли одна форма. Отменить форму без записи. Вернуть исходное разрешение даже при неполном опыте и проверить доступность B. Если нет переключателя или пути к коду, зафиксировать точку ограничения, не выдавать успех D через биометрию за проверку кода. Не заменять недоступный сценарий опасными действиями.

**H4 — «Команды».** Выгрузить приложение, запустить именно «Быстрый расход» без параметров. На экране проверки отменить, убедиться в отсутствии записи. Повторить из фона, успешно подтвердить, получить одну форму, отменить. Если доступно в «Командах», отдельно вызвать «Быстрый расход (форма)» с условными `Test`, 850 ₽: до допуска нет параметров в UI приложения, после успеха только один корректно предзаполненный запрос. Не перенастраивать Back Tap и не возобновлять сравнительные замеры отклонённого варианта 12В. Для недоступного действия записать причину.

**H5 — другие доступные входы.** По очереди коснуться тела малого виджета вне «+» и запустить ранее назначенную команду с экрана блокировки. Для каждого зафиксировать состояние процесса и устройства, шаги до проверки приложения и результат. Разблокировка iOS сама не даёт доступа к полям. Попробовать отмену, затем отдельный успешный вход и отмену формы. Должны оставаться исходные для опыта ID и баланс. Не менять назначение контрола без согласия, недоступность документировать отдельно. Фоновая команда сохранения не подходит для этих действий.

**H6 — фон и повтор.** В подтверждённой форме набрать `12,50`, не сохранять, уйти на домашний экран и вернуться. До повторного подтверждения не видно полей и нет доступа к записи. При доступности повторить открывающий запрос, пока окно уже предъявлено. После нового успеха — одна форма с тем же черновиком, без подмены, отменить. Отдельно уйти в фон во время проверки, если iOS позволяет: старый ответ не открывает форму при возврате. Не считать краткую системную `.inactive` уходом в фон. Зафиксировать доступность, отсутствие дублей и потерь.

**H7 — сверка и выход.** Проверить журнал и данные после перезапуска. В H2–H6 и при отключении не должно быть новых ID, списаний, `expense_saved` или публикаций от формы. В H1 при штатном сохранении после J успеха — один `expense_saved` с новым ID, далее одна `widget_snapshot_saved` и одна `widget_timeline_reload_requested` от формы; сверить сохранность, не требовать мгновенной перерисовки виджета. По завершении успешно подтвердить новый запрос, явно выключить тестовый режим с закрытием без записи, перезапустить и проверить обычный «+» → отмена. Зафиксировать итоговую настройку.

**Что передать по каждому H:** исходное состояние, маршрут, запрошенная политика, разрешение, фактические системные запросы и действия, результат/ошибка, число окон и форм, изменения числа ID, баланса и соответствующие строки с временем. Для успешного пути B и доступного D отдельно измерить вход → экран проверки → нажатие → доступные поля, для H1 также до сохранения; выделить первый запрос разрешения и системную разблокировку. Сравнить с базой без защиты, указать дополнительное время и число действий, отличать оценку от измерения. Не устанавливать новый порог скорости как условие успеха.

## Исправление

`stage-tester` возвращает дефект с ID, условиями, ожидаемым и фактическим эффектом, воспроизведением и доказательством. `stage-executor` фиксирует связь «дефект → ID → регрессия», координирует исправление в границах владельцев. Недостающий сценарий/изменение контракта — к `stage-planner` до правки, без адаптации ожиданий под ошибку. После сверки сразу вернуть `stage-tester` на затронутые ID и обязательную регрессию. Изменение кода требует новой сборки и проверки актуальности ручных свидетельств. Не более двух автоматических циклов исправления и перепроверки на этап, вести счёт сквозь паузы; исключение только по явному поручению для нового ручного дефекта по `AGENTS.md` §4.

## Оформление и завершение

1. `stage-executor` сначала пишет в журнал ниже факты по ID, ревизию, версии, проверенные файлы, среду, ссылки на обезличенные доказательства, отчёты, статусы `PASS` / `FAIL` / `NOT_RUN`, дефекты и счётчик. При ожидании владельца оставить `in_progress`, `waiting_for: user_verification`, ссылку на этот журнал и следующий H в `state.md`; обновить краткую строку этапа 20 в `plan.md`. При продолжении проверить совпадение сборки и условий.
2. В `docs/POC.md` до испытаний оставить «Не проверено». После — §6 POC-12 перед «Решение о переходе»: дата, сборка, среда, разрешения, шаги, ожидание/факт, времена, ошибки подписи/доступа, доказательства, доступность кода, ограничения, последствия и стоимость защиты. Согласовать с шапкой и строкой §4. Результат возможности `PASS` / `PARTIAL` / `FAIL` / `BLOCKED` отличать от прохождения проверок. Не отмечать переход к MVP и не переписывать POC-09.
3. При недоступной зависимости назвать ID, зависимый опыт пометить `BLOCKED`, проверить остальное. Воспроизводимое ограничение платформы с доказательством и выводом допустимо для исследования, но не `PASS` функции. Существенную замену опыта согласовать с пользователем. Дефект реализации, отсутствие обязательной проверки или ожидание наблюдений не считать завершением.
4. `stage-executor` обновляет `project-context.md` по фактическим точкам входа, типам, режиму и тестам без локальных данных, статусов и прогнозов. Расхождений в проверенных участках текущей карты не выявлено; `project.xcproj` — фактическое имя файла. Перед завершением получить независимую итоговую сверку `stage-tester` по K1–K5. Только затем записать итог со ссылкой в `plan.md` и последнюю точку в `state.md`. Не делать Git-коммитов.

## Ограничения, решения и блокеры

- Пользователь выбрал 12Б для быстрого фонового ввода, отклонил 12В как основной вариант, оставил «+» малого виджета без переделки и принял ограничения большой клавиатуры (`docs/POC.md` → POC-08, POC-06). После POC-09 хочет сохранить выбор входов, предпочтение между контролом и Back Tap не определено. Эти решения не пересматривать.
- Этап 20 проверяет **доступ к форме приложения**, не защиту всех данных и всех способов записи. `SaveQuickExpenseIntent` и клавиатура большого виджета записывают без этой формы; баланс, журнал и копии остаются доступны. Явно назвать это ограничением вывода для NFR-08/AC-19. Не объявлять защищённым весь продукт. Расширение защиты на эти маршруты, новый PIN, изменение хранения или прав — вне согласованной задачи; при необходимости остановиться и запросить отдельное решение.
- Локальный флаг режима — настройка опыта, не секрет и не подтверждение личности. Пока не доступен ни один системный метод, защищённая форма остаётся закрытой, без аварийного обхода; главный экран и экспорт остаются доступны. Не предлагать переустановку с удалением. Разрешение на изменение системных настроек и реальные наблюдения получает исполнитель на ручной фазе; на момент планирования блокера старта нет.

## Результаты и доказательства

### Прогон 1 — независимая техническая проверка · вердикт `FAIL` (цикл 1 из 2)

2026-12-23, ревизия `stage-20-v1`, реализация завершена (параллельный режим с `stage-test-writer`). Корень артефактов `<V>` = `/private/var/folders/f0/my0p3wrx0xs2mpz8qg6234200000gn/T/opencode/stage-20-v1-verification`, каталог прогона `<V>/cycle1`. Дерево на старте этапа: чистое; посторонний бинарный `UserInterfaceState.xcuserstate` — не этап.

Реализовано (затронутые файлы): `QuickExpenseRouter.swift` — защита (`isProtectionEnabled`, флаг `quickExpenseProtectionEnabled` в `.standard`), `canAccessForm`, попытки с UUID и отзывом поздних ответов, `enableProtection`/`disableProtectionAndClose`, `setScenePhase`, J-журнал через `DiagnosticEntryAppender.append` (event `expense_authentication`, experimentId `POC-12`); `ExpenseAuthentication.swift` (новый) — `ExpenseAuthOutcome`, протокол `ExpenseAuthenticationContext`, `SystemExpenseAuthenticationContext` (один `LAContext`, async `evaluatePolicy`); `ExpenseAuthenticationView.swift` (новый) — экран проверки («Проверить биометрию», «Подтвердить через iOS», «Отмена», ожидание, результат неуспеха); `ContentView.swift` — `QuickExpenseSheetView` (черновик названия и `ExpenseFormModel` выше ветки `canAccessForm`), синхронный gate сохранения, действие включения защиты и статус в панели, начальный `scenePhase` и его изменения; `project.xcproj` — `INFOPLIST_KEY_NSFaceIDUsageDescription` (только приложение), `CURRENT_PROJECT_VERSION` 19→20 (обе цели); `QuickExpenseAuthenticationTests.swift` (новый) — `QuickExpenseAuthenticationTests`, A01–A16, 29 вариантов.

PASS прогона 1: окружение, схема, build settings, дерево/`git diff --check`, V1, V2 (статически), подключение исходников, отсутствие комментариев, пять трактовок контракта; B1-сборка приложения и B2-подписанная сборка — после исправления D20-01. FAIL: компиляция тестовой цели — 0 тестов (`b1-tests.log`, `b1-tests.xcresult`, totalTestCount=0, строки 1184–1208 и 1355–1357).

Дефекты и исправления прогона 1:

- D20-01 [critical, B1/B2/K1–K4]: отсутствие `import LocalAuthentication` в `ExpenseAuthenticationView.swift` (member import visibility, строки 23/27). Исправил исполнитель (импорт, строка 1). Регрессия B1/B2 — PASS (прогон 2).
- D20-02 [minor, контракт J, A03–A16]: `expectJournal` не сверял `entry.source`. Исправил автор тестов (`#expect(entry.source == DiagnosticLaunchSourceDetector.detect())`, ~строка 952). Регрессия — исполнение подтверждено (прогон 2).

Обнаружены в прогоне 1, исправлены в цикле 2:

- D20-03 [critical, B1/тестовая цель]: `rawPolicies` возвращала `[UInt]` вместо фактического типа `LAPolicy.rawValue` (`Int`) — 12 ошибок компиляции, 0 выполненных тестов. Исправил автор тестов (тип `[Int]`, строка 928). Регрессия — PASS (прогон 2).
- D20-04 [major, K2/K3/U1–U2]: кнопка «Включить защиту формы…» не открывает алерт — 7 воспроизведений в U1 (экран и дерево AX не меняются). Гипотеза: цепочка нескольких `.alert` на одном view внутри `NavigationStack { Group {…} }`. Исправил исполнитель (перенос алерта на корневой `VStack` `mainScreen(store:)`). Регрессия U1 — FAIL (прогон 2): дефект не устранён.

U1 FAIL (включение защиты невозможно), U2/U3 NOT_RUN (предусловие недостижимо; для U3 дополнительно нет управляемой симуляции Face ID в headless-среде). H0–H7 NOT_RUN. Счётчик циклов: 1 из 2.

### Прогон 2 — повторная проверка после исправлений цикла 2 · вердикт `FAIL` (цикл 2 из 2, циклы исчерпаны)

Каталог прогона `<V>/cycle2`; хеши исходников до и после сборок/UI совпадают (`source-revision.txt`, `source-hashes-after-ui.txt`). Условия: Xcode 27.3/SDK 27.3, Debug; симуляторы iPhone 18 Pro (`F926E9F1…`, UI) и iPhone 18 Pro Max (`9605A9CB…`, тесты), раздельные DerivedData.

PASS прогона 2 (фактически выполнено):

- B1-сборка: `** BUILD SUCCEEDED **` (`b1-build.log`, `b1-build.xcresult`).
- B1 полный прогон тестов: **285/285, 35 suites, failed=0, skipped=0**; обнаружены и выполнены все 29 вариантов A01–A16 и R01–R03 (`b1-tests.log`, `b1-tests.xcresult`, `b1-tests-summary.json`, `b1-stage20-tests.txt`).
- По ID (прогон 2): A01 — 1/1; A02 — 1/1; A03 — 1/1; A04 — 5/5 (ошибки LA −1, −2, −3, −4, −9); A05 — 3/3 (LA −6, −7, −8); A06 — 1/1; A07 — 2/2; A08 — 5/5; A09 — 1/1; A10 — 1/1; A11 — 1/1; A12 — 1/1; A13 — 1/1; A14 — 3/3 (`.bindingFalse`, `.closeForm`, `.uiNotReady`); A15 — 1/1; A16 — 1/1 (обе записи `ThrowingDiagnosticLogStore.savedBatches`); R01, R02, R03 — обнаружены и выполнены. Все PASS.
- Регрессии: D20-01 — PASS (обе сборки скомпилировали файл экрана); D20-02 — PASS (утверждение `entry.source` фактически выполнено во всех прошедших вариантах A03–A16); D20-03 — PASS (тестовая цель скомпилирована, полный прогон состоялся).
- B2: подписанная сборка `generic/platform=iOS` — приложение 1.0 (20), встроен `PlugIns/FinancePOCWidget.appex`, непустая русская `NSFaceIDUsageDescription` в приложении, прежние Bundle ID/Team/App Group, `codesign --verify --deep --strict` OK; профили действительны на момент проверки: приложение до 2026-12-27T09:37:56Z, расширение до 2026-12-27T09:37:59Z (`b2-build.log`, `b2-inspection.txt`, `b2-codesign.log`). Артефакт `<V>/cycle2/device-derived/Build/Products/Debug-iphoneos/FinancePOC.app` технически валиден, но не передан владельцу как принятая сборка из-за открытого D20-04.
- V1, V2 — PASS (статически, переиспользованы для текущей ревизии: отличие от прогона 1 ограничено переносом алерта в `ContentView.swift` и одной строкой теста) (`v1-v2-current-routes.txt`).
- Структурное ревью правки D20-04 — PASS (алерт единственный на корневом `VStack` `mainScreen`; кнопка в той же иерархии; биндинг `@State` валиден; шесть прежних алертов не изменены); это не подтвердило представление в runtime.
- Окружение, дерево, `git diff --check`, отсутствие комментариев — PASS.

FAIL прогона 2:

- U1 (обязательный) — D20-04 воспроизведён на текущей сборке: три подтверждённых тапа по «Включить защиту формы…» не дали алерта ни на экране, ни в AX; кнопка осталась, статус не появился. Контрольная кнопка журнала работает; строки алерта присутствуют в собранном бинарнике. Базовая часть U1 — PASS: «+» без защиты открыл одну форму, введено 850, отмена — 9 расходов и баланс 7 241,50 ₽ не изменились, `app-state.json` идентичен baseline, новых `expense_saved` нет (`ui/u1/ax-summary.txt:10–17`, `ui/u1/03-after-guard-tap-no-alert.png`).
- K3 — FAIL (U1 FAIL, U2 не выполнен).

NOT_RUN прогона 2:

- U2 (обязательный) — предусловие включённой защиты недостижимо из-за D20-04; после перезапуска «+» снова открыл обычную форму (`ui/u2/ax-summary.txt`, `ui/u2/01-plus-after-restart-normal-form.png`). Нулевые новые `expense_authentication`/`expense_saved` — следствие невыполненного сценария, не успех.
- U3 (дополнительный) — нет управляемой симуляции Face ID и предусловие D20-04 (`ui/u3/summary.txt`).
- H0–H7 — фаза владельца не начиналась; результаты симулятора не засчитываются как испытания на iPhone.
- K1 (H0), K2 (U2, H1–H3), K4 (H6–H7), K5 (протокол POC-12, итоговая сверка документов) — не закрываются.

Счётчик циклов: **использовано 2 из 2**. Открытый дефект: **D20-04** [major] — причина не установлена: структурная правка не восстановила представление алерта в runtime; нужна отдельная диагностика на собранном приложении, а не только в коде.

### Состояние этапа — `blocked`

Остаток: D20-04 → U1 → U2 → (дополнительно U3) → H0–H7 → K5 (протокол POC-12 по `docs/POC.md`, итоговая сверка документов) → финальная независимая сверка `stage-tester` по K1–K5. Автоматические циклы исправлений исчерпаны; по `AGENTS.md` §4 дальнейшее исправление D20-04 требует явного поручения пользователя (исключение одного цикла применяется только к новому ручному дефекту; D20-04 — дефект автоматического UI-прогона, повторно проваливший перепроверку после исправления). `docs/POC.md` → POC-12 остаётся «Не проверено» (§4, строка 56) — до испытаний это верное состояние.

### D20-04 — отдельное поручение пользователя от 2026-12-24

После 2/2 автоматических циклов пользователь отдельно поручил исправить D20-04 и проверить UI через `ios-ui-tester`. Исходная ревизия `e3985d0`. В `FinancePOC/ContentView.swift` вместо кнопки с `.alert` добавлен `NavigationLink` с областью нажатия высотой не менее 44 пт. Экран `EnableExpenseProtectionView` объясняет ограничения режима, позволяет отменить действие и вызывает `enableProtection()` только после подтверждения. Первопричина отказа исходного алерта не установлена.

Регрессия: U1 с дополнительной отменой включения, повторным открытием подтверждения и проверкой возврата на главный экран; U2 после перезапуска.

До установки правки `ios-ui-tester` подтвердил D20-04 на прежней 1.0 (20), iPhone 18 Pro, iOS 27.3: два тапа в центр видимой кнопки (201, 542) — экран и дерево доступности не изменились, 9 расходов и 7 241,50 ₽ сохранены. Доставка действия в обработчик SwiftUI этими наблюдениями не подтверждается.

Итог независимой проверки `stage-tester` и `ios-ui-tester`: D20-04 закрыт. Корень доказательств: `/private/var/folders/f0/my0p3wrx0xs2mpz8qg6234200000gn/T/opencode/stage-20-d20-04-verification/run2/`. SHA-256 `ContentView.swift`: `4f5094b59b5eb02330de296c8c3c2ce4b0cf43e77707edf020b567162067a3b2`.

- B1, B2, V1/V2, регрессии D20-01–03 — PASS. Xcode 27.3, 285/285, 35 наборов, без пропусков, включая A01–A16 и R01–R03. Подпись приложения 1.0 (20) и виджета проверена, профили до 27.12.2026 09:37:56 и 09:37:59 UTC соответственно (`b1-tests-summary.json`, `b2-inspection.txt`, `static-review.txt`). Сборка: `device-derived/Build/Products/Debug-iphoneos/FinancePOC.app`.
- На первом симуляторе защита уже включена: U1 NOT_RUN, U2 PASS. На отдельном iPhone 17 U1 PASS: ввод 850 и отмена без изменений; новый экран → отмена → повтор → включение → возврат и статус без запроса LA. U2 PASS: после перезапуска полей и сохранения нет даже в дереве доступности; `notEnrolled`, без автоматического запасного запроса. Отмена и смахивание не дали доступа. Одна запись `expense_authentication`, новых `expense_saved` нет, 0 расходов и 10 000,00 ₽ сохранены (`ui-isolated/`, `data-comparison.txt`).
- U3 NOT_RUN (нет управляемой симуляции Face ID). H0–H7 и K5 NOT_RUN. Этап `in_progress`, ожидание владельца с H0. Счётчик автоматических циклов 2/2.

### Ручные наблюдения владельца — 2026-12-24, 1.0 (20)

Источник — сообщение владельца по H0–H7, без выгрузки журнала. Зафиксированы отдельные наблюдения, а не полный PASS сценариев.

- H0: успешное обновление, версия 1.0 (20). Сверка метки, ID, баланса и внешней копии не описана.
- H1: без защиты форма открывается мгновенно. С защитой оба действия при доступном Face ID вызвали распознавание. Оценка: ≈0,2 с на проверку и ещё ≈1 с до формы. Один расход без дубля сохранился после перезапуска. Сумма, баланс и время до сохранения не указаны.
- H2: отмена в приложении закрывает окно. При отведённом лице iOS предложила повтор или отмену; после отмены — «Проверка отменена», форма недоступна. Самостоятельный итог `authenticationFailed` не наблюдался.
- H3: после запрета Face ID для приложения системный путь предложил код устройства. После ошибочного ввода iOS разрешила повтор, правильный код открыл форму. Повторять ошибочный ввод не требуется. Нужны наблюдения по биометрической кнопке при запрете, отмене системного пути, времени и восстановлению разрешения.
- H4: «Быстрый расход» после выгрузки открывает приложение с выбором проверки; добавление доступно. Фоновый запуск, отмена и предзаполнение не описаны.
- H5: малый виджет требует подтверждения. Клавиатура большого виджета и Back Tap с «Сохранить быстрый расход» записывают напрямую без Face ID. Эти операции учитывать отдельно при сверке. Запуск с контрола экрана блокировки не описан.
- H6: возврат из фона требует новой проверки, после успеха название и сумма сохранены. Повторный запрос при открытом окне и фон во время проверки не описаны.
- H7: после отключения «+» снова открывает форму напрямую, включение вновь доступно. Нужны подтверждение после перезапуска и сверка журнала и данных.

Уточнения владельца 2026-12-24 (дополняют исходный отчёт): iPhone 14 Pro, iOS 27.3.1. H0 — расходы, баланс и контрольная метка сохранились. H3 — при запрете Face ID биометрическая кнопка показала «Биометрия недоступна». H4/H5 — холодный запуск «Быстрого расхода» выполнен именно с контрола экрана блокировки, это один опыт. H7 — неожиданных расходов и дубликатов нет. Новых дефектов не заявлено.

По оценке владельца, проверка при каждом открытии формы мешает быстрому вводу. Предпочтение — только при открытии приложения; выбор режима отложен до разработки основного продукта. Цель текущего опыта — проверка технической возможности.

### Независимая сверка после уточнений — 2026-12-24

`stage-tester`: техническая осуществимость подтверждена, замечаний к документированию нет. D20-04 закрыт, B1/B2, V1/V2, A01–A16/R01–R03 и U1/U2 сохраняют PASS. Хеш `ContentView.swift` совпадает с `run2`. Новых дефектов нет. Для полного PASS критериев K1–K5 не хватает наблюдений; POC-12 — PARTIAL, этап `in_progress`.

- H0/H1/H7: по имеющимся данным уточнить внешнюю копию, число и ID расходов, `app_launch`, контрольные 850 ₽ и изменение баланса, события сохранения и обновления виджета, состояние защиты после отключения и перезапуска.
- H2/H3: отмена системной проверки и возврат из фона без допуска, отмена запасного пути, его длительность и восстановление разрешения Face ID.
- H4/H5: отдельный запуск из «Команд» из фона, отмена и повтор, предзаполнение при доступности; отмена и успешный вход без записи через малый виджет и контрол.
- H6: если возможно, повторный запрос при открытом окне и фон во время проверки. Затем обновить POC-12 и повторить документальную сверку K1–K5.

### Завершение по решению владельца — 2026-12-24

После независимой сверки владелец уточнил объём приёмки: «Давай завершать данный этап. Техническая возможность проверена, дополнительные проверки не требуются». Этап 20 — `completed`. Цель приёмки — техническая осуществимость защиты формы и запасного входа. Приведённые выше недостающие наблюдения исключены владельцем из условий завершения; непроведённые проверки остаются `NOT_RUN`.

B1/B2, V1/V2, 285/285 автотестов, U1/U2 — PASS. На iPhone 14 Pro подтверждены Face ID, отказ в доступе после отмены, недоступность биометрии, вход по коду устройства, защищённые внешние входы и повторная проверка с сохранением черновика. D20-04 закрыт. Итог POC-12 — PASS в принятом объёме. Ограничения прямой записи и оценка удобства отражены в `docs/POC.md`. Выбор режима защиты основного приложения отложен.
