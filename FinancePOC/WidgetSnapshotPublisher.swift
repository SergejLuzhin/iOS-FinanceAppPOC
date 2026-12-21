import Foundation
import WidgetKit

protocol WidgetTimelineReloading {
    func reloadTimelines(ofKind kind: String)
}

struct WidgetCenterTimelineReloader: WidgetTimelineReloading {
    func reloadTimelines(ofKind kind: String) {
        WidgetCenter.shared.reloadTimelines(ofKind: kind)
    }
}

struct WidgetSnapshotPublisher {
    let snapshotStore: WidgetSnapshotStore
    let timelineReloading: WidgetTimelineReloading

    @discardableResult
    func publish(
        balanceMinor: Int,
        sourceText: String,
        log: (String, String?, String?) -> Void
    ) throws -> WidgetSnapshot {
        let snapshot: WidgetSnapshot
        do {
            snapshot = try snapshotStore.writeCurrentState(balanceMinor: balanceMinor)
        } catch {
            log(
                DiagnosticEvent.saveFailed,
                "снимок не записан",
                "источник \(sourceText): \(error)"
            )
            throw error
        }
        log(
            DiagnosticEvent.widgetSnapshotSaved,
            "снимок записан",
            "метка \(snapshot.label), изменение \(snapshot.changeNumber), источник \(sourceText)"
        )
        timelineReloading.reloadTimelines(ofKind: WidgetKind.test)
        timelineReloading.reloadTimelines(ofKind: WidgetKind.keypad)
        log(
            DiagnosticEvent.widgetTimelineReloadRequested,
            "запрошено обновление виджета",
            "запрошен reload timelines kind \(WidgetKind.test), \(WidgetKind.keypad)"
        )
        return snapshot
    }
}
