# FinancePOC — checkpoint

## Текущий этап: этап 13 — Локальное уведомление (POC-10) — `in_progress`. Агентская часть готова и независимо проверена (stage-tester PASS после одного цикла исправлений). Ручная фаза §§6.1–6.5 выполнена пользователем 2026-12-19, §7 `stages/stage-13.md` заполнен по её отчёту (доставка во всех состояниях, нажатие открывает журнал, отказ через настройки, «расход не создан»). **Осталось: отдельная сессия заполнения протокола POC-10 (`docs/POC.md` строка 54 + раздел 6) и согласование результата с пользователем → `completed`.** Следующий этап: 14 — Установка расширения WidgetKit (`pending`); не начинать без явной команды пользователя.

Дата: 2026-12-19. Ветка `develop`. HEAD: `d5fa979` (этап 12Г закоммичен пользователем). Изменения этапа 13 не закоммичены (коммит — работа пользователя; `xcuserstate`/`.DS_Store` не индексировать).

### Изменённые файлы этапа 13
- Новые: `FinancePOC/LocalNotificationCoordinator.swift` (протокол `TestNotificationScheduling`, `TestNotificationTemplate`: identifier `poc10-test`, eventId `POC-10`, интервал 60 с, тело без суммы; координатор без `AppStatePersisting` — структурная гарантия «не создаёт расход»; `UNUserNotificationCenterAdapter`), `FinancePOC/NotificationEventRouter.swift` (отложенный переход «нажатие → журнал испытаний», монотонный счётчик `diagnosticsRequestID`), `FinancePOC/AppDelegate.swift` (`UNUserNotificationCenterDelegate`: `didReceive`/`willPresent`; чистая `eventId(from:)`), `FinancePOCTests/LocalNotificationCoordinatorTests.swift` (12 тестов), `FinancePOCTests/NotificationEventRouterTests.swift` (8 тестов).
- Изменённые: `FinancePOC/MyApp.swift` (`@UIApplicationDelegateAdaptor`), `FinancePOC/ContentView.swift` (кнопка «Запросить и запланировать уведомление», статус разрешения, текст результата, `setUIReady` для роутера уведомлений, `onChange` → открытие журнала + запись `notification_tapped`), `FinancePOC/DiagnosticLog.swift` (аддитивно 4 константы `DiagnosticEvent`; **позже: `timestampFormatter` UTC → `TimeZone.current`**), `FinancePOC/LocalNotificationCoordinator.swift` (**позже: `fireTimeFormatter` UTC → `TimeZone.current`**), `project.xcproj` (`CURRENT_PROJECT_VERSION` **6→8**; 7 — агентская часть этапа, 8 — исправление часового пояса журнала), `plan.md` (этап 13 → `in_progress`), `stages/stage-13.md` (план + §13 отметка + §7.0 промежуточное наблюдение), `state.md`, `FinancePOCTests/DiagnosticLogTests.swift` (два теста с жёстко заданной временной строкой сделаны независимыми от часового пояса).
- `docs/POC.md` НЕ изменялся (заполнение строки 54 и раздела 6 — отдельная сессия после фактических проверок, прецедент 12Г).

### Ключевые решения
- Архитектура по `stages/stage-13.md` §§3: протокол-обёртка над `UNUserNotificationCenter` (тестируемость), минимальный AppDelegate-адаптер (контракты этапа 10 не тронуты), «секция испытаний» — существующий sheet `DiagnosticLogView`, защита от дублей (снять pending `poc10-test` перед add), журнал — существующий `FileDiagnosticLogStore` (retention 200, формат не менялся).
- Исправления после цикла 1 stage-tester: wiring `notificationRouter.setUIReady` в `loadState` (был критический дефект — цепочка «нажатие → журнал» мертва); Bool-флаг заменён на счётчик `diagnosticsRequestID` (повторные нажатия не теряются).
- Отклонения (осознанные, §13 `stages/stage-13.md`): `willPresent` = `[.banner, .list, .sound]` (в SDK нет `.alert`); eventId из `launchOptions` не извлекается (ключа нет; холодный запуск покрыт `didReceive` — подтвердить сценарием 6.3); фактический HEAD входа — `d5fa979`, не `30e8e85` как ожидал план §2.

### Проверки
- Сборка `xcodebuild build` (generic/platform=iOS, -allowProvisioningUpdates): **PASS** (0 предупреждений; повторена после исправления часового пояса, сборка 1.0 (8)).
- Автотесты `xcodebuild test` (iPhone 18 Pro, iOS 27.3): **PASS** — 156/156 (повторены после исправления часового пояса).
- `git diff --check`: **PASS**; git add/commit/push не выполнялись.
- stage-tester: цикл 1 — **FAIL** (1 critical + 2 minor) → исправлено → цикл 2 — **PASS** (дефектов нет; визуальная проверка симулятора: секция, кнопка, статус «Уведомления: не запрошено», «Сборка: 1.0 (7)» на момент проверки).
- Исправление часового пояса (наблюдение пользователя, §7.0 `stages/stage-13.md`): сборка и тесты **PASS** после правки; независимая повторная проверка stage-tester **NOT_RUN** (правка минимальная: два форматтера UTC → `.current` + два теста; при следующем прогоне включить в объём).
- Ручная фаза §§6.1–6.5: **выполнена** пользователем 2026-12-19 (отчёт и копия журнала — §7.0 №3–№4, таблица §7.2, итоги §7.3 `stages/stage-13.md`): доставка во всех состояниях совпадает с плановым временем; нажатие из всех состояний открывает журнал автоматически; отказ через настройки подтверждён; лишних расходов нет. Первая установка 1.0 (8) дала SIGKILL (окружение/подпись, решено переустановкой); Apple Watch — наблюдение вне объёма (§7.0 №2).

### Следующий шаг
1. Пользователь: закоммитить изменения этапа 13 (включая заполненный §7 `stages/stage-13.md`; не индексировать `xcuserstate`/`.DS_Store`).
2. **Отдельной сессией** заполнить протокол POC-10: строка 54 матрицы раздела 4 и раздел 6 `docs/POC.md` по данным §7.3 `stages/stage-13.md` (прецедент 12Г); согласовать результат с пользователем; после согласования этап 13 → `completed`.
3. Затем — этап 14 (WidgetKit): только по явной команде пользователя, с отдельным планированием через stage-planner.
4. Открытых блокеров нет. Напоминание: профиль подписи истекает **2026-12-25T10:38:29Z**; при задержке свыше ~5 дней и отказе запуска — риск сценария этапа 23.
