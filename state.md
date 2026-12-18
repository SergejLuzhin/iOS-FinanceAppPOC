# FinancePOC — checkpoint

## Текущий этап: 05 — Локальное сохранение · `completed` (2026-12-18). Следующий: 06 — Журнал испытаний (pending)

Дата: 2026-12-18. Ветка `develop` (коммитов агент не делал; коммит этапа 05 выполняет пользователь).

### Результат этапа 05 · `completed`
- Хранилище: `FinancePOC/AppStateStore.swift` — `AppStateSnapshot` (JSON, `version: 1`, `controlLabel`, `initialBalanceMinor`, `expenses`; ISO8601-даты), `AppStateLoadResult` (`.empty` / `.snapshot` / `.failedRead`), протокол `AppStatePersisting`, `FileAppStateStore` (`app-state.json` в Documents, атомарная запись через tmp-файл + `replaceItemAt`/`moveItem`, `loadSnapshot` ничего не пишет; отсутствующий каталог → `.failedRead`; неизвестная версия → `.failedRead`, не seeding).
- Модель (аддитивно): `Expense` + `Codable`; `ExpenseStore` + `controlLabel` (UUID по умолчанию), `init(snapshot:)`, `appStateSnapshot()` — контракты этапа 04 сохранены значениями по умолчанию.
- UI `ContentView`: загрузка в `.task`; `.empty` → seeding + сохранение; `.failedRead` → экран «Ошибка загрузки» без создания store и без перезаписи файла; секция «Контрольная метка» (полный UUID); в строках расходов полный `expense.id.uuidString`; после «Сохранить» — персистентность, при ошибке записи алерт (расход остаётся в памяти — принятое ограничение PoC).
- Тесты: 15 новых (11 `AppStateStoreTests` + 4 в `ExpenseStoreTests`), изоляция — свежий временный каталог на тест. Всего 35 тестов Swift Testing.
- Детальный план: `stages/stage-05.md` (stage-planner, STATUS: READY).

### Затронутые файлы
- Новые: `FinancePOC/AppStateStore.swift`, `FinancePOCTests/AppStateStoreTests.swift`, `stages/stage-05.md`.
- Изменены: `FinancePOC/Expense.swift`, `FinancePOC/ExpenseStore.swift`, `FinancePOC/ContentView.swift`, `FinancePOCTests/ExpenseStoreTests.swift`, `plan.md` (статус 05 → `completed`), `state.md`.
- Не менялись: `project.xcproj` (папки — каталоговые ссылки), `MyApp.swift`, `AmountParsing.swift`. Артефакты `.DS_Store`/`xcuserstate` не тронуты.

### Проверки
- Сборка `xcodebuild build -destination 'generic/platform=iOS' -allowProvisioningUpdates`: **PASS** (BUILD SUCCEEDED, 0 warnings компилятора Swift).
- Тесты `xcodebuild test -destination 'platform=iOS Simulator,name=iPhone 18 Pro'`: **PASS** — 35/35 (20 прежних без правок + 15 новых), подтверждено исполнителем и тестировщиком.
- `git diff --check`: **PASS**.
- Независимая проверка stage-tester: цикл 1 **FAIL** (1 minor: не обновлён `state.md` на старте этапа — исправлено) → цикл 2 **PASS** — дефектов нет, критерии подтверждены, визуальная проверка в симуляторе PASS (метка стабильна после перезапуска; негатив: битый файл → экран ошибки, байты не изменены).
- Ручная проверка на физическом iPhone (кейсы 2–6 `stages/stage-05.md`, шаг 6): **PASS** — подтверждения пользователя 2026-12-18 (интерактивно: первый запуск с меткой; 850 → 9 150,00 ₽; 12,50 → 9 137,50 ₽, две записи; после полного закрытия и перезапуска с иконки — те же два ID, та же метка, баланс 9 137,50 ₽). Критерий приёмки выполнен.
- Интерактивный сценарий ошибки записи (алерт) на устройстве: **NOT_RUN** (не блокирует: покрыт кодом, полноценная обработка — этапы 08/23).

### Ключевые решения
- Хранилище — JSON-файл в Documents (не UserDefaults): переживает обновление сборки (подготовка POC-02), содержимое сверяемо, совместимо с этапами 07–09.
- Формат снимка версионируемый (`version: 1`); неизвестная версия — ошибка чтения без перезаписи (обработка версий — этап 08).
- ISO8601 уссекает субсекунды `createdAt` (принято планом 4.2; на критерии ID/метка/баланс не влияет; при желании — смена на `deferredToDate` одной строкой).
- Метка создаётся один раз при первом запуске и показывается целиком; ID записей — полные UUID для сверки POC-02.
- Деньги по-прежнему целые копейки `Int`; деление на 100 только в форматировании.

### Открытые вопросы
- Перед коммитом этапа 05 пользователь делает коммит (агент коммиты не выполняет). Артефакты `.DS_Store`/`xcuserstate` — на решение пользователя.
- Ограничение PoC: при ошибке записи на диск расход остаётся только в памяти (персистентный retry — этапы 08/23).

### Следующий шаг
Этап 06 «Журнал испытаний» (`pending`): диагностическая секция (время, ID опыта, источник запуска, событие, результат/ошибка) отдельно от расходов, сохранение журнала между запусками, копирование строк для протокола. Перед реализацией — `stages/stage-06.md` через stage-planner. Пользователь сначала коммитит этап 05.
