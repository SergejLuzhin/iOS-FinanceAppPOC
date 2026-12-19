# Этап 08 — Безопасное восстановление (POC-13, продолжение)

План составлен: 2026-12-19 (stage-planner). Статус этапа на момент планирования: `pending`.
Исполнитель: субагент-исполнитель этапа + пользователь (обязательное участие — ручная проверка на физическом iPhone).

## 1. Цель и границы

**Цель:** дать пользователю возможность восстановить состояние приложения (начальный баланс, расходы, контрольная метка) из файла копии, созданного экспортом этапа 07, **безопасно**: система выбирает файл, приложение до записи проверяет целостность, версию формата, версию снимка, обязательные поля и уникальность ID расходов, показывает дату экспорта и число записей и запрашивает подтверждение замены. Три исхода различаются честно: **успех** (набор восстановлен целиком), **отмена** (данные не изменились), **ошибка** (данные не изменились).

**Критерии приёмки (из `plan.md`):** при отмене и ошибке дополнительная запись остаётся. После успешного импорта она исчезает, исходные ID, метка и баланс совпадают с копией. При потере данных остановить эксперименты с обновлением до исправления.

**Контракт входа (зафиксирован этапом 07, подтверждён чтением кода 2026-12-19):** JSON `{ formatVersion: Int (== 1), exportedAt: Date (iso8601), snapshot: AppStateSnapshot(version: Int (== 1), controlLabel: String, initialBalanceMinor: Int, expenses: [Expense]) }`; кодирование `JSONEncoder` c `.iso8601` + `[.prettyPrinted, .sortedKeys]`; имя файла `financepoc-backup-<yyyyMMdd-HHmmss>.json`. Журнал испытаний в файл НЕ входит. Типы: `BackupFile`, `AppStateSnapshot`, `Expense` — уже существуют (`FinancePOC/Backup.swift`, `FinancePOC/AppStateStore.swift`, `FinancePOC/Expense.swift`), контракт проверен тестом `encodedBackupHasStage08ContractStructure` в `FinancePOCTests/BackupExportTests.swift`.

**Границы (что НЕ входит в этап):**
- Изменение формата `BackupFile`, `AppStateSnapshot`, `app-state.json` — контракт фиксируется этапом 07 и не меняется («любые изменения — только через явное решение будущих этапов», `stages/stage-07.md`, раздел 4.1). Этап 08 только читает и валидирует его.
- Восстановление журнала испытаний — журнал сознательно отделён от состояния (этапы 06–07); импорт НЕ трогает `diagnostics-log.json` и не очищает журнал (записи о самом импорте, наоборот, добавляются).
- Версионирование «на вырост» (импорт файлов v2, миграции) — этап отклоняет неизвестные версии; реализация миграций не требуется и не пишется.
- UI-тесты (`XCUIApplication`) не создаются: практика проекта — Swift Testing unit-тесты логики; UI проверяется вручную на iPhone.
- Симулятор и успешная сборка **не доказывают** совместимость (`plan.md`): этап `completed` только после подтверждения пользователя на физическом iPhone; до этого — `in_progress`.
- Комментарии в коде запрещены, идентификаторы английские, UI-тексты русские; никаких git add/commit/push (`AGENTS.md`).
- Не трогать `#Playground`/`import Playgrounds` в `ContentView.swift`, `.DS_Store`, `xcuserstate`, пользовательские правки в `project.xcproj`.

## 2. Исходное состояние и факты из проекта (прочитаны планировщиком 2026-12-19)

### Файлы приложения
- `FinancePOC/Backup.swift`: `struct BackupFile: Codable, Equatable, Sendable` (`static let currentFormatVersion = 1`; поля `formatVersion`, `exportedAt`, `snapshot: AppStateSnapshot`). `enum BackupFileNameFormatter` (имя файла из `exportedAt`). `enum BackupExportOutcome` (`.saved(URL)`/`.cancelled`/`.failed(any Error)`, кастомный `==`). `enum BackupExportError` (`.accessDenied`, `.noFolderPicked`). `protocol BackupWriting: Sendable` + `final class BackupFolderWriter` (security-scoped + атомарная запись tmp + `replaceItemAt`/`moveItem`). `final class BackupExportFlow` (`folderPicked(_:snapshot:)`, `pickerCancelled()`, колбэк `onFinish`). `enum BackupDiagnosticEvent` — строковые константы `backup_saved`/`backup_cancelled`/`backup_failed` (расширяемыми по образцу этапа 06).
- `FinancePOC/BackupExportView.swift`: `BackupFolderPickerView: UIViewControllerRepresentable` — `UIDocumentPickerViewController(forOpeningContentTypes: [UTType.folder], asCopy: false)` + `Coordinator: NSObject, UIDocumentPickerDelegate` со слабой связью колбэков `onFolderPicked([URL])`/`onCancel`. Образец для нового пикера файлов.
- `FinancePOC/AppStateStore.swift`: `struct AppStateSnapshot` (`static let currentVersion = 1`; `version`, `controlLabel`, `initialBalanceMinor`, `expenses`). `protocol AppStatePersisting` (`loadSnapshot() -> AppStateLoadResult`, `saveSnapshot(_:) throws`). `final class FileAppStateStore` — атомарная запись (tmp + `replaceItemAt`/`moveItem`, откат `removeItem(tmp)` при сбое), декодер `.iso8601`, проверка `snapshot.version == AppStateSnapshot.currentVersion` при чтении. **`saveSnapshot` — готовый механизм атомарной замены состояния на диске; этап 08 переиспользует его через протокол `AppStatePersisting`, не дублируя файловый код.**
- `FinancePOC/ExpenseStore.swift`: `struct ExpenseStore` — `init(snapshot: AppStateSnapshot)` создаёт состояние из снимка (метка, баланс, расходы); `balanceMinor` вычисляемое; `appStateSnapshot()` обратно.
- `FinancePOC/Expense.swift`: `struct Expense: Identifiable, Equatable, Codable` — `id: UUID`, `amountMinor: Int`, `createdAt: Date`.
- `FinancePOC/DiagnosticLog.swift`: `DiagnosticEvent` — строковые константы; журнал расширяем без изменения типа.
- `FinancePOC/ContentView.swift`: `@State store: ExpenseStore?`; `private let persisting: any AppStatePersisting = FileAppStateStore(directoryURL: Documents)`; `appendDiagnostic(event:experimentId:availability:resultText:)` (best-effort, лимит 200); кнопка «Экспорт копии в «Файлы»» в блоке «Журнал испытаний» (строки 278–281), `.fullScreenCover(isPresented: $isBackupPickerPresented)` с `BackupFolderPickerView` (строки 195–209), алерты через `.alert(isPresented: .init(get:set:))` (строки 210–231). Аддитивная точка интеграции импорта — тот же блок кнопок и те же паттерны состояния.

### Тесты
- `FinancePOCTests/` — Swift Testing (`import Testing`, `@testable import FinancePOC`; сьюты — `struct` c `@Test func`, без `@Suite`; изоляция файлового хранилища — свежий временный каталог `FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)` + `defer { try? FileManager.default.removeItem(at:) }`; ошибки — `Issue.record`). Сейчас 67 тестов (по `state.md`, этап 07: 52 существующих + 15 `BackupExportTests.swift`).
- Тестовый target `FinancePOCTests` (`project.xcproj`): host `FinancePOC`; папка `FinancePOCTests` подключена **каталоговой ссылкой** — новые тест-файлы подхватываются без правки проекта (практика этапов 04–07).

### Конфигурация (`FinancePOC.xcodeproj/project.xcproj`, JSON-формат Xcode 27.3)
- Target `FinancePOC`: `IPHONEOS_DEPLOYMENT_TARGET = 27.0` (строка 62); `SWIFT_VERSION = 5.0` (77); `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` (74); `SWIFT_APPROACHABLE_CONCURRENCY = YES` (73); `ENABLE_APP_SANDBOX = YES`; **`ENABLE_USER_SELECTED_FILES = readonly`** (строка 49); `PRODUCT_BUNDLE_IDENTIFIER = com.sergeyluzhinpersonalteam.FinancePOC`; `DEVELOPMENT_TEAM = KGDQ4LAGJX`; `CODE_SIGN_STYLE = Automatic`.
- Проектный `IPHONEOS_DEPLOYMENT_TARGET = 27.3` (строка 159); `ENABLE_TESTABILITY[config=Debug] = YES`.
- Каталоговые ссылки на папки `FinancePOC` и `FinancePOCTests` подтверждены (практика этапов 04–07; исполнитель подтверждает фактом сборки).
- Shared-схема `FinancePOC.xcodeproj/xcshareddata/xcschemes/FinancePOC.xcscheme`.

### Проверенные средства среды (фактические прогоны этапов 05–07, `state.md`)
- `xcodebuild build -project FinancePOC.xcodeproj -scheme FinancePOC -destination 'generic/platform=iOS' -allowProvisioningUpdates` — BUILD SUCCEEDED (этап 07).
- `xcodebuild test -project FinancePOC.xcodeproj -scheme FinancePOC -destination 'platform=iOS Simulator,name=iPhone 18 Pro'` — TEST SUCCEEDED, 67/67 (этап 07). iPhone 17 Pro не подходит (iOS 26.0 < 27.0).
- **Планировщик shell не запускал**: команды взяты из фактически выполненных прогонов этапов 05–07; исполнитель перепроверяет инструменты (шаг 1) и фиксирует факт.

### Протокол (`docs/POC.md`)
- POC-13 (строка 56): «Экспортировать условную копию (вне контейнера), изменить данные, импортировать; отменить/проверить повреждённый файл» — критерий: «Исходные данные восстановлены; отказ и ошибка не разрушают текущее состояние». Исход: «Не проверено». Экспортная половина опыта закрыта этапом 07; **импортная половина — этап 08; строка POC-13 закрывается после него** (`state.md`, следующий шаг).

## 3. Связанные файлы

| Файл | Роль в этапе |
|---|---|
| `plan.md` | Требования этапа 08, критерий приёмки, правила статусов и iPhone-доказательств |
| `AGENTS.md` | Язык, идентификаторы на английском, запрет комментариев в коде, минимальные изменения, запрет git-коммитов |
| `FinancePOC/BackupImport.swift` | **Новый файл**: `BackupImportOutcome`, `BackupImportError`, `BackupImportSummary`, протокол чтения/валидации + реализация, `BackupImportFlow` (разделы 4.2–4.5) |
| `FinancePOC/BackupImportView.swift` | **Новый файл**: `BackupFilePickerView` — `UIViewControllerRepresentable`-обёртка `UIDocumentPickerViewController` (выбор файла) + `Coordinator`-delegate по образцу `BackupExportView.swift` |
| `FinancePOC/Backup.swift` | **Изменение (аддитивно)**: константы событий `restore_saved`/`restore_cancelled`/`restore_failed` в `BackupDiagnosticEvent`. Кодирование и `BackupFile` не меняются |
| `FinancePOC/ContentView.swift` | **Изменение (аддитивно)**: кнопка «Восстановить из копии…», состояние потока импорта, `.fullScreenCover` с пикером файлов, алерт подтверждения (дата + число записей), алерты успеха/ошибки, события журнала |
| `FinancePOCTests/BackupImportTests.swift` | **Новый файл**: тесты чтения, валидации, подтверждения, замены и исходов (раздел 6) |
| `FinancePOC/AppStateStore.swift` | Read-only: `AppStateSnapshot`, `AppStatePersisting`, `FileAppStateStore.saveSnapshot` — механизм атомарной замены переиспользуется через протокол |
| `FinancePOC/ExpenseStore.swift`, `Expense.swift` | Read-only: `ExpenseStore.init(snapshot:)` — применение восстановленного снимка |
| `FinancePOC/DiagnosticLog.swift` | Read-only: тип журнала не меняется; журнал НЕ восстанавливается и НЕ очищается импортом |
| `FinancePOCTests/BackupExportTests.swift` и прочие | Read-only: регрессия, 67 существующих тестов должны остаться зелёными без правок |
| `FinancePOC.xcodeproj/project.xcproj` | **Не меняется**: папки исходников — каталоговые ссылки |
| `docs/POC.md` | Исполнитель закрывает строку POC-13 только после подтверждения пользователя (раздел 5, шаг 8) |
| `state.md`, `plan.md` (статус) | Обновляет исполнитель после завершения, не планировщик |

## 4. Технические решения

### 4.1. Механизм выбора файла: `UIDocumentPickerViewController(forOpeningContentTypes: [UTType.json])`

Экспорт (этап 07) писал **файл** в выбранную **папку**. Для импорта симметричный и более точный UX — выбор самого файла, а не папки со сканированием:

- `BackupFilePickerView` — `UIViewControllerRepresentable` по образцу `BackupExportView.swift`: `UIDocumentPickerViewController(forOpeningContentTypes: [UTType.json], asCopy: false)` (`import UniformTypeIdentifiers`), `allowsMultipleSelection` по умолчанию `false`; `Coordinator: NSObject, UIDocumentPickerDelegate` с колбэками `onFilePicked([URL])` / `onCancel` (delegate-методы: `documentPicker(_:didPickDocumentsAt:)`, `documentPickerWasCancelled(_:)` — те же, что уже компилируются в этапе 07; деприкейченные варианты не использовать).
- Чтение через security-scoped URL: `startAccessingSecurityScopedResource()` (при `false` → `BackupImportError.accessDenied`) → чтение `Data` → `stopAccessingSecurityScopedResource()` в `defer`. Scope живёт до конца сессии пикера/приложения — этого достаточно для одноразового чтения файла подтверждения.
- Отмена пикера → исход `.cancelled`, данные не трогаются, сообщения об успехе нет (критерий приёмки).
- **Запасной путь (решение исполнителя в границах этапа, зафиксировать в отчёте):** если системный пикер не показывает/не даёт выбрать файлы, созданные этим приложением (риск 5.1), допустим fallback — тот же `BackupFolderPickerView` (выбор папки) + выбор первого файла, соответствующего маске `financepoc-backup-*.json`, внутри папки; валидация и подтверждение при этом не меняются. Выбор fallback-пути — деталь реализация в границах «Выбрать файл», отдельного согласования с пользователем не требует; наблюдение фиксируется для протокола.
- `asCopy: true` (копия файла в контейнер приложения) — альтернатива security-scoped чтению; не рекомендуется как основная (лишняя дубликация файлов пользователя), допустима исполнителем при отказе scope-чтения (риск 5.2).

### 4.2. Валидация до записи — два независимых уровня версий + поля + уникальность ID

Новый файл `FinancePOC/BackupImport.swift`:

```swift
enum BackupImportError: Error {
    case accessDenied
    case invalidData
    case unknownFormatVersion(Int)
    case unknownSnapshotVersion(Int)
    case duplicateExpenseID(UUID)
}
```

Порядок проверки (каждый отказ — исключение до каких-либо записей):
1. **Чтение:** файл существует, `Data` не пуста → иначе `.invalidData`.
2. **Целостность (JSON):** `JSONDecoder` (`.dateDecodingStrategy = .iso8601`, как `FileAppStateStore.decoder`) декодирует `BackupFile`; повреждённый/обрезанный JSON или отсутствие любого обязательного ключа (`formatVersion`, `exportedAt`, `snapshot`, а внутри снимка — `version`, `controlLabel`, `initialBalanceMinor`, `expenses`) → декодер бросает ошибку → оборачивается в `.invalidData`. Отдельная проверка ключей через `JSONSerialization` не вводится: `Codable`-декодирование в Swift уже гарантирует наличие и типы всех обязательных полей (отсутствующий ключ — ошибка декодирования). Дополнительная семантическая валидация полей не добавляется (пустой `controlLabel` и т.п. не отбраковывается — приложение генерирует метку всегда, лишних отказов для PoC не нужно).
3. **Версия контейнера:** `file.formatVersion == BackupFile.currentFormatVersion`, иначе `.unknownFormatVersion(file.formatVersion)`.
4. **Версия снимка:** `file.snapshot.version == AppStateSnapshot.currentVersion`, иначе `.unknownSnapshotVersion(file.snapshot.version)`.
5. **Уникальность ID:** `Set(file.snapshot.expenses.map(\.id)).count == file.snapshot.expenses.count`, иначе `.duplicateExpenseID(id)` (первый найденный дубль).

Чтение/валидация — отдельный тестируемый слой:

```swift
protocol BackupReading: Sendable {
    func readAndValidate(at url: URL) throws -> BackupFile
}

final class BackupFileReader: BackupReading { }
```

`BackupFileReader` — без зависимостей от SwiftUI/UIKit; тестируется на временных файлах (позитивный файл, битый JSON, пустой файл, неизвестные версии, дубли ID).

### 4.3. Атомарность замены состояния

Замена состояния на диске выполняется **через существующий `AppStatePersisting.saveSnapshot`** (`FileAppStateStore` — атомарный паттерн tmp + `replaceItemAt` с откатом; этап 05 протестирован). Дублирования файлового кода нет.

Порядок применения (координатор `BackupImportFlow`, раздел 4.4):
1. Пользователь выбрал файл → чтение + валидация (4.2) → при успехе координатор держит валидированный `BackupFile` и отдаёт UI сводку для подтверждения; **никакой записи на диск нет**.
2. Пользователь подтвердил замену → `try persisting.saveSnapshot(file.snapshot)`:
   - **сбой записи** → исход `.failed(error)`; in-memory `store` НЕ обновляется, файл `app-state.json` остаётся прежним (атомарность `FileAppStateStore` + откат tmp гарантируют, что неудачная замена не разрушает текущее состояние — это и есть критерий «при ошибке дополнительная запись остаётся»);
   - **успех** → только теперь `store = ExpenseStore(snapshot: file.snapshot)` в UI; состояние в памяти и на диске совпадают.
3. Порядок «сначала диск, потом память» — осознанный: при сбое записи приложение продолжает работать на прежних данных; обратный порядок (сначала память) при сбое диска дал бы расхождение памяти и диска до перезапуска.

Импорт восстанавливает **набор целиком** (метка + баланс + все расходы одним снимком), частичного слияния записей нет — это соответствует требованию «Восстанавливать набор целиком» и критерию «исходные ID, метка и баланс совпадают с копией».

### 4.4. Координатор исходов (тестируемость)

По образцу `BackupExportFlow`, но с двумя фазами (выбор → подтверждение), потому что подтверждение замены — решение пользователя между чтением и записью:

```swift
enum BackupImportOutcome: Equatable {
    case previewed(BackupImportSummary)
    case cancelled
    case restored(AppStateSnapshot)
    case failed(any Error)

    static func == (lhs: BackupImportOutcome, rhs: BackupImportOutcome) -> Bool { ... }
}

struct BackupImportSummary: Equatable, Sendable {
    let exportedAt: Date
    let expenseCount: Int
}

final class BackupImportFlow {
    init(reading: any BackupReading = BackupFileReader(), onFinish: @escaping (BackupImportOutcome) -> Void)
    func filePicked(_ urls: [URL])
    func pickerCancelled()
    func restoreConfirmed(file: BackupFile, persisting: any AppStatePersisting)
}
```

- `filePicked`: чтение + валидация; успех → `.previewed(BackupImportSummary(exportedAt:expenseCount:))` и координатор запоминает валидированный `BackupFile`; ошибка → `.failed(error)` (данные не тронуты).
- `pickerCancelled()` → `.cancelled`.
- `restoreConfirmed(file:persisting:)` → `saveSnapshot`; успех → `.restored(snapshot)`, ошибка → `.failed(error)` (раздел 4.3).
- `BackupImportOutcome: Equatable` с кастомным `==` по образцу `BackupExportOutcome` (URL/снимок сравнимы, `any Error` — только факт case).

### 4.5. Подтверждение замены: дата и число записей

Требование `plan.md`: «Показать дату и число записей, запросить подтверждение замены».

- UI-алерт (паттерн `.alert(isPresented: .init(get:set:))` из `ContentView.swift`): заголовок «Заменить текущие данные?», сообщение с **датой экспорта из файла** (`exportedAt`, человекочитаемый локальный формат, например `dd.MM.yyyy HH:mm`) и **числом записей** (`snapshot.expenses.count`); кнопки «Заменить» (`role: .destructive`) и «Отмена» (`role: .cancel`).
- Для тестируемости текста — чистая функция в `BackupImport.swift`: `enum BackupImportSummaryFormatter { static func detailsText(exportedAt: Date, expenseCount: Int) -> String }` с фиксированным `DateFormatter` (locale `ru_RU`), детерминированная для тестов (образец `BackupFileNameFormatter`). Точный текст — на усмотрение исполнителя (русский), главное — обе величины и запрос подтверждения.
- **Отмена на подтверждении** — это не `.cancelled` пикера, а «пользователь отказался от замены»: данные не меняются, исход `.failed` не формируется; координатор сбрасывает состояние ожидания подтверждения. Событие журнала — `restore_cancelled` с пометкой, что отменено подтверждение (см. 4.6).
- Успех → алерт «Данные восстановлены: <имя файла или число записей>» (текст на усмотрение исполнителя); ошибка → алерт «Не удалось восстановить данные» + текст ошибки.

### 4.6. События журнала испытаний (аддитивно, best-effort)

Расширить `BackupDiagnosticEvent` в `FinancePOC/Backup.swift` (текущие три константы не менять):

```swift
static let restored = "restore_saved"
static let restoreCancelled = "restore_cancelled"
static let restoreFailed = "restore_failed"
```

- `restore_saved` — успешная замена: `resultText` = «метка …, расходов: N» (сверка с критерием приёмки видна в журнале), `availability` = «восстановлено из копии»;
- `restore_cancelled` — отмена пикера или отмена подтверждения;
- `restore_failed` — ошибка чтения/валидации/замены: `resultText` = текст ошибки.

Запись — через существующий `appendDiagnostic` в `ContentView` (best-effort `try?`); ошибка журнала не влияет на импорт и данные (инвариант этапа 06). Журнал испытаний **не восстанавливается** из файла и не очищается импортом (раздел 1).

### 4.7. Ограничения кода и совместимость
- Комментарии в коде запрещены, включая тесты (`AGENTS.md`); идентификаторы только английские; UI-тексты русские.
- Правки `ContentView.swift` и `Backup.swift` аддитивные: поведение этапов 03–07 (баланс, метка, список, ошибки, журнал, экспорт) не меняется; `ExpenseStore`/`AppStateStore`/`DiagnosticLog`-типы не трогаются.
- Тесты — Swift Testing, стиль существующих файлов (`struct ... { @Test func ... }`, `#expect`, `Issue.record`), `@testable import FinancePOC`.
- Поточковая изоляция: `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`, `SWIFT_APPROACHABLE_CONCURRENCY = YES` — протоколы объявлять `Sendable` по образцу `BackupWriting`/`DiagnosticLogPersisting`; чтение маленького JSON на UI-потоке приемлемо для PoC (как этапы 05–07).
- Точные сигнатуры delegate-методов `UIDocumentPickerDelegate` исполнитель сверяет по фактическому SDK при компиляции (уже проверены в этапе 07 на `BackupExportView.swift`).

## 5. Ход выполнения

### Шаг 0 (агент). Старт
1. `git status` / `git diff --stat` — зафиксировать стартовое состояние; артефакты `.DS_Store`/`xcuserstate` — не трогать. Убедиться, что изменения этапа 07 закоммичены пользователем (открытый вопрос `state.md`, шаг 1).
2. Перевести этап 08 в `plan.md` в `in_progress`; обновить `state.md`.

### Шаг 1 (агент). Проверка инструментов (фактический прогон за исполнителем)
| Команда | Назначение | Ожидание |
|---|---|---|
| `xcodebuild -version` | Подтверждение Xcode | 27.x (по `state.md`: 27.3) |
| `xcodebuild -list -project FinancePOC.xcodeproj` | Схема и targets | `FinancePOC`, `FinancePOCTests` |
| `xcrun simctl list devices available` | Фактический список симуляторов | Есть iPhone 18 Pro (iOS 27.x); iPhone 17 Pro не использовать |

Планировщик shell не запускал — команды следуют из фактических прогонов этапов 05–07; исполнитель подтверждает фактом и помечает расхождения.

### Шаг 2 (агент). Чтение, валидация, координатор
1. `FinancePOC/BackupImport.swift`: `BackupImportError`, `BackupImportSummary`, `BackupReading`/`BackupFileReader` (порядок проверки из 4.2), `BackupImportOutcome`, `BackupImportSummaryFormatter`, `BackupImportFlow` (разделы 4.3–4.5).
2. `FinancePOC/Backup.swift`: три новые константы в `BackupDiagnosticEvent` (4.6).
3. Контроль по коду: нет комментариев, идентификаторы английские, логика не зависит от SwiftUI/UIKit, кодирование/декодирование совпадает с `FileAppStateStore`, никаких записей до подтверждения.

### Шаг 3 (агент). Обёртка пикера файлов
1. `FinancePOC/BackupImportView.swift`: `BackupFilePickerView` — `UIViewControllerRepresentable` c `Coordinator` (pick/cancel → колбэки, слабая ссылка), `UIDocumentPickerViewController(forOpeningContentTypes: [UTType.json], asCopy: false)` (4.1).
2. Проверить по SDK фактические имена delegate-методов; не использовать deprecated-варианты.

### Шаг 4 (агент). UI-интеграция в `ContentView.swift`
1. Кнопка «Восстановить из копии…» в блоке «Журнал испытаний» рядом с «Экспорт копии в «Файлы»» (`.disabled(store == nil)`).
2. Фаза импорта + `.fullScreenCover` с `BackupFilePickerView`; `.cancelled` → молчаливое закрытие; `.previewed(summary)` → алерт подтверждения с датой и числом записей (4.5); подтверждение → `restoreConfirmed(file:persisting:)` с передачей существующего `persisting`; `.restored(snapshot)` → `store = ExpenseStore(snapshot: snapshot)` + алерт успеха; `.failed` → алерт с текстом ошибки.
3. **In-memory `store` обновляется только после успешного `.restored`** (4.3): при отмене, ошибке чтения/валидации и сбое записи состояние экрана не меняется.
4. События журнала `restore_saved` / `restore_cancelled` / `restore_failed` через существующий `appendDiagnostic` (4.6).
5. `#Preview`/`#Playground` — не ломать (`#Playground` не трогать).

### Шаг 5 (агент). Тесты
1. `FinancePOCTests/BackupImportTests.swift` — кейсы раздела 6; изоляция — свежий временный каталог/файл на тест (практика `BackupExportTests`). Для сценария сбоя записи — фейковый `any AppStatePersisting` внутри тест-файла, бросающий ошибку в `saveSnapshot` (без правок продакшен-кода).
2. Папка `FinancePOCTests` — каталоговая ссылка, правка `project.xcproj` не нужна; исполнитель подтверждает фактом сборки.

### Шаг 6 (агент). Автоматические проверки (обязательные)
1. Сборка приложения:
```
xcodebuild build -project FinancePOC.xcodeproj -scheme FinancePOC -destination 'generic/platform=iOS' -allowProvisioningUpdates
```
   Ожидание: BUILD SUCCEEDED (та же команда PASS на этапах 04–07). При ошибке подписи — порядок обхода этапа 03, вывод дословно в отчёт.
2. Прогон тестов:
```
xcodebuild test -project FinancePOC.xcodeproj -scheme FinancePOC -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```
   Ожидание: TEST SUCCEEDED, 67 существующих + новые тесты зелёные. Имя симулятора сверить с фактическим `simctl list` (шаг 1). Команды и destination — из фактических прогонов этапа 07 (`stages/stage-07.md`, раздел «Проверки» в `state.md`); исполнитель подтверждает фактом.
3. `git diff --check` — чисто.
4. Статусы честно: `PASS` / `FAIL` / `NOT_RUN`.

### Шаг 7 (агент → пользователь). Ручная проверка на физическом iPhone (обязательная)
Инструкция пользователю (короткие шаги, ожидаемый результат; данные условные):
1. Подключить iPhone, разблокировать; в Xcode: схема `FinancePOC`, destination — устройство; ⌘R (**установка поверх**, приложение не удалять).
2. Зафиксировать исходные данные: открыть приложение, записать **метку**, **баланс** и **число расходов** на экране. Если файла копии ещё нет — сделать экспорт (кнопка «Экспорт копии в «Файлы»», этап 07) в папку, например «На iPhone» → «FinancePOC»; убедиться, что алерт «Копия сохранена» появился.
3. **Добавить расход:** тапнуть «+», ввести `850`, «Сохранить». Ожидание: в списке на одну запись больше, баланс уменьшился.
4. **Отмена импорта:** тапнуть «Восстановить из копии…» → в пикере выбрать файл `financepoc-backup-….json` → в алерте подтверждения проверить, что показаны **дата экспорта** (близкая ко времени экспорта) и **число записей** (на 1 меньше текущего) → тапнуть «Отмена». Ожидание: алерт закрылся, расход 850 ₽ **остался** в списке, метка/баланс не изменились; в журнале — `restore_cancelled`, не `restore_saved`.
5. **Отмена пикера:** тапнуть «Восстановить из копии…» → «Отмена» в самом пикере. Ожидание: пикер закрылся молча, данных нет; в журнале — `restore_cancelled`.
6. **Повреждённый файл:** выбрать в «Файлах» любой файл, не являющийся корректным снимком (например, не-JSON-документ, если пикер его показывает; при фильтре `[UTType.json]` пикер может не давать выбрать такой файл — тогда зафиксировать это наблюдение как результат шага, а сценарий «битый JSON» считается закрытым автотестами 6.1–6.2). При доступном выборе повреждённого файла: алерт «Не удалось восстановить данные», данные **не изменились**; в журнале — `restore_failed`.
7. **Успешное восстановление:** тапнуть «Восстановить из копии…» → выбрать файл копии → в подтверждении сверить дату и число записей → «Заменить». Ожидание: алерт успеха; расход 850 ₽ **исчез** из списка; **метка и баланс совпадают с шагом 2**; ID расходов в списке — те же, что в копии (сверить с предпросмотром файла из шага 5 этапа 07); в журнале — `restore_saved`.
8. **Перезапуск:** полностью закрыть приложение (свайп вверх в app-switcher), открыть с иконки. Ожидание: те же метка, ID и баланс, что после восстановления (состояние записано на диск, не только в памяти).
9. Сообщить агенту PASS/FAIL по пунктам 4–8 дословно; при отклонении — что именно видно. Скриншоты — только демо-данные.

**Стоп-правило (критерий приёмки):** если на шаге 7–8 данные потеряны или повреждены — **остановить эксперименты с обновлением (этапы 09+) до исправления**, зафиксировать наблюдение; этап не закрывается.

### Шаг 8 (агент). Завершение
1. До подтверждения пользователя этап остаётся `in_progress`.
2. После подтверждения: статус 08 → `completed`; обновить `state.md` (checkpoint: файлы импорта, проверки, следующий шаг — этап 09).
3. Закрыть строку POC-13 в `docs/POC.md` (строка 56): результат «Исходные данные восстановлены; отказ и ошибка не разрушают текущее состояние» — `PASS` при успешных шагах 4–8, с датой, сборкой и доказательствами по правилам `plan.md` (раздел «Как выполнять план», п. 5).
4. Вызвать отдельного субагента `stage-tester`, дождаться отчёта; при дефектах — до двух циклов «исправление → повторное тестирование».
5. Никаких git-коммитов.

## 6. Тесты

Фреймворк — Swift Testing (практика проекта, 67 существующих тестов). Новый файл `FinancePOCTests/BackupImportTests.swift`; изолированное хранилище — временный каталог/файл на тест. Кейсы нумеруются продолжением существующей нумерации (68+).

### 6.1. Чтение и валидация (`BackupFileReader`)
| # | Сценарий | Ожидаемый результат | Тип |
|---|---|---|---|
| 1 | Корректный файл, записанный `BackupFolderWriter` (round-trip с этапом 07) | `readAndValidate` возвращает `BackupFile`, равный исходному: `snapshot.controlLabel`, `initialBalanceMinor`, все `expenses` с ID и временем | позитивный (ядро критерия) |
| 2 | Файл с `formatVersion = 2` (и `formatVersion = 0`) | ошибка `unknownFormatVersion`; данные приложения не трогаются | негативный (критерий «неизвестная версия») |
| 3 | Файл с `snapshot.version = 2` при корректном `formatVersion = 1` | ошибка `unknownSnapshotVersion` — оба уровня версий проверяются независимо | негативный |
| 4 | Повреждённый JSON (обрезанные байты / не-JSON-текст) | ошибка `invalidData` | негативный (критерий «повреждение») |
| 5 | Пустой файл (0 байт) | ошибка `invalidData` | негативный |
| 6 | Файл без ключа `snapshot` (или без `controlLabel` внутри снимка) | ошибка декодирования → `invalidData` — обязательные поля не принимаются | негативный |
| 7 | Два расхода с одинаковым `id` | ошибка `duplicateExpenseID` | негативный |
| 8 | Валидный файл без расходов (`expenses: []`) | успех; `expenseCount == 0` | граничный |
| 9 | Чтение несуществующего пути | бросается ошибка (доступ/чтение) | негативный |
| 10 | Round-trip: `BackupImportSummaryFormatter.detailsText` с фиксированной датой | строка содержит дату и число записей, детерминирована | позитивный (критерий «показать дату и число записей») |

### 6.2. Координатор: исходы и атомарность замены
| # | Сценарий | Ожидаемый результат | Тип |
|---|---|---|---|
| 11 | `filePicked` с корректным файлом | `.previewed(summary)`; `summary.expenseCount` совпадает с файлом; **ни один файл состояния не записан** (диск не тронут до подтверждения) | позитивный |
| 12 | `pickerCancelled` | `.cancelled`; файлы состояния не созданы/не изменены | негативный (критерий «при отмене… остаётся») |
| 13 | `filePicked` с битым/чужим файлом | `.failed(error)`; данные состояния не изменены | негативный (критерий «при… ошибке… остаётся») |
| 14 | `restoreConfirmed` с фейковым `persisting`, бросающим ошибку в `saveSnapshot` | `.failed(error)`; старый снимок на диске (через настоящий `FileAppStateStore` во временном каталоге, не тронутый фейком) и в памяти не изменены — «сбой замены» из `plan.md` | негативный (ядро критерия) |
| 15 | `restoreConfirmed` с настоящим `FileAppStateStore` во временном каталоге, затем `loadSnapshot` | `.restored(snapshot)`; загруженный снимок == снимок файла: метка, баланс, **все ID**; «дополнительная запись» до импорта исчезает после импорта | позитивный (ядро критерия) |
| 16 | Импорт не мутирует журнал: до и после `restoreConfirmed` журнал (отдельный `FileDiagnosticLogStore`) не изменён | импорт не трогает журнал испытаний | позитивный (границы 1) |

### 6.3. Регрессия
| # | Сценарий | Ожидаемый результат | Тип |
|---|---|---|---|
| 17 | Существующие 67 тестов без правок | все зелёные (аддитивность правок, 4.7) | регрессия |

Ручной кейс шага 7 остаётся обязательным; автотесты и симулятор его не заменяют (поведение системного пикера и видимость файла в «Файлах» автотестом не воспроизводятся).

## 7. Критерии приёмки, риски и блокеры

### Критерии приёмки (из `plan.md`)
1. Выбран файл; целостность, версия, обязательные поля и уникальность ID проверены **до записи** → тесты 1–9 (порядок: валидация в `filePicked`, запись только в `restoreConfirmed` — тест 11 фиксирует отсутствие записи до подтверждения).
2. Показаны дата и число записей, запрошено подтверждение замены → `BackupImportSummary`/`BackupImportSummaryFormatter` (тест 10) + алерт подтверждения в UI (шаг 4, ручной шаг 7.4).
3. Набор восстанавливается целиком → тест 15 (метка + баланс + все ID одним снимком).
4. Автотесты: корректный файл, повреждение, неизвестная версия, сбой замены → тесты 1, 4, 2–3, 14.
5. При отмене и ошибке дополнительная запись остаётся → тесты 12–14 + ручной шаг 7.4–7.6.
6. После успешного импорта дополнительная запись исчезает, ID/метка/баланс совпадают с копией → тест 15 + ручной шаги 7.7–7.8.
7. На iPhone: расход после экспорта → отмена → повреждённый файл → восстановление копии → перезапуск → ручной шаг 7 (обязательное участие пользователя).
8. Строка POC-13 в `docs/POC.md` закрыта после успешного ручного шага 7.

**Условия завершения:**
- Этап → `completed`: код + тесты реализованы; сборка PASS; все unit-тесты раздела 6 PASS; пользователь подтвердил шаги 4–8 на физическом iPhone; `stage-tester` без дефектов; строка POC-13 закрыта.
- Этап → `in_progress`: код и тесты готовы, подтверждения с iPhone нет.
- Этап → `blocked`: платформенное ограничение делает импорт невозможным в границах этапа (например, пикер не даёт выбрать файлы копии и fallback 4.1 не работает) — с доказательством и выводом по правилам `plan.md` (раздел «Как выполнять план», п. 4); либо обнаружена потеря данных (стоп-правило шага 7).

### Риски и блокеры
1. **Пикер может не показать файлы, созданные приложением** (тип `.json` у «обычных» файлов в «Файлах» определяется расширением; поведение «На iPhone»/iCloud может отличаться). Митигация: fallback-путь 4.1 (выбор папки + маска `financepoc-backup-*.json`) — решение исполнителя в границах этапа, фиксируется в отчёте; ручной шаг 7.6–7.7 проверяет фактическое поведение. Существенного architectural-решения не требует: UX-контракт «выбрать файл копии» сохраняется.
2. **Security-scoped чтение при `ENABLE_USER_SELECTED_FILES = readonly`** (`project.xcproj`, строка 49): чтение выбранного файла живёт в security-scoped сессии пикера; ожидание — работает как в этапе 07 (запись там же подтверждена вручную). **Непроверенное допущение** — подтверждается ручным шагом 7; при отказе — `asCopy: true` (4.1), тоже без изменения конфигурации проекта. Изменение capability проекта не требуется и при необходимости потребовало бы согласования с пользователем.
3. **Разрушение данных при сбое замены** — самый дорогой сценарий. Митигация: порядок «диск → память» (4.3), атомарная запись `FileAppStateStore` (этап 05), тест 14, стоп-правило шага 7: при потере данных эксперименты с обновлением останавливаются до исправления (прямое требование критерия приёмки).
4. **Отмена «свайпом/тапом вне»** — `documentPickerWasCancelled` вызывается штатно (опыт этапа 07, риск 6 `stages/stage-07.md`); если на устройстве какой-то жест не даёт колбэк — сброс фазы в `onDisappear` representable без сообщения об успехе.
5. **Дубликат ID в файле** практически недостижим (UUID из `Expense`), но требование `plan.md` явное — проверка есть (тест 7); отказ безопасен (данные не трогаются).
6. **Совместимость формата этапа 07:** если пользовательские файлы созданы сборкой до этапа 07 — контракт тот же (этап 07 — первая реализация экспорта), расхождений не ожидается; неизвестные версии отбраковываются тестами 2–3.
7. **`docs/POC.md` и `state.md`:** закрывать POC-13 и переводить этап в `completed` **только** после фактического подтверждения пользователя; до этого честный статус `in_progress` (правило `plan.md`: симулятор и сборка не доказывают совместимость).

### Открытые вопросы (не блокеры; зафиксировать решения исполнителя в отчёте)
- Основной путь пикера файлов vs fallback-путь с папкой (4.1, риск 1) — на усмотрение исполнителя по факту поведения системы.
- Точный текст алертов подтверждения/успеха/ошибки и формат даты в подтверждении (4.5) — русский текст на усмотрение исполнителя, главное — дата и число записей.
- Поведение пикера с не-JSON-файлами на реальном устройстве (шаг 7.6) — зафиксировать наблюдение для протокола независимо от исхода.