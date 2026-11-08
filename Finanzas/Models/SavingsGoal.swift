import Foundation
import SwiftData

/// A named saving target ("Trip to Japan", "Emergency fund"). Progress comes from its contributions.
@Model
final class SavingsGoal {
    var id: UUID = UUID()
    var name: String = ""
    var targetAmount: Double = 0
    /// Optional deadline; without it the goal has no required pace.
    var targetDate: Date?
    var symbolName: String = "target"
    /// Already saved before the first recorded contribution.
    var startingAmount: Double = 0
    var createdAt: Date = Date()
    var isArchived: Bool = false

    init(name: String, targetAmount: Double, targetDate: Date? = nil, symbolName: String = "target", startingAmount: Double = 0) {
        self.id = UUID()
        self.name = name
        self.targetAmount = targetAmount
        self.targetDate = targetDate
        self.symbolName = symbolName
        self.startingAmount = startingAmount
        self.createdAt = Date()
    }
}

/// Money put into (positive) or taken out of (negative) a goal. Never moves real money.
@Model
final class GoalContribution {
    var id: UUID = UUID()
    var goalID: UUID = UUID()
    var amount: Double = 0
    var date: Date = Date()
    var note: String = ""

    init(goalID: UUID, amount: Double, date: Date = Date(), note: String = "") {
        self.id = UUID()
        self.goalID = goalID
        self.amount = amount
        self.date = date
        self.note = note
    }
}
