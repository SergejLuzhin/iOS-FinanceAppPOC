import SwiftUI
import UIKit

struct DiagnosticLogView: View {
    let entries: [DiagnosticEntry]
    let loadFailed: Bool
    @State private var selectedIDs: Set<UUID> = []
    @State private var isCopyConfirmed = false
    @State private var keypadTrace = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if entries.isEmpty && !loadFailed && keypadTrace.isEmpty {
                    ContentUnavailableView("Журнал пуст", systemImage: "doc.text")
                } else {
                    List(selection: $selectedIDs) {
                        if !keypadTrace.isEmpty {
                            Section("Клавиатура · последние отметки") {
                                Text(keypadTrace)
                                    .font(.caption.monospaced())
                                    .textSelection(.enabled)
                            }
                        }
                        if loadFailed {
                            Text("Журнал повреждён, показаны новые записи")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                        ForEach(entries) { entry in
                            Text(DiagnosticTextFormatter.entryLine(from: entry))
                                .font(.caption)
                                .monospaced()
                                .textSelection(.enabled)
                        }
                    }
                }
            }
            .navigationTitle("Журнал испытаний")
            .onAppear {
                keypadTrace = KeypadTrace.latest(in: WidgetSharedStorage.containerURL())
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Menu("Копировать") {
                        Button("Копировать отметки клавиатуры") {
                            UIPasteboard.general.string = keypadTrace
                            isCopyConfirmed = true
                        }
                        .disabled(keypadTrace.isEmpty)
                        Button("Копировать выбранные") {
                            copySelected()
                        }
                        .disabled(selectedIDs.isEmpty)
                        Button("Копировать все") {
                            copyAll()
                        }
                        .disabled(entries.isEmpty)
                    }
                }
            }
            .alert("Скопировано в буфер обмена", isPresented: $isCopyConfirmed) {
                Button("OK", role: .cancel) {}
            }
        }
    }

    private func copySelected() {
        let selected = entries.filter { selectedIDs.contains($0.id) }
        UIPasteboard.general.string = DiagnosticTextFormatter.copiedText(for: selected)
        isCopyConfirmed = true
    }

    private func copyAll() {
        UIPasteboard.general.string = DiagnosticTextFormatter.copiedText(for: entries)
        isCopyConfirmed = true
    }
}
