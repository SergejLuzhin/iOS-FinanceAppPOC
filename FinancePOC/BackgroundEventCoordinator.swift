import Foundation

@MainActor
final class BackgroundEventCoordinator {
    private let persisting: any AppStatePersisting
    private let diagnostics: any DiagnosticLogPersisting
    private let submit: (Date) throws -> Void
    private let cancel: () -> Void
    private let publish: (AppStateSnapshot) -> Void
    private let foregroundSource: DiagnosticLaunchSource

    init(
        persisting: any AppStatePersisting,
        diagnostics: any DiagnosticLogPersisting,
        submit: @escaping (Date) throws -> Void,
        cancel: @escaping () -> Void,
        publish: @escaping (AppStateSnapshot) -> Void
    ) {
        self.persisting = persisting
        self.diagnostics = diagnostics
        self.submit = submit
        self.cancel = cancel
        self.publish = publish
        self.foregroundSource = DiagnosticLaunchSourceDetector.detect()
    }

    func schedule(id: UUID, now: Date) throws -> AppStateSnapshot {
        do {
            return try MissedEventProcessor.run(
                .scheduleNext(id: id),
                now: now,
                persisting: persisting
            ) { committed in
                guard let event = committed.testEvent, event.id == id else { return }
                let deadlineText = "срок \(testEventDateText(from: event.dueAt))"
                appendDiagnostic(
                    event: TestEventDiagnostic.scheduled,
                    experimentId: id.uuidString,
                    source: foregroundSource,
                    availability: "событие запланировано",
                    resultText: "\(deadlineText), источник назначение"
                )
                do {
                    try submit(event.dueAt)
                    appendDiagnostic(
                        event: TestEventDiagnostic.requestSubmitted,
                        experimentId: id.uuidString,
                        source: foregroundSource,
                        availability: "запрос отправлен",
                        resultText: "\(deadlineText), источник назначение"
                    )
                } catch {
                    appendDiagnostic(
                        event: TestEventDiagnostic.requestFailed,
                        experimentId: id.uuidString,
                        source: foregroundSource,
                        availability: "запрос не отправлен",
                        resultText: "\(deadlineText), источник назначение, ошибка \(error)"
                    )
                }
            }
        } catch {
            appendDiagnostic(
                event: TestEventDiagnostic.failed,
                experimentId: nil,
                source: foregroundSource,
                availability: "назначение не выполнено",
                resultText: "источник назначение: \(error)"
            )
            throw error
        }
    }

    func checkForeground(now: Date, sourceText: String) throws -> AppStateSnapshot {
        do {
            var didCommit = false
            let snapshot = try MissedEventProcessor.run(
                .check,
                now: now,
                persisting: persisting
            ) { committed in
                didCommit = true
                guard let event = committed.testEvent else { return }
                appendDiagnostic(
                    event: TestEventDiagnostic.processed,
                    experimentId: event.id.uuidString,
                    source: foregroundSource,
                    availability: "событие обработано",
                    resultText: "срок \(testEventDateText(from: event.dueAt)), сумма \(testEventAmountText(fromMinor: event.amountMinor)), источник \(sourceText), обработка \(testEventDateText(from: event.processedAt ?? Date()))"
                )
                publish(committed)
                cancel()
            }
            if !didCommit, let event = snapshot.testEvent {
                appendDiagnostic(
                    event: TestEventDiagnostic.foregroundCheck,
                    experimentId: event.id.uuidString,
                    source: foregroundSource,
                    availability: "проверка выполнена",
                    resultText: "срок \(testEventDateText(from: event.dueAt)), источник \(sourceText)"
                )
            }
            return snapshot
        } catch {
            appendDiagnostic(
                event: TestEventDiagnostic.failed,
                experimentId: nil,
                source: foregroundSource,
                availability: "проверка не выполнена",
                resultText: "источник \(sourceText): \(error)"
            )
            throw error
        }
    }

    func startBackground(runID: UUID, complete: @escaping (Bool) -> Void) -> BackgroundEventRun {
        appendTestEventDiagnostic(
            TestEventDiagnostic.taskStarted,
            experimentId: nil,
            source: .unknown,
            availability: "задача начата",
            resultText: "источник фон, run \(runID)",
            persisting: diagnostics
        )
        return BackgroundEventRun(
            runID: runID,
            persisting: persisting,
            diagnostics: diagnostics,
            publish: publish,
            complete: complete
        )
    }

    private func appendDiagnostic(
        event: String,
        experimentId: String?,
        source: DiagnosticLaunchSource,
        availability: String?,
        resultText: String?
    ) {
        appendTestEventDiagnostic(
            event,
            experimentId: experimentId,
            source: source,
            availability: availability,
            resultText: resultText,
            persisting: diagnostics
        )
    }
}

@MainActor
final class BackgroundEventRun {
    private let runID: UUID
    private let persisting: any AppStatePersisting
    private let diagnostics: any DiagnosticLogPersisting
    private let publish: (AppStateSnapshot) -> Void
    private var complete: ((Bool) -> Void)?
    private var isFinished = false

    fileprivate init(
        runID: UUID,
        persisting: any AppStatePersisting,
        diagnostics: any DiagnosticLogPersisting,
        publish: @escaping (AppStateSnapshot) -> Void,
        complete: @escaping (Bool) -> Void
    ) {
        self.runID = runID
        self.persisting = persisting
        self.diagnostics = diagnostics
        self.publish = publish
        self.complete = complete
    }

    func perform(now: Date) {
        guard !isFinished else { return }
        do {
            var didCommit = false
            let snapshot = try MissedEventProcessor.run(
                .check,
                now: now,
                persisting: persisting
            ) { committed in
                didCommit = true
                guard let event = committed.testEvent else { return }
                appendTestEventDiagnostic(
                    TestEventDiagnostic.processed,
                    experimentId: event.id.uuidString,
                    source: .unknown,
                    availability: "событие обработано",
                    resultText: "срок \(testEventDateText(from: event.dueAt)), сумма \(testEventAmountText(fromMinor: event.amountMinor)), источник фон, обработка \(testEventDateText(from: event.processedAt ?? Date())), run \(self.runID)",
                    persisting: self.diagnostics
                )
                self.publish(committed)
            }
            let outcome = didCommit ? "processed" : "unchanged"
            appendTestEventDiagnostic(
                TestEventDiagnostic.taskFinished,
                experimentId: snapshot.testEvent?.id.uuidString,
                source: .unknown,
                availability: "задача завершена",
                resultText: "run \(runID), \(outcome), источник фон",
                persisting: diagnostics
            )
            finish(success: true)
        } catch {
            appendTestEventDiagnostic(
                TestEventDiagnostic.failed,
                experimentId: nil,
                source: .unknown,
                availability: "обработка не выполнена",
                resultText: "источник фон: \(error), run \(runID)",
                persisting: diagnostics
            )
            appendTestEventDiagnostic(
                TestEventDiagnostic.taskFinished,
                experimentId: nil,
                source: .unknown,
                availability: "задача завершена",
                resultText: "run \(runID), failed, источник фон",
                persisting: diagnostics
            )
            finish(success: false)
        }
    }

    func expire() {
        guard !isFinished else { return }
        appendTestEventDiagnostic(
            TestEventDiagnostic.taskFinished,
            experimentId: nil,
            source: .unknown,
            availability: "задача завершена",
            resultText: "run \(runID), expired, источник фон",
            persisting: diagnostics
        )
        finish(success: false)
    }

    private func finish(success: Bool) {
        isFinished = true
        let complete = self.complete
        self.complete = nil
        complete?(success)
    }
}

fileprivate func appendTestEventDiagnostic(
    _ event: String,
    experimentId: String?,
    source: DiagnosticLaunchSource,
    availability: String?,
    resultText: String?,
    persisting: any DiagnosticLogPersisting
) {
    _ = DiagnosticEntryAppender.append(
        event: event,
        experimentId: experimentId,
        source: source,
        availability: availability,
        resultText: resultText,
        persisting: persisting
    )
}

fileprivate let testEventDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "ru_RU")
    formatter.dateFormat = "dd.MM.yyyy HH:mm:ss"
    return formatter
}()

fileprivate let testEventAmountFormatter: NumberFormatter = {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "ru_RU")
    formatter.numberStyle = .decimal
    formatter.minimumFractionDigits = 2
    formatter.maximumFractionDigits = 2
    return formatter
}()

fileprivate func testEventDateText(from date: Date) -> String {
    testEventDateFormatter.string(from: date)
}

fileprivate func testEventAmountText(fromMinor minor: Int) -> String {
    let rubles = Decimal(minor) / 100
    let amount = testEventAmountFormatter.string(from: NSDecimalNumber(decimal: rubles)) ?? "\(minor)"
    return "\(amount) ₽"
}