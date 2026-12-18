# FinancePOC — checkpoint

## Текущий этап: 04 — Быстрый расход в памяти · `completed` (2026-12-18). Следующий: 05 — Локальное сохранение (pending)

Дата: 2026-12-18. Ветка `develop`, HEAD `d6afe53` (коммитов агент не делал; коммит выполняет пользователь).

### Результат этапа 04 · `completed`
- Логика: `FinancePOC/Expense.swift` (`Expense`: UUID-id, сумма в целых копейках `Int`, `createdAt` с инъекцией), `FinancePOC/AmountParsing.swift` (чистая функция `parseMinor`: «850»→85000, «12,50»/«12.50»→1250; пусто/ноль/отрицательное/мусор/>2 знаков/переполнение → nil), `FinancePOC/ExpenseStore.swift` (`ExpenseStore`: баланс от 1 000 000 копеек; `ExpenseFormModel` с `didSave`-гардом — защита от двойного нажатия).
- UI в `ContentView.swift`: баланс из `@State` store через `NumberFormatter` ru_RU с 2 знаками («10 000,00 ₽»), список записей (сумма + время) с пустым состоянием `ContentUnavailableView` только при пустом списке, форма: `TextField` + `.keyboardType(.decimalPad)`, «Сохранить» `disabled(!canSave)` + гард в модели, «Отмена» без изменений store. `#Playground`/`import Playgrounds` не тронуты.
- Тестовый target `FinancePOCTests` создан через `xcrun xcodeproj target add` (unit-test-bundle, host `FinancePOC`, `TEST_HOST`/`BUNDLE_LOADER`/dependency/`SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor`/`SWIFT_VERSION=5.0`); создана shared-схема `xcshareddata/xcschemes/FinancePOC.xcscheme` с Test-действием (автогенерируемая схема его не содержала). 20 юнит-тестов (Swift Testing) в `FinancePOCTests/`.
- Детальный план: `stages/stage-04.md` (stage-planner, STATUS: READY).

### Затронутые файлы
- Новые: `FinancePOC/Expense.swift`, `FinancePOC/AmountParsing.swift`, `FinancePOC/ExpenseStore.swift`, `FinancePOCTests/` (3 файла), `FinancePOC.xcodeproj/xcshareddata/xcschemes/FinancePOC.xcscheme`, `stages/stage-04.md`.
- Изменены: `FinancePOC/ContentView.swift`, `FinancePOC.xcodeproj/project.xcproj` (аддитивно: test target + группа `FinancePOCTests`; пользовательская запись `state.md` сохранена), `plan.md` (статус 04 → `completed`), `state.md`.
- Артефакты, не тронуты: `.DS_Store`, `UserInterfaceState.xcuserstate`; `xcschememanagement.plist` модифицирован автоматически при прогоне xcodebuild (не откатывался).

### Проверки
- Сборка приложения `xcodebuild build -destination 'generic/platform=iOS' -allowProvisioningUpdates`: **PASS** (BUILD SUCCEEDED; тестировщиком повторена в чистом DerivedData — 0 warnings/0 errors компилятора Swift).
- Прогон тестов `xcodebuild test -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`: **PASS** — 20/20 тестов в 3 сьютах (финальный прогон после исправлений, подтверждён тестировщиком).
- `git diff --check`: **PASS** (чисто, подтверждено дважды).
- Независимая проверка stage-tester: цикл 1 **FAIL** (2 minor: крах парсера на переполнении Int при вставке 17–19 цифр — исправлен через `multipliedReportingOverflow`/`addingReportingOverflow` + регрессионный тест `rejectsOverflowingValues`; checkpoint не обновлён на старте — исправлено) → цикл 2 **PASS** — дефектов нет, все критерии приёмки подтверждены, визуальная проверка главного экрана в симуляторе PASS.
- Ручная проверка на физическом iPhone (кейсы 3–6 `stages/stage-04.md`, шаг 6): **PASS** — подтверждения пользователя 2026-12-18 (интерактивно, 5/5 кейсов: запуск ⌘R, 850→9 150,00 ₽, «12,50»→9 137,50 ₽, негативные кейсы, двойной тап→одна запись). Критерии приёмки подтверждены.
- Интерактивная проверка формы в симуляторе: **NOT_RUN** (simctl не отправляет тапы; заменена ручной проверкой на iPhone — PASS).

### Ключевые решения
- Деньги — целые копейки `Int` (план 4.1); деление на 100 только в формате.
- Парсер принимает запятую и точку как разделитель; разделители разрядов («1 000») не поддерживаются (ограничение PoC, риск 7.6).
- Защита от двойного нажатия двухуровневая: `disabled(!canSave)` в UI + `didSave`-гард в `ExpenseFormModel` (покрыт тестом).
- Формат баланса «10 000,00 ₽» (2 знака, план 4.7); вид без копеек — правка одной настройки по желанию пользователя.
- Тесты — Swift Testing; тестовый target через CLI `xcrun xcodeproj` (вариант A плана 4.6); Test-действие добавлено shared-схемой (риск 7.4 реализован).
- Симулятор iPhone 17 Pro не подходит (iOS 26.0 < deployment target 27.0); для тестов использовать iPhone 18 Pro (iOS 27.3).

### Открытые вопросы
- Отслеживаемый `xcuserstate` и `xcschememanagement.plist` модифицированы — решение о восстановлении/оставлении за пользователем.
- Перед коммитом этапа 04 пользователь делает коммит (агент коммиты не выполняет).

### Следующий шаг
Этап 05 «Локальное сохранение» (`pending`, подготовка POC-02): сохранять начальный баланс, записи с ID и временем, контрольную метку; читать состояние при запуске; отличать первый запуск от ошибки чтения; автотесты записи/чтения в изолированном хранилище. Перед реализацией — `stages/stage-05.md` через stage-planner. Пользователь сначала делает коммит этапа 04.