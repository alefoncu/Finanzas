import Foundation
import SwiftData

/// Typed planning documents, stored separately from bank movements. No document moves real money.
/// The versioned payload keeps each module independent of the bank-data schema.
@Model
final class PlanningRecord {
    var id: UUID = UUID()
    var kind: String = ""
    var key: String = ""
    var payload: Data = Data()
    var updatedAt: Date = Date()

    init(kind: String, key: String, payload: Data, updatedAt: Date = Date()) {
        self.kind = kind; self.key = key; self.payload = payload; self.updatedAt = updatedAt
    }
}

protocol PlanningDocument: Codable {
    static var kind: String { get }
    func validate() throws
}

enum PlanningError: LocalizedError {
    case invalid
    var errorDescription: String? { loc("Check the planning amounts and required fields.") }
}

struct SpendingAction: PlanningDocument, Identifiable {
    static let kind = "spending"
    var id: String
    var name: String
    var merchantKey: String
    var baseline: Double
    var target: Double
    var startedAt: Date
    /// active, dismissed, postponed, completed. Postponement lasts 30 days.
    var status: String = "active"
    func validate() throws {
        guard !id.isEmpty, !name.isEmpty, baseline.isFinite, target.isFinite,
              baseline >= 0, target >= 0, target <= baseline,
              ["active", "dismissed", "postponed", "completed"].contains(status) else { throw PlanningError.invalid }
    }
}

struct IncomeSourceRule: PlanningDocument {
    static let kind = "income"
    var merchantKey: String
    var name: String
    var category: String = "salary"
    func validate() throws {
        guard !merchantKey.isEmpty, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw PlanningError.invalid }
    }
}

struct SavingsPlan: PlanningDocument {
    static let kind = "savings"
    var essentialMonthly: Double = 0
    var coverageMonths: Int = 3
    var emergencySaved: Double = 0
    var monthlyContribution: Double = 0
    var day: Int = 1
    var destination: String = ""
    var reminder: Bool = false
    var confirmedMonthlyIncome: Double?
    var confirmedMonthlyExpenses: Double?
    /// User-confirmed link to an existing goal; a nil link is a standalone emergency fund.
    var goalID: UUID?
    /// Allocation priority, one monthly pool shared by all goals (never one pool per goal).
    var goalPriority: [UUID] = []
    func validate() throws {
        guard [essentialMonthly, emergencySaved, monthlyContribution].allSatisfy({ $0.isFinite && $0 >= 0 }),
              [confirmedMonthlyIncome, confirmedMonthlyExpenses].compactMap({ $0 }).allSatisfy({ $0.isFinite && $0 >= 0 }),
              (1...24).contains(coverageMonths), (1...31).contains(day), Set(goalPriority).count == goalPriority.count else { throw PlanningError.invalid }
    }
}

struct DebtPlanSettings: PlanningDocument {
    static let kind = "debt"
    var extraMonthly: Double = 50
    var hybridThreshold: Double = 500
    var excludedIDs: [UUID] = []
    /// Extra repayment fee as a scenario assumption; not a claim about any contract.
    var extraFeePercent: Double = 0
    var assumptionsConfirmed: Bool = false
    func validate() throws {
        guard [extraMonthly, hybridThreshold, extraFeePercent].allSatisfy({ $0.isFinite && $0 >= 0 }),
              extraFeePercent <= 100 else { throw PlanningError.invalid }
    }
}

struct SalaryPreparation: PlanningDocument {
    static let kind = "salary"
    var role: String = ""
    var sector: String = ""
    var experience: String = ""
    var achievements: String = ""
    var currentAnnualGross: Double = 0
    var targetAnnualGross: Double = 0
    var marketEvidence: String = ""
    var alternatives: String = ""
    var scriptOverrides: [String] = []
    func validate() throws {
        guard [currentAnnualGross, targetAnnualGross].allSatisfy({ $0.isFinite && $0 >= 0 }) else { throw PlanningError.invalid }
    }
}

struct SideProject: PlanningDocument, Identifiable {
    static let kind = "project"
    var id: UUID = UUID()
    var name: String = ""
    var skills: String = ""
    var hypothesis: String = ""
    var evidence: String = ""
    var budget: Double = 0
    var weeklyHours: Double = 0
    var price: Double = 0
    var unitCost: Double = 0
    var actualRevenue: Double = 0
    var actualCosts: Double = 0
    var actualHours: Double = 0
    var successCriteria: String = ""
    var results: String = ""
    /// User ratings, 0 = no evidence / unassessed; 1…5 = increasing strength or risk.
    var ease: Int = 0
    var speed: Int = 0
    var demand: Int = 0
    var competition: Int = 0
    var scalability: Int = 0
    var risk: Int = 0
    var startedAt: Date = Date()
    var completedSteps: [Int] = []
    func validate() throws {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              [budget, weeklyHours, price, unitCost, actualRevenue, actualCosts, actualHours].allSatisfy({ $0.isFinite && $0 >= 0 }),
              weeklyHours <= 168,
              [ease, speed, demand, competition, scalability, risk].allSatisfy({ (0...5).contains($0) }) else { throw PlanningError.invalid }
    }
}
