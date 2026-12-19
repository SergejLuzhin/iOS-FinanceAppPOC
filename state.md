# FinancePOC — checkpoint

## Текущий этап: 08 — Безопасное восстановление · `completed` (2026-12-19). Следующий: 09 — Установка поверх действующей сборки (pending)

Дата: 2026-12-19. Ветка `develop`. HEAD: `6d37782` (этап 07). Изменения этапа 08 НЕ закоммичены (коммит — работа пользователя).

### Результат этапа 08 · `completed`
- **Механизм импорта:** пикер файлов `UIDocumentPickerViewController(forOpeningContentTypes: [UTType.json], asCopy: false)` → security-scoped чтение → валидация **до записи** (непустые данные → JSON/обязательные поля через Codable → `formatVersion == 1` → `snapshot.version == 1` → уникальность ID) → алерт подтверждения с датой экспорта (ru_RU, `dd.MM.yyyy HH:mm`) и числом записей → запись через `AppStatePersisting.saveSnapshot` (атомарный паттерн этапа 05) → **только после успеха** in-memory `store`. Порядок «сначала диск, потом память»: при сбое данные не меняются.
- **Исходы:** успех → алерт + `restore_saved`; отмена пикера/подтверждения → молчаливое закрытие + `restore_cancelled`; ошибка → алерт + `restore_failed`. Журнал испытаний импортом не мутируется.
- **Новые файлы:** `FinancePOC/BackupImport.swift` (`BackupImportError` — включая `.noFilePicked` по образцу этапа 07; `BackupImportSummary`; `BackupImportOutcome`; `BackupReading`/`BackupFileReader`; `BackupImportSummaryFormatter`; `BackupImportFlow` — держит валидированный `pendingFile`, `restoreConfirmed(persisting:)`, `confirmationCancelled()`), `FinancePOC/BackupImportView.swift` (`BackupFilePickerView`), `FinancePOCTests/BackupImportTests.swift` (17 тестов), `stages/stage-08.md`.
- **Изменено аддитивно:** `FinancePOC/Backup.swift` (+3 константы `BackupDiagnosticEvent`), `FinancePOC/ContentView.swift` (+103 строки: кнопка «Восстановить из копии…», fullScreenCover с пикером, алерты подтверждения/успеха/ошибки, события журнала), `docs/POC.md` (строка POC-13 → PASS, раздел результатов, шапка). Не менялись: контракт `BackupFile`, `project.xcproj`, `AppStateStore`, `ExpenseStore`, `Expense`, `DiagnosticLog`, существующие тесты.

### Проверки
- Сборка `xcodebuild build -destination 'generic/platform=iOS' -allowProvisioningUpdates`: **PASS** (0 предупреждений Swift, чистый DerivedData — подтверждено stage-tester).
- Тесты iPhone 18 Pro: **PASS — 84/84** (67 существующих + 17 новых; регрессия без правок). История: 1-й прогон FAIL (optional-паттерн `?` + warning `.disabled` в `mainScreen`), 2-й FAIL (субсекундные `Date()` в тесте журнала — iso8601 теряет дробную часть; исправлено фиксированными датами), 3-й PASS; независимый прогон stage-tester: PASS.
- `git diff --check`: **PASS**.
- stage-tester (независимая проверка): **PASS**, дефектов нет; код-ревью против `stages/stage-08.md` и критериев приёмки — PASS; визуальная проверка главного экрана в симуляторе — PASS.
- Ручная проверка на физическом iPhone (шаг 7 `stages/stage-08.md`, подтверждена пользователем 2026-12-19 через интерактивный опрос в opencode): **PASS** —
  - расход 850 ₽ добавлен после экспорта;
  - отмена подтверждения: расход остался, метка/баланс не изменились, в подтверждении показаны дата и число записей, `restore_cancelled`;
  - отмена пикера: молчаливое закрытие, `restore_cancelled`;
  - повреждённый файл: пикер `[UTType.json]` не дал выбрать (наблюдение зафиксировано в POC-13; путь ошибки закрыт автотестами);
  - успешное восстановление: расход 850 ₽ исчез, метка/баланс/ID совпали с копией, `restore_saved`;
  - перезапуск с иконки: те же метка, ID, баланс;
  - потеря данных отсутствует (стоп-правило не сработало).
- Risk 2 плана (security-scoped чтение при `ENABLE_USER_SELECTED_FILES = readonly`): подтверждён вручную — работает без изменения конфигурации проекта.
- Интерактивный UI-поток в симуляторе: NOT_RUN (тапы недоступны) — заменён ручной проверкой пользователя.

### Ключевые решения
- Основной путь импорта — выбор файла пикером; fallback «папка + маска `financepoc-backup-*.json`» НЕ реализован (не понадобился: пикер показывает файлы копии).
- `restoreConfirmed(persisting:)` вместо эскизного `restoreConfirmed(file:persisting:)`: координатор держит валидированный файл — восстановление без чтения невозможено.
- Кнопка «Восстановить из копии…» без `.disabled(store == nil)`: она внутри `mainScreen(store:)` с неопциональным параметром (Store гарантированно загружен).

### Следующий шаг
1. Пользователь коммитит изменения этапа 08 (git add/commit — работа пользователя).
2. Этап 09 «Установка поверх действующей сборки» (pending, POC-02 часть 1): внешняя копия данных до обновления, фиксация метки/ID/числа записей/баланса/номера сборки; изменение номера сборки; установка поверх с теми же Team и Bundle ID (приложение не удалять); сверка данных до импорта и новая запись после обновления; записать инструкцию обновления и срок действия профиля. Перед этапом — `stages/stage-09.md` через stage-planner.
