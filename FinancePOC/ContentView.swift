import SwiftUI
import Playgrounds

struct ContentView: View {
    @State private var isExpenseFormPresented = false
    @State private var store: ExpenseStore?
    @State private var loadErrorText: String?
    @State private var saveErrorText: String?
    private let persisting: any AppStatePersisting = FileAppStateStore(
        directoryURL: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
    )

    private static let rubleFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 2
        formatter.maximumFractionDigits = 2
        return formatter
    }()

    private func amountText(fromMinor minor: Int) -> String {
        let rubles = Decimal(minor) / 100
        let amount = Self.rubleFormatter.string(from: NSDecimalNumber(decimal: rubles)) ?? "\(minor)"
        return "\(amount) ₽"
    }

    private func balanceText(fromMinor minor: Int) -> String {
        amountText(fromMinor: minor)
    }

    private func loadState() {
        switch persisting.loadSnapshot() {
        case .empty:
            let fresh = ExpenseStore()
            do {
                try persisting.saveSnapshot(fresh.appStateSnapshot())
                store = fresh
            } catch {
                loadErrorText = "Не удалось сохранить данные"
            }
        case .snapshot(let snapshot):
            store = ExpenseStore(snapshot: snapshot)
        case .failedRead:
            loadErrorText = "Не удалось прочитать сохранённые данные"
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let loadErrorText {
                    ContentUnavailableView(
                        "Ошибка загрузки",
                        systemImage: "exclamationmark.triangle",
                        description: Text(loadErrorText)
                    )
                } else if let store {
                    mainScreen(store: store)
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Расходы")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        isExpenseFormPresented = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .disabled(store == nil)
                }
            }
            .sheet(isPresented: $isExpenseFormPresented) {
                if let store {
                    AddExpenseSheetView(
                        store: Binding(get: { store }, set: { self.store = $0 }),
                        persisting: persisting,
                        onSaveError: { saveErrorText = $0 }
                    )
                }
            }
            .alert(
                "Не удалось сохранить данные",
                isPresented: .init(
                    get: { saveErrorText != nil },
                    set: { if !$0 { saveErrorText = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Расход добавлен в память, но не сохранён на диск. При перезапуске он будет потерян.")
            }
        }
        .task {
            loadState()
        }
    }

    @ViewBuilder
    private func mainScreen(store: ExpenseStore) -> some View {
        VStack(spacing: 20) {
            Text("Демо")
                .font(.caption)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.secondary.opacity(0.2)))

            VStack(spacing: 4) {
                Text("Баланс")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(balanceText(fromMinor: store.balanceMinor))
                    .font(.largeTitle.bold())

                Text("Контрольная метка")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.top, 8)
                Text(store.controlLabel)
                    .font(.caption2)
                    .monospaced()
                    .multilineTextAlignment(.center)
                    .textSelection(.enabled)
            }

            if store.expenses.isEmpty {
                ContentUnavailableView("Расходов пока нет", systemImage: "list.bullet")

                Spacer()
            } else {
                List(store.expenses) { expense in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(amountText(fromMinor: expense.amountMinor))
                            Spacer()
                            Text(expense.createdAt, style: .time)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Text(expense.id.uuidString)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .monospaced()
                            .textSelection(.enabled)
                    }
                }
            }
        }
        .padding()
    }
}

struct AddExpenseSheetView: View {
    @Binding var store: ExpenseStore
    let persisting: any AppStatePersisting
    var onSaveError: ((String) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var formModel = ExpenseFormModel()

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Сумма", text: $formModel.amountText)
                        .keyboardType(.decimalPad)
                }
            }
            .navigationTitle("Новый расход")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Сохранить") {
                        var updatedStore = store
                        guard formModel.save(into: &updatedStore) != nil else { return }
                        store = updatedStore
                        do {
                            try persisting.saveSnapshot(updatedStore.appStateSnapshot())
                            dismiss()
                        } catch {
                            onSaveError?("Не удалось сохранить данные на диск")
                        }
                    }
                    .disabled(!formModel.canSave)
                }
            }
        }
    }
}

#Preview {
    ContentView()
}

#Playground {
    _ = 1 + 2
}
