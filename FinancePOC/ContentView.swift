import SwiftUI
import Playgrounds

struct ContentView: View {
    @State private var isExpenseFormPresented = false

    private let initialBalance = 10_000

    private static let rubleFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.numberStyle = .decimal
        return formatter
    }()

    private var balanceText: String {
        let amount = Self.rubleFormatter.string(from: NSNumber(value: initialBalance)) ?? "\(initialBalance)"
        return "\(amount) ₽"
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

                ContentUnavailableView("Расходов пока нет", systemImage: "list.bullet")

                Spacer()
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
                AddExpenseSheetView()
            }
        }
    }
}

struct AddExpenseSheetView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Форма в разработке")
                        .foregroundStyle(.secondary)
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
                    Button("Сохранить") {}
                        .disabled(true)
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