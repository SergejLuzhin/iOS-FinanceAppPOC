import SwiftUI
import Playgrounds

struct ContentView: View {
    @State private var isExpenseFormPresented = false
    @State private var store = ExpenseStore()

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

    private var balanceText: String {
        amountText(fromMinor: store.balanceMinor)
    }

    var body: some View {
        NavigationStack {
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
                    Text(balanceText)
                        .font(.largeTitle.bold())
                }

                if store.expenses.isEmpty {
                    ContentUnavailableView("Расходов пока нет", systemImage: "list.bullet")

                    Spacer()
                } else {
                    List(store.expenses) { expense in
                        HStack {
                            Text(amountText(fromMinor: expense.amountMinor))
                            Spacer()
                            Text(expense.createdAt, style: .time)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
            }
            .padding()
            .navigationTitle("Расходы")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        isExpenseFormPresented = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $isExpenseFormPresented) {
                AddExpenseSheetView(store: $store)
            }
        }
    }
}

struct AddExpenseSheetView: View {
    @Binding var store: ExpenseStore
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
                        dismiss()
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