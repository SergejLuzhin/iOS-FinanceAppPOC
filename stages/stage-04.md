# Этап 04 — Быстрый расход в памяти

> **Итог 2026-12-18: `completed`.** Реализация и 20 автотестов PASS; stage-tester цикл 2 PASS (после исправления переполнения парсера в цикле 1); ручная проверка на физическом iPhone — PASS (подтверждения пользователя, 5/5 кейсов). См. `state.md`.

План составлен: 2026-12-18 (stage-planner). Статус этапа на момент планирования: `pending`.
Исполнитель: субагент-исполнитель этапа + пользователь (обязательное участие — подтверждение на физическом iPhone).

## 1. Цель и границы

**Цель:** в форме «Новый расход» появляется одно поле суммы с цифровой клавиатурой, кнопки «Сохранить» и «Отмена». Валидация — положительная сумма в рублях с точностью до копейки. Успешное сохранение создаёт запись с уникальным ID и временем, показывает её в списке расходов и пересчитывает условный баланс (начальный баланс 10 000 ₽). Всё — только в памяти процесса. Параллельно в проект подключается минимальный набор модульных тестов (ввод, расчёт, повторное нажатие).

**Границы (что НЕ входит в этап):**
- Никакого сохранения на диск, чтения при запуске, контрольных меток — это этап 05 «Локальное сохранение». Данные живут только до завершения процесса.
- Не трогать App Groups, виджеты, App Intents, фоновые задачи, экспорт/импорт — будущие этапы.
- UI-тесты (XCTest/`XCUIApplication`) не создаются: этап требует «модульных тестов» — покрывается unit-тестами логики; UI-поведение (открытие формы, клавиатура) проверяется вручную на iPhone.
- Симулятор, превью и успешная сборка **не доказывают** совместимость (`plan.md`, «Как выполнять план»). Этап `completed` только после подтверждения пользователя на физическом iPhone; до этого — `in_progress`.
- Не менять публичные контракты, не выполнять git add/commit/push (`AGENTS.md`).
- Не трогать пользовательские артефакты: `.DS_Store`, `UserInterfaceState.xcuserstate`, **незакоммиченную правку `project.xcproj` с добавлением записи `state.md`** (эта правка — рабочая, правки агента в `project.xcproj` только дополняют файл, не откатывают её).
- `import Playgrounds` / `#Playground` в `ContentView.swift` не трогать (решение 4.6 плана, зафиксировано в `state.md`).

## 2. Исходное состояние и факты из проекта (прочитаны планировщиком 2026-12-18)

### Файлы приложения
- `FinancePOC/MyApp.swift`: `@main struct MyApp: App`, `WindowGroup { ContentView() }`. Изменения не требуются.
- `FinancePOC/ContentView.swift` (после этапа 03):
  - `struct ContentView: View` — `@State private var isExpenseFormPresented = false`; константа `initialBalance = 10_000` (целые рубли); `static let rubleFormatter: NumberFormatter` с `Locale(identifier: "ru_RU")`, `numberStyle = .decimal`; `balanceText` форматирует константу; экран: «Демо», «Баланс», `ContentUnavailableView("Расходов пока нет", ...)`, toolbar-кнопка «+», `.sheet` с `AddExpenseSheetView()`.
  - `struct AddExpenseSheetView: View` — заготовка: «Новый расход», «Сохранить» **disabled** (заглушка), «Отмена» через `@Environment(\.dismiss)`.
  - `#Preview` и `#Playground` в конце файла.
- Тестовых файлов и тестового target в проекте **нет** (единственный target `FinancePOC`, application).

### Конфигурация проекта (`FinancePOC.xcodeproj/project.xcproj`, JSON-формат Xcode 27.2+)
- Target `FinancePOC`: `product-type: application`, продукт `Products/FinancePOC.app` (в группе `Products`, `type: wrapper.application`).
- Ключевые настройки target: `PRODUCT_BUNDLE_IDENTIFIER = com.sergeyluzhinpersonalteam.FinancePOC`; `IPHONEOS_DEPLOYMENT_TARGET = 27.0`; `SWIFT_VERSION = 5.0`; `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`; `SWIFT_APPROACHABLE_CONCURRENCY = YES`; `GENERATE_INFOPLIST_FILE = YES`; `SDKROOT = auto`; `SUPPORTED_PLATFORMS = iphoneos iphonesimulator`.
- Настройки проекта: `DEVELOPMENT_TEAM = KGDQ4LAGJX`; `ENABLE_TESTABILITY[config=Debug] = YES` (уже есть — `@testable import` будет доступен в Debug); проектный `IPHONEOS_DEPLOYMENT_TARGET = 27.3`.
- **Исходники подключены каталоговой ссылкой:** `{ "kind": "folder", "path": "FinancePOC", "target-membership": [ "FinancePOC" ] }`. Ожидание (подтверждено практикой формата: synchronized folder — «only a build setting or a new target changes it»): новые `.swift`-файлы внутри `FinancePOC/` подхватываются сборкой **без правки** `project.xcproj`. Исполнитель подтверждает фактом сборки; если не подхватились — зафиксировать и добавить точечную запись в `files`.
- В `files` уже есть незакоммиченная запись `{ "path": "state.md" }` — правка пользователя, не трогать.
- Схемы: `xcshareddata/xcschemes` в проекте нет; в `xcuserdata/.../xcschememanagement.plist` фигурируют `FinancePOC.xcscheme` и `MyApp.xcscheme` (пометка `^#shared#^_`). По `state.md` рабочая схема — `FinancePOC` (подтверждено `xcodebuild -list` в среде этапа 03). **Наличие Test-действия у схемы не проверено** — риск 7.4.

### Поддержка тестовых target в формате `project.xcproj` (результат адресного исследования планировщиком)
- Формат описан Apple (документ «Updating your Xcode project configuration file format») и библиотекой `apple/xcode-project-format`; есть неформальная JSON-схема формата (gist artemnovichkov).
- Формат **поддерживает unit-test targets**: в существующем публичном fixture (bitrise-io/sample-apps-ios-json-xcproj) в одном `project.xcproj` описаны три target'а, включая `product-type: bundle.unit-test` (префикс `com.apple.product-type.` опущен) и `bundle.ui-testing`; хост приложения задаётся ключом `test-host-target` (имя target'а строкой); там же — Swift Testing-тесты в synchronized folder и app-таргет с `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`.
- Xcode поставляет CLI **`xcrun xcodeproj`** (появился в 27.2 beta 3; в установленном Xcode 27.3 должен быть — исполнитель проверяет `xcrun xcodeproj --help`): подкоманды `target add/list/remove`, `target phase add`, `target add-dependency`, `group add/include`, `setting set`, `pkg`. Создавать через него — предпочтительно; ручное правление JSON допустимо (формат human-editable), но выше риск несовпадения ключей со схемой.
- Подтверждённый публичным опытом вывод: тестовый target, созданный через CLI, **не получает host app автоматически** — `TEST_HOST`/`BUNDLE_LOADER`/зависимость от приложения настраиваются отдельно, иначе `@testable import` не работает.
- Ручной запуск тестов формата подтверждён публично: `xcodebuild test -project ... -scheme ... -destination 'platform=iOS Simulator,...'` → `TEST SUCCEEDED` на JSON-проекте.

**Вывод:** добавить unit-test target возможно штатно; основной путь — `xcrun xcodeproj`, запасной — ручная правка `project.xcproj` по образцу fixture; крайний запасной — локальный Swift Package с логикой и `swift test` (см. 4.6, вариант C). Все конкретные команды и ключи помечены «требует проверки исполнителем»: планировщик shell не запускал.

### Проверенные средства среды (по данным главного агента/этапа 03; фактический прогон — за исполнителем)
- Схема `FinancePOC` существует (`xcodebuild -list` — выполнено в среде).
- Swift 6.4.4; Xcode на macOS; доступены симуляторы iPhone, в т.ч. **iPhone 17 Pro**.

## 3. Связанные файлы

| Файл | Роль в этапе |
|---|---|
| `plan.md` | Требования этапа 04 и правила выполнения (статусы, iPhone-доказательства) |
| `AGENTS.md` | Язык, идентификаторы на английском, запрет комментариев в коде, минимальные изменения, запрет git-коммитов |
| `FinancePOC/ContentView.swift` | **Основной файл изменения**: баланс из store, список расходов, рабочая форма |
| `FinancePOC/Expense.swift` | **Новый файл**: модель `Expense` (ID, сумма в копейках, время) |
| `FinancePOC/AmountParsing.swift` | **Новый файл**: парсинг строки суммы → копейки |
| `FinancePOC/ExpenseStore.swift` | **Новый файл**: `ExpenseStore` (баланс, записи, добавление) + `ExpenseFormModel` (защита от повторного нажатия) |
| `FinancePOCTests/` (новая папка, корень репозитория) | **Новая папка**: unit-тесты (`AmountParsingTests.swift`, `ExpenseStoreTests.swift`, `ExpenseFormModelTests.swift`) |
| `FinancePOC.xcodeproj/project.xcproj` | Правка **только** для добавления test target (предпочтительно через `xcrun xcodeproj`); существующие пользовательские правки не откатывать |
| `FinancePOC/MyApp.swift` | Read-only (изменения не требуются) |
| `state.md`, `plan.md` (статус) | Обновляет исполнитель этапа после завершения, не планировщик |

## 4. Технические решения (приняты планировщиком, с обоснованием)

### 4.1. Представление денег — целые копейки (`Int`)
**Решение:** сумма хранится как `Int` в копейках (minor units). Начальный баланс: `10_000 ₽ = 1_000_000` копейек. Отображение — деление на 100 только в слое форматирования.
Обоснование: этап 03 уже зафиксировал рубли и `ru_RU`-формат; `Int`-копейки дают точное сравнение и арифметику без ошибок плавающей точки, проще тестов (`85000 + 1250 == 86250`). `Decimal` допустим как альтернатива («целые копейки **или** Decimal» по `plan.md`), но для PoC `Int` достаточен и проще; смена representation затронет этапы 05+ — не вводить без необходимости. Ограничение: `Int`-копейки хватит на любые реалистичные суммы PoC (потолок ~92 кблн ₽).

### 4.2. Парсинг суммы — `AmountParsing`
**Решение:** чистая функция `static func parseMinor(from text: String) -> Int?` в `enum AmountParsing` (namespace без instances):
- Обрезает крайние пробелы и переводы строк; допускает только цифры; десятичный разделитель — **запятая** (ru-локаль, критерий «12,50»); точка как разделитель тоже принимается (устойчивость к вводу) — оба варианта покрыть тестами.
- После разделителя — 1–2 цифры (копейки); «12,» (пустая дробная часть) и «12,500» — `nil`.
- `nil` для: пустой/пробельной строки, «0»/«0,00» (нерационально как расход, и критерий требует отклонения нуля), любого значения ≤ 0, знаков «-»/«−» до цифр, любого мусора («abc», «1,2,3», «12a»).
- Разделители разрядов («1 000», «1'000») **не** поддерживаются на этом этапе (см. риск 7.6).
Обоснование: критерии приёмки прямо требуют: «850» → валидно, «12,50» → валидно, пустое/ноль/отрицательное → не добавляется. Чистая функция без зависимостей — легко тестируется без UI.

### 4.3. Выделение логики — три новых файла в `FinancePOC/`, без новых папок-фич
**Решение:**
- `FinancePOC/Expense.swift`: `struct Expense: Identifiable, Equatable` — `let id: UUID`, `let amountMinor: Int`, `let createdAt: Date`; инициализатор с параметрами по умолчанию (`id: UUID = UUID()`, `createdAt: Date = Date()`) — позволяет подставлять фиксированные значения в тестах.
- `FinancePOC/AmountParsing.swift`: `enum AmountParsing` (см. 4.2).
- `FinancePOC/ExpenseStore.swift`: два типа (минимальное ядро, тесты идут на них без UI):
  - `struct ExpenseStore` — значение: `let initialBalanceMinor: Int` (= 1_000_000), `private(set) var expenses: [Expense]`, вычисляемое `var balanceMinor: Int` (= `initialBalanceMinor - expenses.reduce(0) { $0 + $1.amountMinor }`), `mutating func add(_ expense: Expense)`.
  - `struct ExpenseFormModel` — состояние формы: `var amountText = ""`, `private var didSave = false`; `var parsedAmountMinor: Int?` (через `AmountParsing`); `var canSave: Bool` (parsed > 0, `!didSave`); `mutating func save(into store: inout ExpenseStore) -> Expense?` — при `canSave` создаёт `Expense`, добавляет в store, ставит `didSave = true`, возвращает запись; иначе `nil` (в т.ч. повторный вызов после успешного save — **защита от двойного нажатия на уровне логики**).
Обоснование: логика не зависит от SwiftUI → покрывается unit-тестами без хоста UI; файлы в synchronized folder `FinancePOC` → не требуют правки `project.xcproj`. Структура (value types) избегает вопросов Observation/актёрной изоляции для состояния.

### 4.4. Состояние экрана — `@State` store + замыкание в форму
**Решение:** в `ContentView`: `@State private var store = ExpenseStore()`. Баланс — из `store.balanceMinor` (существующий `rubleFormatter`, дополненный настройкой дробных знаков — 4.7); список — `List(store.expenses)` с пустым состоянием `ContentUnavailableView` только когда `expenses.isEmpty` (существующий экран заменяется на список; строка записи — отформатированная сумма и время создания). В `.sheet` передаётся в `AddExpenseSheetView` замыкание/биндинг: например, `AddExpenseSheetView(onSave: { text in ... store.add(...) ... })` либо `@Binding var store: ExpenseStore` — на усмотрение исполнителя; главное — модель формы (`ExpenseFormModel`, `@State` внутри sheet) остаётся единицей тестирования, а view только рендерит.
Обоснование: `@State` value-типа даёт реактивность без `@Observable`; минимально достаточный вариант для одного экрана (эталон этапа 03 — «минимум движущихся частей»).

### 4.5. Поведение формы и защита от двойного нажатия
**Решение:**
- Поле: `TextField` с `.keyboardType(.decimalPad)` (цифровая клавиатура — требование плана), подпись/placeholder на русском («Сумма»).
- «Сохранить» — `.disabled(!formModel.canSave)`: пустая строка/ноль/мусор не сохраняются (критерий приёмки).
- «Сохранить» action: `formModel.save(into: &store)` → при успехе `.dismiss` (или сброс presenting-флага). Даже если второй тап успевает пройти до закрытия sheet, `didSave`-гард в `ExpenseFormModel` не даст создать вторую запись (критерий «двойное нажатие не удваивает расход»; логику гарда покрывает unit-тест).
- «Отмена» — `dismiss` без изменений store (критерий: отмена ничего не добавляет).
Обоснование: двухуровневая защита (disabled + гард в модели) покрывает и UI-тап, и его проверяемую логику; альтернатива «только dismiss» не тестируется модульно.

### 4.6. Тестовый target — план создания (требует фактической проверки исполнителем)
**Предпочтительный вариант A — CLI `xcrun xcodeproj`** (Xcode 27.3 должен содержать инструмент; проверить `xcrun xcodeproj --help`; синтаксис команд ниже приведён по опубликованным источникам формата и **требует проверки исполнителем** по `--help` конкретной версии):

```
xcrun xcodeproj target add FinancePOCTests --product-type unit-test-bundle
xcrun xcodeproj target phase add sources --target FinancePOCTests
xcrun xcodeproj group add FinancePOCTests --filesystem-path FinancePOCTests
xcrun xcodeproj group include --group /FinancePOCTests --target FinancePOCTests
xcrun xcodeproj target add-dependency FinancePOCTests FinancePOC
xcrun xcodeproj setting set TEST_HOST '$(BUILT_PRODUCTS_DIR)/FinancePOC.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/FinancePOC' --target FinancePOCTests
xcrun xcodeproj setting set BUNDLE_LOADER '$(TEST_HOST)' --target FinancePOCTests
```

Дополнительно исполнителю задать тестовому target'у (значения по образцу app-target и fixture): `PRODUCT_BUNDLE_IDENTIFIER = com.sergeyluzhinpersonalteam.FinancePOCTests`; `GENERATE_INFOPLIST_FILE = YES`; `IPHONEOS_DEPLOYMENT_TARGET` не ниже app-уровня (27.0); `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` **или** пометить тестовые сьюты `@MainActor` (см. 6.3 — выбор по факту компиляции; в публичном fixture test-target'ы без этой настройки, сьюты помечены `@MainActor`). `ENABLE_TESTABILITY[config=Debug] = YES` уже есть на уровне проекта.

**Запасной вариант B — ручная правка `project.xcproj`** (если CLI отсутствует/не справляется): формат — JSON5 (trailing commas), секции `files`/`targets`/`build-settings`. Ориентировочный вид записи target'а (ключи и product-тип **сверить** с неформальной схемой формата / `apple/xcode-project-format` и публичным fixture перед применением):

```json5
{
  "name": "FinancePOCTests",
  "id": "<24 шестнадцатеричных символа, уникальные>",
  "product": "Products/FinancePOCTests.xctest",
  "product-type": "bundle.unit-test",
  "test-host-target": "FinancePOC",
  "build-phases": [ "compile-sources" ],
  "build-settings": {
    "PRODUCT_BUNDLE_IDENTIFIER": "com.sergeyluzhinpersonalteam.FinancePOCTests",
    "GENERATE_INFOPLIST_FILE": "YES",
    "PRODUCT_NAME": "$(TARGET_NAME)",
    "TEST_HOST": "$(BUILT_PRODUCTS_DIR)/FinancePOC.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/FinancePOC",
    "BUNDLE_LOADER": "$(TEST_HOST)"
  }
}
```

Плюс запись папки `FinancePOCTests` в `files` с `target-membership: [ "FinancePOCTests" ]` и зависимость от app-target (строковая форма имени). После правки: валидировать `xcprojformatter` (если доступен) и фактом — `xcodebuild -list` должен показать оба target'а, сборка — пройти. **Правка аддитивная**: существующую пользовательскую запись `{ "path": "state.md" }` и остальные пользовательские изменения не трогать; весь diff `project.xcproj` исполнитель приложит в отчёт.

**Крайний вариант C — локальный Swift Package** (только если A и B не сработали): перенести `Expense.swift`/`AmountParsing.swift`/`ExpenseStore.swift` в локальный пакет и гонять `swift test`; подключение пакета к app-target через `xcrun xcodeproj pkg add`. Этот путь меняет структуру исходников сильнее — применять только с фиксацией допущения в отчёте и согласованием с главным агентом. **Допущение при использовании C:** «модульные тесты этапа» выполняются через `swift test` пакета, а не через тестовый target Xcode.

### 4.7. Форматирование баланса и сумм с копейками
**Решение:** переиспользовать существующий `rubleFormatter` (`NumberFormatter`, `Locale(identifier: "ru_RU")`, `.decimal` — решение этапа 03), добавив `maximumFractionDigits = 2` и `minimumFractionDigits = 2` (единый вид «10 000,00 ₽», «9 150,00 ₽», «9 137,50 ₽» — исключает неоднозначность «9 137,5»). Значение для форматтера — `Decimal(amountMinor) / 100` через `NSNumber(value: decimal)` (без `Double`-деления для точности отображения). Суммы строк списка и баланс — один и тот же форматтер. Критерий «9 150 ₽» трактуется как значение баланса; хвост «,00» — оформление, не блокирует приёмку (зафиксировать в отчёте; если пользователь на ручном шаге захочет «9 150 ₽» без копеек — это правка одной настройки, не переработка).
**Обоснование:** `ru_RU` и группировка разрядов уже проверены на этапе 03; `Locale.current` по-прежнему запрещён (риск, унаследованный от 4.2 этапа 03).

### 4.8. Ограничения кода (AGENTS.md + решение 4.6)
- Комментарии в коде запрещены (включая тесты); идентификаторы только английские (`Expense`, `AmountParsing`, `ExpenseStore`, `ExpenseFormModel`, `amountMinor`, `canSave`, ...); UI-тексты русские, как в существующем коде.
- `#Playground`/`import Playgrounds` в `ContentView.swift` не трогать.
- Файлы тестов: `FinancePOCTests/AmountParsingTests.swift`, `ExpenseStoreTests.swift`, `ExpenseFormModelTests.swift` — Swift Testing (`@Suite`/`@Test`/`#expect`), см. раздел 6.

## 5. Ход выполнения

### Шаг 0 (агент). Старт
1. `git status` / `git diff --stat` — зафиксировать стартовое состояние: открытые замечания `state.md` (модифицированный `xcuserstate`; незакоммиченная правка `project.xcproj` с `state.md`; `.DS_Store`) — **не трогать, не откатывать**.
2. Перевести этап 04 в `plan.md` в `in_progress`; обновить `state.md` (checkpoint).

### Шаг 1 (агент). Проверка инструментов (команды — фактический прогон за исполнителем)
| Команда | Назначение | Ожидание |
|---|---|---|
| `xcodebuild -version` | Подтверждение Xcode | 27.x (по `state.md`: 27.3) |
| `xcodebuild -list -project FinancePOC.xcodeproj` | Схемы/targets до изменений | Схема `FinancePOC`, target `FinancePOC` |
| `xcrun xcodeproj --help` | Доступность CLI для JSON-проекта | Справка с `target`/`setting`/`group` |
| `xcrun simctl list devices available` (или `-showdestinations`) | Фактические симуляторы | Есть iPhone-симулятор, в т.ч. iPhone 17 Pro |

Все команды планировщиком не запускались (shell запрещён); синтаксис `xcrun xcodeproj` — по публикациям, требует проверки по `--help`.

### Шаг 2 (агент). Логика (три новых файла в `FinancePOC/`)
1. `Expense.swift` — `Expense` (4.3).
2. `AmountParsing.swift` — парсер (4.2).
3. `ExpenseStore.swift` — `ExpenseStore` + `ExpenseFormModel` (4.3).
4. Проверить по коду: нет комментариев, идентификаторы английские, нет зависимостей от SwiftUI в этих файлах (тестируемость без UI).

### Шаг 3 (агент). UI-интеграция в `ContentView.swift`
1. `ContentView`: `@State private var store = ExpenseStore()`; баланс из `store.balanceMinor` через форматтер (4.7); `List(store.expenses)` с строками «сумма + время» и пустым состоянием только при пустом списке.
2. `AddExpenseSheetView`: поле `TextField` с `.keyboardType(.decimalPad)`; «Сохранить» `.disabled(!canSave)` и action с гардом `save` + закрытие формы; «Отмена» без изменений store (4.4–4.5). Заглушка «Форма в разработке» и disabled-«Сохранить» этапа 03 заменяются.
3. `#Preview` обновить под новый экран; `#Playground` не трогать.

### Шаг 4 (агент). Тестовый target и тесты
1. Создать тестовый target `FinancePOCTests` preferred-вариантом A (4.6), запасной — B; зафиксировать фактически использованный путь и полный diff `project.xcproj` в отчёт.
2. Создать `FinancePOCTests/` с тремя тестовыми файлами (4.8, кейсы раздела 6.1–6.3). Фреймворк — Swift Testing (`import Testing`).
3. Контроль: `xcodebuild -list` показывает `FinancePOCTests`; сборка обоих target'ов проходит.

### Шаг 5 (агент). Автоматические проверки
1. Сборка приложения (обязательная):
```
xcodebuild -project FinancePOC.xcodeproj -scheme FinancePOC -destination 'generic/platform=iOS' -allowProvisioningUpdates build
```
   (порядок обхода ошибок подписи — как в этапе 03: повтор без флага, затем ⌘R пользователем; ошибку записать дословно).
2. Прогон тестов (обязательная):
```
xcodebuild test -project FinancePOC.xcodeproj -scheme FinancePOC -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```
   Ожидание: `TEST SUCCEEDED`, все кейсы 6.1–6.3 зелёные. Если схема не содержит Test-действие (риск 7.4) — уточнить поведение, при необходимости добавить тест-действие в схему (Xcode пользователя или shared-схема) и зафиксировать. Имя симулятора взять из фактического `simctl list` (iPhone 17 Pro — по данным среды; при расхождении — фактическое имя).
3. Статусы честно: `PASS` / `FAIL` / `NOT_RUN`.

### Шаг 6 (агент → пользователь). Ручная проверка на физическом iPhone (обязательная)
Инструкция пользователю (короткие шаги, ожидаемый результат):
1. Подключить iPhone (14 Pro по данным этапа 02), разблокировать; в Xcode: схема `FinancePOC`, destination — устройство; ⌘R (поверх установленной сборки, не удалять приложение).
2. Запустить с иконки. Ожидание: «Баланс» **10 000,00 ₽** (или 10 000 ₽ — см. 4.7), список пуст («Расходов пока нет»), кнопка «+» на месте.
3. «+» → «Новый расход» → ввести **850** → «Сохранить» активна → нажать. Ожидание: форма закрылась, в списке одна запись на 850 ₽, баланс **9 150,00 ₽**.
4. Снова «+» → ввести **12,50** → «Сохранить». Ожидание: вторая запись на 12,50 ₽, баланс **9 137,50 ₽**.
5. Негативные: открыть форму, оставить поле пустым → «Сохранить» неактивна; ввести **0** → неактивна; вставить «**-5**» (копипаст; на decimalPad знака минус нет) → неактивна/не сохраняется; нажать «Отмена» → список и баланс не изменились.
6. Двойное нажатие: открыть форму, ввести 100, **два быстрых тапа «Сохранить»** → добавлена ровно одна запись на 100 ₽ (баланс уменьшился на 100, не на 200).
7. Сообщить агенту PASS/FAIL по пунктам 3–6 дословно; при отклонении — что именно видно (скриншот — только демо-данные).

### Шаг 7 (агент). Завершение
1. До подтверждения пользователя этап остаётся `in_progress`.
2. После подтверждения: статус 04 → `completed`; обновить `state.md` (checkpoint, файлы, проверки, следующий шаг — этап 05).
3. `docs/POC.md` не заполняется: этап 04 не привязан к POC-ID.
4. Вызвать отдельного субагента `stage-tester`, дождаться отчёта; при дефектах — до двух циклов «исправление → повторное тестирование».
5. Никаких git-коммитов.

## 6. Тесты

### 6.1. Юнит-тесты парсинга (`AmountParsingTests`, Swift Testing)
| # | Вход | Ожидаемый результат | Тип |
|---|---|---|---|
| 1 | `"850"` | 85000 копейек | позитивный (критерий) |
| 2 | `"12,50"` | 1250 | позитивный (критерий) |
| 3 | `"12.50"` | 1250 | позитивный (точка как разделитель) |
| 4 | `" 850 "` | 85000 | позитивный (пробелы) |
| 5 | `"0,50"` | 50 | позитивный (меньше рубля) |
| 6 | `""`, `"   "` | `nil` | негативный (критерий: пустая строка) |
| 7 | `"0"`, `"0,00"` | `nil` | негативный (критерий: ноль) |
| 8 | `"-5"`, `"−5"` | `nil` | негативный (критерий: отрицательное) |
| 9 | `"abc"`, `"12a"`, `"1,2,3"`, `"12,"`, `"12,500"` | `nil` | негативный (мусор/точность) |

### 6.2. Юнит-тесты расчёта (`ExpenseStoreTests`)
| # | Сценарий | Ожидаемый результат | Тип |
|---|---|---|---|
| 10 | Начальный баланс | `balanceMinor == 1_000_000`, `expenses.isEmpty` | позитивный |
| 11 | Добавить `Expense(amountMinor: 85_000)` | баланс 915_000, одна запись (критерий 850 ₽ → 9 150 ₽) | позитивный |
| 12 | Добавить 85_000 и 1_250 | баланс 913_750 (9 137,50 ₽), две записи | позитивный |
| 13 | Записи различаются ID | `id` у двух записей не совпадают (уникальный ID — требование плана) | позитивный |
| 14 | `createdAt` проставляется | время создания != `Date.distantPast`/задано явно; в тестах — инъекция фиксированной даты | позитивный |

### 6.3. Юнит-тесты формы и повторного нажатия (`ExpenseFormModelTests`)
| # | Сценарий | Ожидаемый результат | Тип |
|---|---|---|---|
| 15 | `save` при пустом тексте | `nil`, store не изменился | негативный (критерий) |
| 16 | `save` при «0» / «-5» | `nil`, store не изменился | негативный (критерий) |
| 17 | `save` при «850» | одна запись, store изменён | позитивный |
| 18 | **Повторный `save` на той же модели** после успешного | вторая запись НЕ создаётся (count == 1) | негативный (критерий «двойное нажатие») |
| 19 | Неудачный `save` (пусто), затем корректный | вторая попытка срабатывает (гард не «сгорает» зря) | негативный/позитивный |

### 6.4. Организация тестов
- Фреймворк: **Swift Testing** (`import Testing`, `@Suite struct ...`, `@Test func`, `#expect`) — современная практика Xcode 27-шаблонов; XCTest не использовать в юнит-тестах (UI-тесты на этапе не создаются). Deployment target 27.0 ≥ требований Swift Testing. Компиляция `import Testing` при `SWIFT_VERSION = 5.0` — требует подтверждения фактом сборки (ожидание: работает, библиотека поставляет тулчейн).
- Изоляция: тестовый target рекомендуется с `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` (как app-target); если не задавать — пометить сьюты `@MainActor` (опыт публичного fixture). Логика (4.3) — value types, проблем не ожидается; решение по факту компиляции, зафиксировать в отчёте.
- `@testable import FinancePOC` доступен в Debug (`ENABLE_TESTABILITY[config=Debug] = YES` уже в проекте).
- Ручная проверка на iPhone (шаг 6) остаётся обязательной; автотесты и симулятор её не заменяют.

## 7. Критерии приёмки, риски и блокеры

### Критерии приёмки (из `plan.md`)
«850 ₽ дают 9 150 ₽ и одну запись; `12,50` принимается. Пустая строка, ноль, отрицательное значение и отмена ничего не добавляют. Двойное нажатие не удваивает расход. Начальный баланс 10 000 ₽.»

**Условия завершения:**
- Этап → `completed`: логика + UI реализованы; сборка PASS; все unit-тесты 6.1–6.3 PASS; пользователь подтвердил кейсы 3–6 шага 6 на физическом iPhone; `stage-tester` без дефектов.
- Этап → `in_progress`: код и тесты готовы, подтверждения с iPhone нет.
- Этап → `blocked`: невозможно создать тестовый target ни одним из вариантов 4.6 без существенного изменения сценария; либо сборка/подпись неподконтрольны агенту и пользователь не может собрать; либо всплывает решение вне границ этапа.

### Риски и блокеры
1. **`xcrun xcodeproj` может отсутствовать/отличаться** в установленной версии: проверить `--help`; запасной путь B (ручная правка JSON) — риск несовпадения ключей со схемой формата; митигация: сверка с публичной схемой/fixture, валидация `xcprojformatter`, обязательный факт — `xcodebuild -list` + сборка + прогон тестов.
2. **Host app для тестового target настраивается руками** (CLI `target add` не создаёт host): без `TEST_HOST`/`BUNDLE_LOADER`/зависимости `@testable import FinancePOC` не скомпилируется. Команды — в 4.6; проверить фактом сборки.
3. **Правка `project.xcproj` конфликтует с пользовательскими незакоммиченными изменениями**: правки только аддитивные, запись `{ "path": "state.md" }` не трогать; diff приложить в отчёт. Формат — JSON5 (trailing commas): не «чинить» формат файла попутно.
4. **Test-действие схемы `FinancePOC`** не проверено (схема пользовательская, в `xcuserdata`; shared-схем нет): `xcodebuild test` может не найти тесты. Исполнитель: пробовать `-scheme FinancePOC` (+ `-only-testing:FinancePOCTests`), при неудаче — добавить Test-действие в схему через Xcode (попросить пользователя) или создать shared-схему; зафиксировать способ.
5. **Подпись Personal Team при `xcodebuild test`**: тестовый бандл подписывается с той же командой; ожидаемо автоматически (`CODE_SIGN_STYLE = Automatic`, профиль приложения уже работает с этапа 02). При ошибке — дословный вывод в отчёт, обход по этапу 03 (⌘R пользователем); не блокировать этап, если тесты PASS в симуляторе, а ручная проверка идёт с ⌘R.
6. **Разделители разрядов** («1 000») не поддерживаются парсером: пользователь на iPhone может их ввести → «Сохранить» неактивна. Для PoC допустимо (критерии — 850 и 12,50); если неудобно на ручной проверке — зафиксировать наблюдение и решить с пользователем (расширение парсера — малая правка, но вне текущих критериев).
7. **Изоляция MainActor** (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` в app-target, `SWIFT_VERSION = 5.0`): тестовый код, вызывающий типы app-модуля, может потребовать `@MainActor`-сьют или настройки тестового target'а (см. 6.4). Ожидаемо решаемо без архитектурных изменений; при устойчивых diagnostic'ах — согласовать с планировщиком, не импровизировать с `nonisolated(unsafe)`.
8. **Формат отображения баланса** («9 150,00 ₽» vs «9 150 ₽»): решение 4.7 — два десятичных знака; критерий приёмки по значению выполняется в любом виде; зафиксировать выбранный вид в отчёте, при желании пользователя — одна строка настройки.
9. **Прочее (не блокеры)**: `#Playground`/`import Playgrounds` — не трогать; `xcuserstate`/`.DS_Store` — не трогать; `MyApp.swift` — без изменений.

### Блокеры без пользователя
- Ручная проверка на iPhone (шаг 6) выполняется только пользователем: до подтверждения — `in_progress`.
- Существенных архитектурных решений, требующих согласования до старта, нет: всё в 4 разделе — минимальное и в границах этапа (выделение логики в три файла — явная часть требования плана «модульные тесты»; создание тестового target — пункт 3 этапа). Если в ходе реализации понадобится вариант C из 4.6 (Swift Package) — это изменение подхода к тестированию: остановить реализацию и согласовать с пользователем/главным агентом.

## 8. Вопросы пользователю (только при возникновении)
- Если `xcrun xcodeproj` не создаёт рабочий тестовый target и ручная правка `project.xcproj` даёт нестабильную сборку — готов ли пользователь добавить Unit Testing Target вручную через Xcode (File → New → Target) по шагам агента?
- Если формат баланса «9 150,00 ₽» (4.7) не устраивает — предпочтител ли вид «9 150 ₽» без копеек при целых суммах?
- Если на iPhone неудобно вводить суммы с разделителями разрядов (риск 7.6) — нужно ли принимать «1 000» уже на этом этапе?