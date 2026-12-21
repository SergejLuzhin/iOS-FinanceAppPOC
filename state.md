# FinancePOC — checkpoint 2026-12-21

Этап 17 и 17Б — `in_progress`. Пользователь согласовал перенос основного хранилища расходов в App Group в два шага. Блокер согласования снят. 17Б.1 и 17Б.2 — `pending`. Реализация не начата, база остаётся в приложении.

17Б: `FinancePOC.xcodeproj/project.xcproj`, `FinancePOC/{ContentView,DiagnosticLogView,KeypadHandler,SaveQuickExpenseIntent,WidgetSnapshotPublisher}.swift`, `FinancePOCWidget/{FinancePOCWidgetBundle,KeypadDraft,KeypadEditIntent,KeypadIntent,KeypadTrace,KeypadWidget,WidgetKind,WidgetText}.swift`, `FinancePOCTests/{KeypadTests,WidgetSnapshotPublisherTests}.swift`, `stages/stage-17.md`, `plan.md`, `state.md`. Исходные изменения 17А и `UserInterfaceState.xcuserstate` сохранены.

- 1.0 (16), iPhone — FAIL: одиночная «8» из фона, мигает «0 ₽», новых событий нет. Причина не установлена.
- 1.0 (17) — PASS: `git diff --check`, сборки iOS и симулятора, подписи, App Group, метаданные, анализ, 223/223 теста и запуск на симуляторе iPhone 18 Pro с iOS 27.3. Независимо подтверждены исправления инициализации базы при `pending` и журнала при неоднозначной записи.
- `stage-tester`: BLOCKED по ручной части. iPhone, 1.0 (17): ввод «8» PASS, `467DFA69` r1 → r2. Сохранение 8 ₽ FAIL по наблюдению пользователя. Нет отметок `save` и новых событий приложения. В новом сеансе `5134F776` экран и последнее чтение провайдера — r2, но `delete` записал r4. Причина не установлена. Матрица 850 ₽ и 12,50 ₽ и согласование POC-06 — NOT_RUN.

Сейчас изменены только `plan.md`, `stages/stage-17.md`, `state.md`. Проверки новой архитектуры — NOT_RUN. Следующий вызов — только 17Б.1: подробный план, внешняя копия до обновления, безопасная миграция и проверка приложения и прежнего Back Tap. Прямую запись из расширения не подключать до успешной приёмки 17Б.1 на iPhone и отдельного вызова 17Б.2.
