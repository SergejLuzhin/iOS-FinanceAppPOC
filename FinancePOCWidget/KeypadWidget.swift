import Foundation
import SwiftUI
import WidgetKit

struct KeypadWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKind.keypad, provider: KeypadProvider()) { entry in
            KeypadView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Быстрый расход")
        .description("Наберите сумму в рублях и подтвердите расход.")
        .supportedFamilies([.systemLarge])
    }
}

private struct KeypadEntry: TimelineEntry {
    let date = Date()
    let draft: KeypadDraft?
    let status: String
}

private struct KeypadProvider: TimelineProvider {
    func placeholder(in context: Context) -> KeypadEntry {
        KeypadEntry(draft: KeypadDraft(), status: "Быстрый расход")
    }

    func getSnapshot(in context: Context, completion: @escaping (KeypadEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : makeEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<KeypadEntry>) -> Void) {
        completion(Timeline(entries: [makeEntry()], policy: .never))
    }

    private func makeEntry() -> KeypadEntry {
        let trace = KeypadTrace(.provider)
        let container = WidgetSharedStorage.containerURL()
        let state = WidgetSnapshotStore(containerURL: container).loadSnapshot()
        let status: String
        if case .snapshot(let snapshot) = state {
            status = "Баланс \(WidgetText.balanceText(fromMinor: snapshot.balanceMinor)) · №\(snapshot.changeNumber)"
        } else {
            status = WidgetText.bodyText(snapshotState: state).components(separatedBy: "\n")[0]
        }
        do {
            let draft = try KeypadDraftStore(containerURL: container).read()
            trace.finish("прочитано \(draft.marker)")
            guard draft.phase != nil else {
                return KeypadEntry(draft: nil, status: "Для обновления откройте FinancePOC")
            }
            return KeypadEntry(draft: draft, status: status)
        } catch CocoaError.fileReadNoSuchFile {
            trace.finish("нет черновика")
            return KeypadEntry(draft: nil, status: "Для начала откройте FinancePOC")
        } catch {
            trace.fail(error)
            return KeypadEntry(draft: nil, status: "Не удалось прочитать черновик")
        }
    }
}

private struct KeypadView: View {
    let entry: KeypadEntry
    private let rows = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], [",", "0", "delete"]]
    private static let buildLabel =
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"

    var body: some View {
        VStack(spacing: 5) {
            Text(entry.status)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let draft = entry.draft {
                Text("\(draft.text.isEmpty ? "0" : draft.text) ₽")
                    .font(.system(size: 32, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text("\(Self.buildLabel) · r\(draft.revision) · \(draft.message.isEmpty ? "Введите сумму расхода" : draft.message)")
                    .font(.footnote)
                ForEach(rows, id: \.self) { row in
                    HStack(spacing: 6) {
                        ForEach(row, id: \.self) { key in
                            Button(intent: KeypadEditIntent(key: key, draft: draft)) {
                                Group {
                                    if key == "delete" {
                                        Image(systemName: "delete.left")
                                            .accessibilityLabel("Удалить последний символ")
                                    } else {
                                        Text(key)
                                            .accessibilityLabel(key == "," ? "Запятая" : key)
                                    }
                                }
                                .font(.title3.weight(.medium))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .background(.secondary.opacity(0.13), in: RoundedRectangle(cornerRadius: 10))
                            }
                            .buttonStyle(.plain)
                            .disabled(draft.phase != .editing)
                        }
                    }
                }
                HStack(spacing: 6) {
                    Button(intent: KeypadEditIntent(key: "cancel", draft: draft)) {
                        Text("Отмена").frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(draft.phase != .editing)
                    Button(intent: KeypadIntent(key: "save", draft: draft)) {
                        Text(draft.phase == .pending ? "Проверить сохранение" : "Сохранить")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .font(.headline)
            }
        }
        .lineLimit(entry.draft == nil ? 3 : 1)
        .minimumScaleFactor(0.65)
    }
}
