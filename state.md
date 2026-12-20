# FinancePOC — checkpoint

## Текущий этап: этап 15 — Общие данные приложения и виджета (POC-04, уточнение POC-03) — `completed` (2026-12-20). Протокол внесён в `docs/POC.md` (шапка 0.7, матрица, записи раздела 6 «POC-04» и «POC-03 — часть 2») по решению пользователя «PASS + «Ограничения»» (прецеденты POC-10/POC-03); независимая проверка stage-tester — PASS. **Следующий этап: 16 — Обновление после сохранения (`pending`, POC-05): не начинать без явной команды пользователя, отдельное планирование через stage-planner.**

Дата: 2026-12-20. Ветка `develop`. HEAD: `cfae3d1` («Этап 14 — Установка расширения WidgetKit»). Изменения этапа 15 не закоммичены — коммит работа пользователя; `xcuserstate`/`.DS_Store` не индексировать.

### Изменённые файлы этапа 15
- Новые: `FinancePOC/FinancePOC.entitlements` (application-groups + явный user-selected.read-only), `FinancePOCWidget/FinancePOCWidget.entitlements` (application-groups), `FinancePOCWidget/WidgetSnapshot.swift` (общий код снимка: `WidgetSharedStorage`, `WidgetSnapshot`, `WidgetSnapshotLoadResult`, `WidgetSnapshotStore` — атомарная запись по образцу `FileAppStateStore`), `FinancePOCTests/WidgetSnapshotTests.swift` (12 тестов).
- Изменены: `FinancePOC.xcodeproj/project.xcproj` (CLI `xcodeproj`: `CODE_SIGN_ENTITLEMENTS` обоим таргетам, `REGISTER_APP_GROUPS = YES` расширению, bump 9→10 обоим, `membership-exceptions` + `WidgetSnapshot.swift` в таргет приложения); `FinancePOC/ContentView.swift` (три controlled-триггера в секции испытаний + события журнала + экранная строка результата); `FinancePOC/DiagnosticLog.swift` (события `widget_snapshot_saved/corrupted/deleted`); `FinancePOCWidget/WidgetText.swift` (билдер `bodyText(snapshotState:)` — 4 явных состояния, свой форматтер баланса, старый билдер сохранён); `FinancePOCWidget/TestWidgetProvider.swift` (чтение снимка, placeholder — `.empty`); `FinancePOCWidget/TestWidget.swift` (только `description`); `FinancePOCTests/WidgetTextTests.swift` (+5 тестов); `docs/POC.md` (шапка 0.7; матрица POC-03/POC-04; записи раздела 6); `plan.md` (этап 15 → `completed`); `stages/stage-15.md` (§§6.6, 7, 13, 14). Контракты приложения (`Expense`/`ExpenseStore`/`AppStateStore`/`Backup*`/интенты/роутеры) не тронуты.

### Ключевые решения и находки
- **App Groups работают end-to-end на бесплатном Personal Team**: автоматическая подпись зарегистрировала `group.com.sergeyluzhinpersonalteam.FinancePOC` без ошибок; профили пересозданы, истечение **2026-12-27T09:37:56Z** (позже прежней даты 2026-12-25). Виджет прочитал обе метки (A `9AF78256`, B `0D270A12`) с балансом; все состояния подтверждены на iPhone (дословные отчёты — §14.1 `stages/stage-15.md`).
- **Отклонение подписи (зафиксировано)**: Xcode пересоздал профили без `com.apple.security.files.user-selected.read-only` (ключ отфильтрован из `.xcent`); импорт копии после этого работает — независимость security-scoped доступа пикера подтверждена эмпирически (регрессия POC-13 PASS).
- **Находка для этапов 16/18**: при policy `.never` переразмещение виджета не обновило домашний экран (превью в галерее обновляется сразу); обновление — только после перезагрузки iPhone (в т.ч. без переразмещения). `WidgetCenter.reloadTimelines` этапа 16 — необходимость.
- **Ограничение отображения**: в `systemSmall` целиком видны ~3 строки — подсказка «запишите снимок в приложении» обрезана, строка «Изм. №N · время» не была видна; правка текстов отложена до этапа 16 (решение пользователя).
- Автоматическая публикация снимка при сохранении/восстановлении и reload — этап 16 (границы соблюдены); метка снимка ≠ контрольная метка приложения (разные сущности, сверка через журнал).
- Дефект теста при первом прогоне (175/176): iso8601 отсекает дробную часть `updatedAt` — исправлено сравнением по полям + допуск 1 с; повторный прогон 176/176.

### Проверки
- Сборка `xcodebuild build` (generic/platform=iOS, `-allowProvisioningUpdates`): **PASS** (0 предупреждений; `.appex` в `PlugIns/`; `.entitlements` в бандлах 0; подтверждено чистой сборкой stage-tester).
- `codesign -d --entitlements`: **PASS** — application-groups у `.app` и `.appex`, Team `KGDQ4LAGJX`; user-selected.read-only у приложения не сохранён (отклонение выше).
- Автотесты `xcodebuild test` (iPhone 18 Pro, iOS 27.3): **PASS — 176/176** (159 регрессия + 17 новых); stage-tester прогнал повторно самостоятельно — **PASS**.
- stage-tester (независимая проверка): **PASS** — дефектов нет (0 critical/major/minor).
- Ручная фаза §6: **выполнена пользователем 2026-12-20** (установка 1.0 (10), четыре состояния виджета, метки A/B, регрессия POC-13, целостность данных).
- `git diff --check`: **PASS**; git add/commit/push агентом не выполнялись.

### Следующий шаг
1. Пользователь: закоммитить изменения этапа 15 (`project.xcproj`, два `.entitlements`, `WidgetSnapshot.swift`, `ContentView.swift`, `DiagnosticLog.swift`, `WidgetText.swift`, `TestWidgetProvider.swift`, `TestWidget.swift`, `WidgetSnapshotTests.swift`, `WidgetTextTests.swift`, `docs/POC.md`, `plan.md`, `stages/stage-15.md`, `state.md`; не индексировать `xcuserstate`/`.DS_Store`).
2. Следующий — **этап 16 — Обновление после сохранения** (POC-05): публикация снимка после успешной записи/восстановления, `WidgetCenter.reloadTimelines`, замеры обновления на iPhone; учесть находки этапа 15 (обновление только через перезагрузку при `.never`; правка текстов виджета — сюда же). Только по явной команде пользователя; сначала планирование через stage-planner (`stages/stage-16.md`).
3. Открытых блокеров нет. Напоминание: окно профиля подписи — до **2026-12-27T09:37:56Z** (профиль пересоздан сборкой этапа 15); при задержке свыше ~5 дней и отказе запуска — риск сценария этапа 23.