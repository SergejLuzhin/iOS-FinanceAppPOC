# FinancePOC — checkpoint

## Текущий этап: этап 14 — Установка расширения WidgetKit (POC-03, часть 1) — `completed` (2026-12-20). Протокол POC-03 часть 1 внесён в `docs/POC.md` (шапка 0.6, матрица, запись раздела 6) по решению пользователя «PASS + «Ограничения»» (прецедент POC-10); независимая проверка stage-tester — PASS. **Следующий этап: 15 — Общие данные приложения и виджета (`pending`, POC-04, уточнение POC-03): не начинать без явной команды пользователя, отдельное планирование через stage-planner.**

Дата: 2026-12-20. Ветка `develop`. HEAD: `815f379` («Этап 13 - окончательное подтверждение»). Изменения этапа 14 не закоммичены — коммит работа пользователя; `xcuserstate`/`.DS_Store` не индексировать; судьбу `xcschememanagement.plist` (автосхема расширения, изменение CLI) — на решение пользователя.

### Изменённые файлы этапа 14
- `FinancePOC.xcodeproj/project.xcproj`: таргет `FinancePOCWidget` (`app-extension`, id `98F852C430D7C92F0090FC5B`), Products-запись, folder-группа `FinancePOCWidget` (членство — таргет расширения; `membership-exceptions` — `WidgetText.swift` также в приложении), dependency приложения + copy-фаза «Embed Foundation Extensions» (`PlugIns`), bump `CURRENT_PROJECT_VERSION` 8→9. Правки — официальным CLI `xcodeproj` (JSON-формат Xcode 27.3).
- `FinancePOC.xcodeproj/xcshareddata/xcschemes/FinancePOC.xcscheme`: `BuildActionEntry` для расширения; `xcuserdata/.../xcschememanagement.plist`: автосхема (CLI, пользовательские данные).
- `FinancePOCWidget/` (новые): `FinancePOCWidgetBundle.swift`, `TestWidget.swift` (`StaticConfiguration`, `systemSmall`, kind `FinancePOCWidgetTest`), `TestWidgetView.swift`, `TestWidgetProvider.swift` (один entry, policy `.never`, версия из `Bundle.main` расширения), `WidgetText.swift` (чистый билдер, в двух таргетах), `Info.plist` (`com.apple.widgetkit-extension`, XPC!).
- `FinancePOCTests/WidgetTextTests.swift` (новые): 3 теста. Код приложения `FinancePOC/` и прежние тесты не изменены.
- `docs/POC.md`: шапка версия 0.6 + POC-03 часть 1 в статусе; матрица: POC-03 → «Частично: часть 1 — PASS + «Ограничения» (2026-12-20, этап 14); показ данных — Не проверено (этап 15)»; запись «#### POC-03 — часть 1 … · PASS + «Ограничения» · 2026-12-20» в разделе 6. Чек-лист «Решение о переходе» не отмечен (этап 25).
- `plan.md`: этап 14 → `completed`. `stages/stage-14.md`: §§7.0–7.2 и §14 заполнены. `state.md`: этот checkpoint.

### Ключевые решения
- **Bundle ID расширения — `com.sergeyluzhinpersonalteam.FinancePOC.Widget`** (сегмент через точку): плановый `...FinancePOCWidget` отклонён симулятором («app extension placeholder … does not match required prefix» — дословно §13.2.1 `stages/stage-14.md`). App ID создан автоматически; Personal Team поддерживает Widget-расширение — подтверждено установкой.
- Статус POC-03 часть 1 — «PASS + «Ограничения»» (решение пользователя 2026-12-20; прецедент POC-10). Ограничения в протоколе: контрольные значения (метка/N/баланс) численно не зафиксированы; детали галереи дословно не записаны; статический timeline — долговременное поведение в объёме этапов 16–18; показ данных — этап 15.
- Виджет структурно не читает данные приложения (без App Group/хранилищ); пользователь подтвердил неизменность данных.
- Ручная фаза 2026-12-20 (сборка 1.0 (9)): установка поверх без ошибок подписи; виджет найден и размещён; показывает «Тестовый виджет FinancePOC сборка 1.0 (9)»; остаётся на месте после закрытия приложения и блокировки iPhone.

### Проверки
- Сборка `xcodebuild build` (generic/platform=iOS, -allowProvisioningUpdates): **PASS** (0 предупреждений; `.appex` в `PlugIns/`, подписан Team `KGDQ4LAGJX`; подтверждено также чистой сборкой stage-tester в свежий DerivedData).
- Автотесты `xcodebuild test` (iPhone 18 Pro, iOS 27.3): **PASS** — 159/159 (156 прежних + 3 новых).
- stage-tester (независимая проверка агентской части): **PASS** (2 minor — зафиксированы в §13 `stages/stage-14.md`, кодовых дефектов нет).
- `git diff --check`: **PASS**; git add/commit/push агентом не выполнялись.
- Ручная фаза §6: **выполнена** пользователем 2026-12-20 (дословные отчёты — §7.0 `stages/stage-14.md`).

### Следующий шаг
1. Пользователь: закоммитить изменения этапа 14 (`project.xcproj`, `FinancePOC.xcscheme`, `FinancePOCWidget/`, `FinancePOCTests/WidgetTextTests.swift`, `docs/POC.md`, `plan.md`, `stages/stage-14.md`, `state.md`; не индексировать `xcuserstate`/`.DS_Store`; `xcschememanagement.plist` — на решение).
2. Следующий — **этап 15 — Общие данные приложения и виджета** (POC-04, уточнение POC-03): App Groups для обоих компонентов, минимальный снимок (метка/баланс/время/номер изменения), чтение в виджете, отсутствие снимка и ошибка чтения. Только по явной команде пользователя; сначала планирование через stage-planner (`stages/stage-15.md`).
3. Открытых блокеров нет. Напоминание: профиль подписи истекает **2026-12-25T10:38:29Z** — для этапов 15+ может понадобиться переустановка; при задержке свыше ~5 дней и отказе запуска — риск сценария этапа 23.