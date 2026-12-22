# Невозможность запуска субагента `ios-ui-tester` — описание проблемы для устранения

Файл составлен 2026-12-22 координатором этапа (сессия `ses_d6288bc63ffexsbdv7QkJZBAqR`) для передачи другому агенту. Проект: `/Users/sergeyluzhin/Documents/Xcode/Projects/FinancePOC` (iOS, Swift/SwiftUI, Xcode). Документ — диагностика окружения OpenCode; исходники проекта не менялись.

## 1. Сводка

Субагент `ios-ui-tester` (UI-проверки в симуляторе, определение `.opencode/agents/ios-ui-tester.md`) не может быть запущен ни из одного доступного контекста:

1. **Из основной сессии** (primary-агент `stage-executor`): два вызова 2026-12-22 (подготовка dry-run перед этапом 18) отклонены `Permission denied: subagent`.
2. **Из вложенного контекста** (`stage-tester`, глубина 1): вызовы в прогонах 2 и 3 проверки этапа 18 отклонены `Subagent depth limit reached (1)` — при этом разрешения самого `stage-tester` явно допускают запуск `ios-ui-tester`.

Следствие: обязательная UI-проверка (п.3 определения `.opencode/agents/stage-tester.md`) не выполнялась → прогон 3 `stage-tester` дал вердикт `BLOCKED` при всех выполненных критериях приёмки. Этап 18 закрыт как `completed` явным решением владельца (2026-12-22) с документированным исключением; после починки среды возможна повторная проверка отдельным прогоном.

## 2. Окружение

- OpenCode **v2.5.1** (`opencode --version`); сервис запущен: `opencode service status` → `http://127.0.0.1:49374`.
- macOS (darwin). Проект: `/Users/sergeyluzhin/Documents/Xcode/Projects/FinancePOC`.
- Файлы агентов `.opencode/agents/` (все существуют, frontmatter валиден):
  - `ios-ui-tester.md` — `mode: subagent`, 16561 байт, изменён 22 дек. 12:59; без полей `model`/`hidden`/`disabled`/`name` (без `model` наследует модель родительской сессии);
  - `stage-executor.md` — `mode: primary`, 6063 байта, 18 дек. 15:09 (primary-агент основной сессии);
  - `stage-tester.md` — `mode: subagent`, 6250 байт, 22 дек. 13:06;
  - `stage-planner.md` — `mode: subagent`, 3700 байт, 18 дек. 15:09.
- Реестр субагентов основной сессии (что видит `subagent`-инструмент primary-агента): только `stage-planner` и `stage-tester`. `ios-ui-tester` в него не попал; `stage-executor` не входит по природе (`mode: primary`).
- Конфигурация:
  - проектная `.opencode/opencode.jsonc` — только `policies` (deny-правила для git-команд); ключей `agents` и `experimental` нет;
  - глобальная `~/.config/opencode/opencode.json` — `plugins` (`opencode-models-discovery@2.4.2`), `providers` (`home-server`, модель `qwen4-35b-a3b-ud-q4_k_m`), `mcp.servers` (`browse`, `mobilebuild`, `xcode`); ключей `agents` и `experimental` нет;
  - `rg 'experimental|subagent'` по всему `~/.config/opencode/` (включая резервные копии `*.bak*`, `*.before-*`) — **ноль совпадений**: `experimental.subagent_depth` нигде не задан;
  - системный каталог `/Library/Application Support/opencode/` отсутствует;
  - `~/.config/opencode/service.json` содержит пароль сервиса (SENSITIVE — в передаваемые материалы не копировать).
- Симулятор для UI-проверок: iPhone 18 Pro, iOS 27.3, UDID `F926E9F1-8177-4C9D-A39D-59B9D963B7F1` (boot); MCP-серверы `mobilebuild`/`xcode` работоспособны (dry-run исполнителя через них прошёл — проблема только в запуске самого субагента).

## 3. Логи ошибок (дословно)

### 3.1 Запуск из основной сессии (`stage-executor` → `ios-ui-tester`)

2026-12-22, два вызова `subagent`-инструмента с агентом `ios-ui-tester` (подготовка dry-run E1 перед ручной фазой этапа 18):

```text
Permission denied: subagent
```

### 3.2 Вложенный запуск (`stage-tester` → `ios-ui-tester`), прогоны 2 и 3

`stage-tester` (вложенный субагент, глубина 1) при каждом прогоне пытался вызвать `ios-ui-tester` по п.3 своего определения. Дословный ответ среды (прогон 3, сессия `ses_d610fdeeeffepK715xaDJbkOto`):

```json
{"error":{"type":"tool.execution","message":"Subagent depth limit reached (1). Increase \"experimental.subagent_depth\" to allow nested subagents."}}
```

Разрешения `stage-tester` (`.opencode/agents/stage-tester.md`, frontmatter `permissions`) при этом явно допускают запуск:

```yaml
- action: subagent
  resource: "*"
  effect: deny
- action: subagent
  resource: ios-ui-tester
  effect: allow
```

То есть отказ вызван **не** agent-level permissions (allow-правило присутствует), а лимитом глубины вложенных субагентов.

### 3.3 Серверные логи

`~/.local/share/opencode/log/opencode.log` (3,7 МБ, состояние на 22 дек. 21:39): прямых записей об этих отказах не найдено поиском по `ios-ui|subagent|depth|denied|permission` (только INFO-опросы `/api/session/<id>/permission`, не связанные с ошибкой). Ошибки получены в ответах инструментов. Для детальной диагностики: воспроизвести один раз с `OPENCODE_LOG_LEVEL=DEBUG` и смотреть `role=server` (см. https://opencode.ai/docs/troubleshooting).

## 4. Причина (установленные факты)

**Факт 1 — основная сессия.** У primary-агента `stage-executor` (`mode: primary`) в `permissions` упорядоченный список: `subagent "*" deny` → `subagent stage-planner allow` → `subagent stage-tester allow`. **Allow-правила для `ios-ui-tester` нет.** По модели разрешений OpenCode V2 (https://opencode.ai/docs/agents, https://opencode.ai/docs/permissions): «The parent agent's `subagent` permissions control which agents it may launch», правила упорядоченные, побеждает последнее совпадение. Запуск `ios-ui-tester` родительским агентом совпадает только с `subagent "*" deny` → `Permission denied: subagent`. Permissions самого `ios-ui-tester.md` на это решение не влияют (они действуют внутри его дочерней сессии).

**Факт 2 — вложенный запуск.** Действующий лимит глубины субагентов в рантайме — **1** (дословно из ошибки: «Subagent depth limit reached (1)»), поэтому `stage-tester` (уже глубина 1) не может запустить собственного субагента, даже имея allow-правило. При этом:

- поле `experimental.subagent_depth` **не задано** ни в проектной, ни в глобальной, ни в системной конфигурации (см. §2);
- документация OpenCode V2 (https://opencode.ai/docs/config, раздел Experimental → Subagent depth) указывает: «`subagent_depth` sets how deeply subagents can start their own subagents. **Defaults to `2`**, so a subagent can start its own subagents, but those cannot start any more».

**Несостыковка, требующая расследования:** документированный default = 2, фактический лимит рантайма = 1. Возможные объяснения (гипотезы, не проверены): запущенный процесс сервиса стартовал до обновления/с другими default-значениями (конфиг и код применятся только после `opencode service restart`); фактический default v2.5.1 отличается от документации; значение 1 задаётся где-то вне проверенных конфигов (managed preferences/MDM — на этой машине не обнаружены). Явная установка поля в конфиг снимает неопределённость.

**Факт 3 — определение `ios-ui-tester.md` не является причиной:** файл валиден (`mode: subagent`, корректный frontmatter, нет `hidden`/`disabled`), аналогичен зарегистрированным `stage-planner`/`stage-tester`; каталог `.opencode/agents/` обнаруживается OpenCode (два агента из него зарегистрированы).

Итог: **две независимые причины** — (1) нет allow-правила `subagent: ios-ui-tester` у primary-агента `stage-executor`; (2) действующий лимит `subagent_depth = 1` блокирует вложенный запуск из `stage-tester` вопреки его allow-правилу.

## 5. Шаги воспроизведения

1. Сессия OpenCode в каталоге проекта с primary-агентом `stage-executor` (или любым primary с `subagent "*" deny` и узкими allow): вызвать `subagent`-инструмент с агентом `ios-ui-tester` и произвольной задачей → ожидается `Permission denied: subagent`.
2. Вызвать `stage-tester` с задачей, требующей п.3 его определения (UI-проверка через `ios-ui-tester`), например верификация любого этапа → `stage-tester` попытается запустить `ios-ui-tester` → ожидается `Subagent depth limit reached (1). Increase "experimental.subagent_depth" to allow nested subagents.`

## 6. Влияние на проект

- Этап 18 «Реальные задержки WidgetKit» (POC-15, часть 2 POC-05): обязательная UI-проверка — `NOT_RUN`; вердикт `stage-tester` (прогон 3) — `BLOCKED` при том, что все критерии приёмки §10 (`stages/stage-18.md`) — PASS, дефектов не найдено.
- Этап закрыт как `completed` явным решением владельца (2026-12-22, «Закрыть этап (completed)») — исключение уровня владельца для п.3 определения `stage-tester` на измерительном этапе без изменений кода. Задокументировано: `plan.md` (этап 18, абзац «Состояние 2026-12-22»), `state.md`, `stages/stage-18.md` §13.3/§14.4.
- UI-доказательства этапа собраны в обход `ios-ui-tester: скриншоты физического iPhone пользователя (`stages/stage-18.md` §14.1) и dry-run исполнителя на симуляторе (§7.0.1, через инструменты `mobilebuild` напрямую).
- После починки среды повторная проверка этапа 18 возможна отдельным прогоном (не обязательна).

## 7. Направления решения (задача для устраняющего агента)

### Вариант A — минимальная починка (два независимых изменения)

**A.1. Allow-правило для primary-агента.** В `.opencode/agents/stage-executor.md`, в блок `permissions` (после общего deny — по правилу «последнее совпадение побеждает»), добавить:

```yaml
  - action: subagent
    resource: ios-ui-tester
    effect: allow
```

**A.2. Лимит глубины.** Установить явно в конфиге (проектный `.opencode/opencode.jsonc` или глобальный `~/.config/opencode/opencode.json`):

```jsonc
{
  "$schema": "https://opencode.ai/config.json",
  "experimental": {
    "subagent_depth": 2
  }
}
```

Перед правкой сверить поле и форму с актуальной схемой https://opencode.ai/config.json и https://opencode.ai/docs/config (раздел Experimental → Subagent depth). Альтернатива/дополнение: `opencode service restart` (документация default = 2 может применяться только после рестарта сервиса; текущий процесс может быть стартован со старым значением). Конфигурация перечитывается автоматически при сохранении; для полной перезагрузки — `/reload` в сессии.

### Вариант B — изменение протокола (если лимит глубины 1 должен остаться)

UI-проверку запускает не `stage-tester` (вложенно), а primary-агент (глубина 0): требуется A.1 + правка п.3 и п.6 определения `.opencode/agents/stage-tester.md` (тестировщик не ждёт `ios-ui-tester`, а помечает UI-блок «делегировано primary») + правка координаторского протокола (`.opencode/agents/stage-executor.md`, команда `/execute-stage`).

### Проверка после изменений

1. Новая сессия (или `/reload`): `ios-ui-tester` появился в реестре субагентов primary-агента.
2. Тестовый запуск из primary: `ios-ui-tester` с простой задачей (пример: «собрать и запустить `FinancePOC.xcodeproj` (схема `FinancePOC`, bundle id `com.sergeyluzhinpersonalteam.FinancePOC`) на симуляторе iPhone 18 Pro / iOS 27.3, проверить главный экран (баланс, метка, номер сборки), отчитаться по формату STATUS») → дочерняя сессия стартует, отчёт возвращается.
3. Вложенный запуск (если применён A.2): `stage-tester` на любой задаче этапа → запуск `ios-ui-tester` без ошибки глубины.
4. Регресс: запуск `stage-planner`/`stage-tester` работает; git-deny policies (`.opencode/opencode.jsonc`, frontmatter агентов) остаются в силе.

### Критерии приёмки задачи

- (a) `ios-ui-tester` запускается из primary-агента и возвращает отчёт `STATUS: PASS|FAIL|BLOCKED` на тестовую задачу;
- (b) `stage-tester` может запустить `ios-ui-tester` в соответствии с п.3 своего определения (либо через `subagent_depth` ≥ 2, либо после изменения протокола по варианту B — согласовать с владельцем);
- (c) запуски `stage-planner`/`stage-tester` не сломаны; запреты git-команд действуют.

## 8. Диагностика (полезное устраняющему агенту)

- `opencode service status`; `opencode api get /api/info`; при подозрении на зависание — `opencode service restart` (не для применения конфигов — они перечитываются автоматически при сохранении).
- Лог сервера: `~/.local/share/opencode/log/opencode.log` (`role=server` — сессии, providers, plugins, permissions, tools); воспроизвести один раз с `OPENCODE_LOG_LEVEL=DEBUG`.
- Несостыковка default (док = 2, рантайм = 1): проверить, когда запущен процесс сервиса и какая версия кода активна; при рестарте — измерить лимит заново (п.5 шага 2).
- Не удалять и не править базу данных/регистрацию сервиса во время диагностики; `~/.config/opencode/service.json` содержит пароль (SENSITIVE) — не копировать в отчёты и логи; перед передачей материалов маскировать секреты.

## 9. Ссылки

- `.opencode/agents/ios-ui-tester.md` — определение агента (задача, окружение, формат отчёта).
- `.opencode/agents/stage-executor.md` — primary-агент; блок `permissions` (причина 1).
- `.opencode/agents/stage-tester.md` — п.3 (обязательная UI-проверка), блок `permissions` (allow для `ios-ui-tester` есть).
- `stages/stage-18.md` — §7.0.1 (dry-run исполнителя через `mobilebuild`), §13.3 (отчёты прогонов 1–3, UI-проверка NOT_RUN), §14.4 (закрытие этапа решением владельца).
- `plan.md` — этап 18, абзац «Состояние 2026-12-22» (открытый вопрос: починка среды).
- `state.md` — «Следующий шаг» (починка `ios-ui-tester`).
- Сессии: основная `ses_d6288bc63ffexsbdv7QkJZBAqR`; `stage-tester` прогоны: 1 — `ses_d614af359ffey0z1stVgY9huA8`, 2 — `ses_d611d9715ffe53nrp2pDlcNgq1`, 3 — `ses_d610fdeeeffepK715xaDJbkOto`.
- Документация OpenCode V2: https://opencode.ai/docs/agents (permissions субагентов, форматы файлов), https://opencode.ai/docs/config (Experimental → Subagent depth), https://opencode.ai/docs/permissions, https://opencode.ai/docs/troubleshooting, схема https://opencode.ai/config.json.