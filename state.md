# FinancePOC — checkpoint 2026-12-21 (этап 17Б.2 — in_progress)

Этап 17Б.2 «Сохранение непосредственно из большого виджета» — `in_progress`: реализация и все автоматические проверки завершены и независимо подтверждены (`stage-tester`, STATUS: PASS, дефектов нет, циклы после первого не потребовались). Обязательная ручная фаза на iPhone (§17Б.2.8 `stages/stage-17.md`) — NOT_RUN, выполняет пользователь; без неё этап не может быть `completed`. План этапа — `stages/stage-17.md` §§17Б.2.0–17Б.2.11; результаты исполнителя и тестировщика — §17Б.2.11. Предыдущий checkpoint (17Б.1 — completed) — в git-истории (коммит 8eb65c8) и §§17Б.1.* этого же файла.

## Изменённые/новые файлы

- Создано: `FinancePOCWidget/QuickExpenseSaving.swift` (общий: `SaveQuickExpenseIntentError` + `QuickExpenseSaving` — saveExpense/recordSave/appendDiagnostic, diagnostics опционален), `FinancePOCWidget/KeypadSaveFlow.swift` (общий: `KeypadSaveRequest`, `KeypadSaveFlow` — процесс-независимый flow), `FinancePOCTests/KeypadSaveFlowTests.swift` (22 теста, сценарии §17Б.2.6).
- Изменено: `FinancePOC/SaveQuickExpenseIntent.swift` (извлечение + обёртки старых сигнатур; контракт Back Tap не тронут), `FinancePOC/KeypadHandler.swift` (делегирование flow), `FinancePOCWidget/KeypadIntent.swift` (`[.widgetKitExtension]`, composition-корень расширения, `diagnostics = nil`), `FinancePOCWidget/KeypadWidget.swift` (динамическая метка сборки), `FinancePOCTests/KeypadTests.swift` (мета-тест таргета), `FinancePOC.xcodeproj/project.xcproj` (membership-exceptions приложение → расширение для 6 файлов; 2 новых файла в исключениях; 1.0 (18) → 1.0 (19) в обеих целях), `plan.md` (17Б.2 → in_progress), `stages/stage-17.md`, `state.md`. `UserInterfaceState.xcuserstate` — побочный эффект сборок, сохранён.
- Не тронуто: `FinancePOCWidget/{KeypadDraft,KeypadEditIntent,KeypadTrace,TestWidget*,WidgetSnapshot,WidgetKind,WidgetLaunch,WidgetText}.swift`, `FinancePOC/{AppStateStore,AppStateMigration,WidgetSnapshotPublisher,ContentView,Expense,ExpenseStore,AmountParsing,DiagnosticLog,Backup*,MyApp,AppDelegate}.swift`, entitlements, схема, `docs/POC.md`, старые §§17Б.0–17Б.5.

## Ключевые решения

- Сохранение из виджета исполняется в процессе расширения (`KeypadIntent` → `allowedExecutionTargets = [.widgetKitExtension]`, подтверждён на устройстве в 1.0 (17) для edit-сценария; `[.main]` не доставлялся в `perform()` в трёх сборках) и пишет расход напрямую в `app-state.json` App Group через общий `QuickExpenseSaving` — без запуска интерфейса приложения и без отложенного импорта.
- Единая реализация защиты (withLock/flock, проверка ID до `ExpenseStore.add`, дедупликация `recordSave`, переполнения, «pending до записи состояния», публикация после освобождения блокировок) — извлечена дословно в `QuickExpenseSaving`/`KeypadSaveFlow`; обёртки старых сигнатур сохраняют точки вызова и 247 baseline-тестов.
- ID расхода = UUID сеанса черновика; отмена меняет UUID (запоздалые кнопки игнорируются); после успеха — новый сеанс; запись не теряется при следующих сохранениях из приложения/команды (перечитывание под блокировкой; тест 18 §17Б.2.6).
- `perform()` сохраняет defer-reload таймлайна `keypad` при любом выходе; успех публикует один снимок и reload обоих kind (publisher уже так делал — правки не потребовались).
- Ограничение (принято): `expense_saved` из расширения в журнал приложения не пишется (Documents недоступен расширению); наблюдаемость — `KeypadTrace` (`keypad-save-start/result`, имя процесса и сборка). Миграция из расширения не выполняется (гарантии приложения 17Б.1); при `.empty`/`.failedRead` расширение отказывается безопасно.
- Членство приложение → расширение — `membership-exceptions` (основной вариант плана), подтверждён сборкой; перенос файлов не понадобился.

## Проверки (2026-12-21, Xcode 27.3, iOS SDK 27.3)

- PASS: полный Test на симуляторе iPhone 18 Pro iOS 27.3 — **269/269** в 34 наборах (baseline 247 + 22 новых), 0 предупреждений. Цикл исправлений 1: 4 падения новых тестов — дефекты только тестов (арифметика 859→delete→85; равенство Expense с createdAt; каталог для KeypadTrace), производственный код не менялся.
- PASS: сборка `generic/platform=iOS` с подписью (Apple Development: luzhin.s@ya.ru, TeamIdentifier KGDQ4LAGJX); расширение встроено; версии 1.0 (19) в обоих продуктах; `FINANCEPOC_APP` только у приложения.
- PASS: метаданные App Intents — «Сохранить быстрый расход» (openAppWhenRun=false, «Название»/«Сумма») не изменён; `KeypadEditIntent`/`KeypadIntent` в расширении — таргет `com.apple.widgetkit-extension`, не discoverable.
- PASS: `analyze` (0 предупреждений), `git diff --check`.
- PASS: независимый `stage-tester` — STATUS: PASS, дефектов нет: состав изменений, 269/269 тестов, сборка устройства с подписью (`codesign --verify --deep --strict` OK), версии 1.0 (19), метаданные интентов, дословность извлечения защиты, покрытие 22 сценариев §17Б.2.6, визуальный запуск приложения в симуляторе («Сборка: 1.0 (19)»). Профиль подписи действителен до 2026-12-27. Подробности — §17Б.2.11 `stages/stage-17.md`.
- NOT_RUN: ручная фаза на iPhone (§17Б.2.8) — требует пользователя; доставка интента сохранения в расширение и `flock app-state.lock` из расширения на физическом устройстве (подтверждаются только ручной фазой); UI большого виджета на устройстве.

## Следующий шаг

Ручная фаза на iPhone (§17Б.2.8 `stages/stage-17.md`) — выполняет пользователь по готовым шагам: установка 1.0 (19) поверх без удаления; ввод/сохранение 850 ₽ и 12,50 ₽ (обычный и быстрый набор, исправления, отмена, повторное «Сохранить»); «до подтверждения расхода нет»; сверка баланса обоих виджетов с приложением и журнала; отсутствие потерь при следующих сохранениях из приложения и прежней Back Tap-команды. Наблюдения фиксируются в §17Б.2.8 дословно; до них этап 17Б.2 остаётся `in_progress`. Затем — сравнение опытов и отдельное согласование с пользователем (назначение кнопки «+», итог POC-06, оформление `docs/POC.md`). Git-коммиты не выполняются — изменения передаются пользователю для индексации.
