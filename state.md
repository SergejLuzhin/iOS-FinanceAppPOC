# FinancePOC — checkpoint

## Текущий этап: 11 — Действие в «Командах» · `completed` · POC-07 (2026-12-19, ручная фаза подтверждена пользователем). Следующий: 12 — Back Tap и скорость ввода (pending; не начинать без явной команды).

Дата: 2026-12-19. Ветка `develop`. HEAD: `f035fed` (этап 10). Изменения этапа 11 НЕ закоммичены (коммит — работа пользователя).

### Результат этапа 11 (код + ручная фаза на физическом iPhone)
- Новый `FinancePOC/OpenQuickExpenseIntent.swift` — `OpenQuickExpenseIntent: AppIntent`: `openAppWhenRun = true`, title «Быстрый расход», без параметров; `perform()` → `requestOpen(router: .shared)` → `openQuickExpense()`. Метаданные бандла: intent зарегистрирован, discoverable (подтверждено stage-tester).
- `FinancePOC/QuickExpenseRouter.swift` — добавлен `static let shared = QuickExpenseRouter()`; семантика методов не менялась; холодный старт покрывается отложенным запросом этапа 10 (`setUIReady`).
- `FinancePOC/ContentView.swift` — 1 строка: роутер из `.shared` вместо локального экземпляра.
- Новые тесты: `FinancePOCTests/OpenQuickExpenseIntentTests.swift` — 6 тестов (кейсы 6.1.1–6.1.6 `stages/stage-11.md`): контракт intent, title, отложенный запрос до готовности UI, открытие при готовом UI, защита от дублей, `perform()` на `.shared` (`@Suite(.serialized)`).
- Bump: `project.xcproj` — `CURRENT_PROJECT_VERSION` 3 → 4 (одна строка), итог сборки 1.0 (4). MARKETING_VERSION, Team `KGDQ4LAGJX`, Bundle ID, deployment target 27.0 не тронуты; entitlements не добавлялись.
- Контракты `AppStateSnapshot`/`BackupFile`/`DiagnosticEntry` и форматы не менялись; существующие тесты не правились.
- `docs/POC.md`: строка POC-07 матрицы → `PASS (2026-12-19)`; добавлен раздел «POC-07» с результатом, доказательством и ограничениями (подтверждение пользователя суммарно по состояниям A/B/C; раздельные счётчики нажатий/записей не фиксировались).
- `stages/stage-11.md` — детальный план этапа (stage-planner).

### Проверки
- Сборка `generic/platform=iOS`: **PASS** (BUILD SUCCEEDED, 0 предупреждений Swift; исполнитель и stage-tester независимо).
- Тесты iPhone 18 Pro (iOS 27.3): **PASS — 103/103** (97 существующих + 6 новых).
- `-showBuildSettings`: **PASS** (CURRENT_PROJECT_VERSION = 4; Team/Bundle ID/MARKETING_VERSION прежние).
- `git diff --check`: **PASS**.
- stage-tester (независимая проверка): цикл 1 — **PASS**, дефектов нет; дополнительно: метаданные App Intents в бандле PASS, визуальный запуск в симуляторе PASS («Сборка: 1.0 (4)», форма сама не открылась), SwiftLint/SwiftFormat NOT_RUN (не настроены).
- Ручная проверка на физическом iPhone (шаг 7 `stages/stage-11.md`): **PASS** — подтверждение пользователя 2026-12-19 (дословно): «Все работает. Из любых состояний быстрая команда открывает приложение с сразу открытой формой для добавления расхода. Сама форма рабочая, расход добавляется».

### Следующий шаг
1. Пользователь коммитит изменения этапа 11 (git add/commit — работа пользователя).
2. Этап 12 разбит на подпункты 12А–12Г (решение пользователя 2026-12-19: замерить и сравнить все варианты Back Tap отдельно). Следующий — **12А** (назначение команды на жест + базовый замер); выполнять строго по очереди, один подпункт за сессию; протокол POC-08 сводится на 12Г. Перед 12А — `stages/stage-12.md` через stage-planner.
3. Напоминание: профиль подписи истекает 2026-12-25T10:38:29Z — при задержке более ~5 дней учесть риск этапа 23 (правило этапа 09 в `plan.md`).
