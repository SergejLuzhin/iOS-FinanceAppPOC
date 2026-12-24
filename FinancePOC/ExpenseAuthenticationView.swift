import LocalAuthentication
import SwiftUI

struct ExpenseAuthenticationView: View {
    let router: QuickExpenseRouter

    var body: some View {
        VStack(spacing: 16) {
            Text("Форма быстрого расхода защищена")
                .font(.headline)
            Text("Подтвердите открытие биометрией или кодом устройства. Защита ограничена этой формой и не скрывает баланс и журнал.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if router.isAuthenticating {
                ProgressView("Проверка…")
            } else if let outcome = router.lastAuthOutcome, outcome != .success {
                Text(Self.resultText(for: outcome))
                    .font(.footnote)
                    .foregroundStyle(.orange)
                    .multilineTextAlignment(.center)
            }
            Button("Проверить биометрию") {
                router.authenticate(using: .deviceOwnerAuthenticationWithBiometrics)
            }
            .disabled(router.isAuthenticating)
            Button("Подтвердить через iOS") {
                router.authenticate(using: .deviceOwnerAuthentication)
            }
            .disabled(router.isAuthenticating)
            Button("Отмена", role: .cancel) {
                router.closeForm()
            }
        }
        .padding()
    }

    static func resultText(for outcome: ExpenseAuthOutcome) -> String {
        switch outcome {
        case .success: return "Подтверждение получено"
        case .cancelled: return "Проверка отменена"
        case .denied: return "Владелец не распознан"
        case .unavailable: return "Биометрия недоступна"
        case .notEnrolled: return "Биометрия не настроена"
        case .lockedOut: return "Биометрия временно заблокирована"
        case .noPasscode: return "Не установлен код-пароль устройства"
        case .fallbackRequested: return "Запрошен запасной способ"
        case .interrupted: return "Проверка прервана"
        case .failed: return "Не удалось подтвердить"
        }
    }
}