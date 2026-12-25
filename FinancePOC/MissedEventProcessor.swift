import Foundation

@MainActor
enum MissedEventProcessor {
    enum Action {
        case schedule
        case check
        case scheduleNext(id: UUID)
    }

    private static let eventID = UUID(uuidString: "00000000-0000-4000-8000-000000000021")!
    private static let eventAmountMinor = 1234
    private static let deadlineInterval: TimeInterval = 180

    static func run(
        _ action: Action,
        now: Date,
        persisting: any AppStatePersisting,
        onCommit: (AppStateSnapshot) -> Void
    ) throws -> AppStateSnapshot {
        let stamp = Date(timeIntervalSince1970: floor(now.timeIntervalSince1970))
        let outcome = try persisting.withLock {
            switch persisting.loadSnapshot() {
            case .empty:
                throw AppStateStoreError.unavailableState
            case .failedRead(let error):
                throw error
            case .snapshot(let current):
                guard current.hasConsistentTestEvent else {
                    throw AppStateStoreError.invalidData
                }
                switch action {
                case .schedule:
                    return try schedule(current, stamp: stamp, persisting: persisting)
                case .scheduleNext(let id):
                    return try scheduleNext(current, id: id, stamp: stamp, persisting: persisting)
                case .check:
                    return try check(current, stamp: stamp, now: now, persisting: persisting)
                }
            }
        }
        if outcome.didChange {
            onCommit(outcome.snapshot)
        }
        return outcome.snapshot
    }

    private static func schedule(
        _ current: AppStateSnapshot,
        stamp: Date,
        persisting: any AppStatePersisting
    ) throws -> (snapshot: AppStateSnapshot, didChange: Bool) {
        guard current.testEvent == nil else {
            return (current, false)
        }
        guard !current.expenses.contains(where: { $0.id == eventID }) else {
            throw AppStateStoreError.invalidData
        }
        var updated = current
        updated.testEvent = TestExpenseEvent(
            id: eventID,
            dueAt: stamp.addingTimeInterval(deadlineInterval),
            amountMinor: eventAmountMinor,
            processedAt: nil
        )
        try persisting.saveSnapshot(updated)
        return (updated, true)
    }

    private static func scheduleNext(
        _ current: AppStateSnapshot,
        id: UUID,
        stamp: Date,
        persisting: any AppStatePersisting
    ) throws -> (snapshot: AppStateSnapshot, didChange: Bool) {
        if let event = current.testEvent, event.processedAt == nil {
            return (current, false)
        }
        guard !current.expenses.contains(where: { $0.id == id }) else {
            throw AppStateStoreError.invalidData
        }
        var updated = current
        updated.testEvent = TestExpenseEvent(
            id: id,
            dueAt: stamp.addingTimeInterval(deadlineInterval),
            amountMinor: eventAmountMinor,
            processedAt: nil
        )
        try persisting.saveSnapshot(updated)
        return (updated, true)
    }

    private static func check(
        _ current: AppStateSnapshot,
        stamp: Date,
        now: Date,
        persisting: any AppStatePersisting
    ) throws -> (snapshot: AppStateSnapshot, didChange: Bool) {
        guard let event = current.testEvent,
              event.processedAt == nil,
              now >= event.dueAt else {
            return (current, false)
        }
        var total = event.amountMinor
        for item in current.expenses {
            let (next, overflow) = total.addingReportingOverflow(item.amountMinor)
            guard !overflow, item.amountMinor > 0 else {
                throw AppStateStoreError.invalidData
            }
            total = next
        }
        let (balance, overflow) = current.initialBalanceMinor.subtractingReportingOverflow(total)
        guard !overflow, balance != Int.min else {
            throw AppStateStoreError.invalidData
        }
        var updated = current
        updated.expenses.append(
            Expense(id: event.id, amountMinor: event.amountMinor, createdAt: event.dueAt)
        )
        updated.testEvent?.processedAt = stamp
        try persisting.saveSnapshot(updated)
        return (updated, true)
    }
}
