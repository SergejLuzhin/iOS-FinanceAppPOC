import Foundation

struct Expense: Identifiable, Equatable, Codable {
    let id: UUID
    let amountMinor: Int
    let createdAt: Date

    init(id: UUID = UUID(), amountMinor: Int, createdAt: Date = Date()) {
        self.id = id
        self.amountMinor = amountMinor
        self.createdAt = createdAt
    }
}