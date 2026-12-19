# FinancePOC — checkpoint

## Текущий этап: 07 — Экспорт через «Файлы» · `completed` (2026-12-19). Следующий: 08 — Безопасное восстановление (pending)

Дата: 2026-12-19. Ветка `develop`. Этап 06 закоммичен пользователем (`2676514`).

### Результат этапа 07 · `completed`
- **Контракт экспорта (для этапа 08):** JSON `{ formatVersion: 1, exportedAt (iso8601), snapshot: AppStateSnapshot(version: 1, controlLabel, initialBalanceMinor, expenses) }`; кодирование идентично `FileAppStateStore` (iso8601, prettyPrinted, sortedKeys). Имя файла: `financepoc-backup-<yyyyMMdd-HHmmss>.json` (локальное время, locale en_POSIX). Журнал испытаний в экспорт НЕ включён.
- **Механизм:** `UIDocumentPickerViewController(forOpeningContentTypes: [UTType.folder], asCopy: false)` + запись через `FileManager` с security-scoped доступом. Исходы: `BackupExportOutcome` — `.saved(URL)` / `.cancelled` / `.failed(any Error)`. Отмена → молчаливое закрытие, событие журнала `backup_cancelled`, без сообщения об успехе. Успех → алерт «Копия сохранена: <имя>», событие `backup_saved`. Ошибка → алерт + `backup_failed`.
- Новые файлы: `FinancePOC/Backup.swift` (`BackupFile`, `BackupFileNameFormatter`, `BackupExportOutcome`, `BackupExportError`, `BackupWriting`/`BackupFolderWriter` — атомарная запись по паттерну этапа 05, `BackupExportFlow`, `BackupDiagnosticEvent`), `FinancePOC/BackupExportView.swift` (`BackupFolderPickerView` — UIViewControllerRepresentable + Coordinator-delegate), `FinancePOCTests/BackupExportTests.swift` (15 тестов), `stages/stage-07.md`.
- Изменён `FinancePOC/ContentView.swift` (аддитивно): кнопка «Экспорт копии в «Файлы»» под блоком журнала, `.fullScreenCover` с пикером, алерты успеха/ошибки, события журнала. Не менялись: `AppStateStore.swift`, `ExpenseStore.swift`, `Expense.swift`, `DiagnosticLog.swift`, `project.xcproj`, существующие тесты.

### Проверки
- Сборка `xcodebuild build -destination 'generic/platform=iOS' -allowProvisioningUpdates`: **PASS** (первый прогон FAIL — неверный инициализатор пикера `forOpening:` → исправлен на `forOpeningContentTypes:asCopy:`; предупреждений Swift: 0, подтверждено тестировщиком в чистом DerivedData).
- Тесты iPhone 18 Pro: **PASS — 67/67** (первый прогон FAIL: 4 теста round-trip с субсекундными `Date()` — исправлен фиксированными датами, практика проекта; регрессия 52 существующих зелёная).
- `git diff --check`: **PASS**.
- stage-tester (независимая проверка): **PASS**, дефектов нет; код-ревью против stage-07 (разделы 4–7) PASS; визуальная проверка главного экрана в симуляторе (кнопка «Экспорт копии в «Файлы»» на месте, вёрстка этапов 03–06 цела) PASS.
- UI-поток экспорта в симуляторе (пикер, алерты): NOT_RUN (тапы недоступны) — заменён ручной проверкой пользователя.
- Ручная проверка на физическом iPhone (шаг 7 `stages/stage-07.md`, подтверждена пользователем 2026-12-19 через интерактивный опрос в opencode): **PASS** —
  - экспорт в папку: алерт «Копия сохранена: financepoc-backup-…json»;
  - после полного закрытия приложения файл найден в «Файлах», содержимое совпадает с исходным набором (метка, ID, суммы);
  - отмена: пикер закрылся молча, данные не изменились, сообщения об успехе нет;
  - журнал испытаний содержит `backup_saved` и `backup_cancelled`.
- Риск 2 (security-scoped запись при `ENABLE_USER_SELECTED_FILES = readonly`): подтверждён вручную — запись вне контейнера работает без изменения capability.

### Ключевые решения
- `UIActivityViewController`/`ShareLink` отклонены: нет колбэка отмены → требование «различать успех/отмену/ошибку» невыполнимо. Принят пикер папок + собственная запись.
- `formatVersion` контейнера и `snapshot.version` — два независимых уровня для валидации этапа 08.
- Риск (подтверждается только вручную): security-scoped запись при `ENABLE_USER_SELECTED_FILES = readonly`; при отказе — изменение capability потребует согласования с пользователем.

### Следующий шаг
1. Пользователь коммитит изменения этапа 07 (git add/commit — работа пользователя).
2. Этап 08 «Безопасное восстановление» (pending, POC-13): импорт читает зафиксированный контракт `BackupFile` (`formatVersion` + `snapshot.version`), проверка целостности/уникальности ID до записи, подтверждение замены; перед реализацией — `stages/stage-08.md` через stage-planner. Строку POC-13 в `docs/POC.md` закрывать после этапа 08.