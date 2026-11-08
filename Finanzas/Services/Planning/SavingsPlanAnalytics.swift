import Foundation

struct SavingsScenario: Identifiable {
    var multiplier: Double
    var contribution: Double
    var months: Int?
    var margin: Double
    var id: Double { multiplier }
}

struct GoalAllocation: Identifiable {
    var id: UUID
    var name: String
    var amount: Double
}

enum SavingsPlanAnalytics {
    static func essentialEstimate(_ transactions: [FinanceTransaction], categories: Set<FinanceCategory>,
                                  now: Date = Date(), calendar: Calendar = .current) -> Double {
        (1...3).reduce(0.0) { sum, offset in
            let month = calendar.addingMonths(-offset, to: calendar.startOfMonth(for: now))
            return sum + FinanceAnalytics.transactions(transactions, in: month, calendar: calendar)
                .flatMap(\.expenseParts).filter { categories.contains($0.category) }.reduce(0) { $0 + $1.amount }
        } / 3
    }

    static func saved(_ plan: SavingsPlan, goals: [SavingsGoal], contributions: [GoalContribution], now: Date = Date()) -> Double {
        if let id = plan.goalID, let goal = goals.first(where: { $0.id == id && !$0.isArchived }) {
            return max(0, SavingsGoalAnalytics.saved(goal, contributions: contributions, now: now))
        }
        return plan.goalID == nil ? plan.emergencySaved : 0
    }

    static func scenarios(_ plan: SavingsPlan, saved: Double, income: Double, expenses: Double) -> [SavingsScenario] {
        let remaining = max(0, plan.essentialMonthly * Double(plan.coverageMonths) - saved)
        return [0.5, 1.0, 1.5].map { multiplier in
            let contribution = (plan.monthlyContribution * multiplier * 100).rounded() / 100
            let rawMonths = contribution > 0 ? (remaining / contribution).rounded(.up) : 0
            let months: Int? = remaining == 0 ? 0 : (contribution > 0 && rawMonths.isFinite && rawMonths <= 1200 ? Int(rawMonths) : nil)
            return SavingsScenario(multiplier: multiplier, contribution: contribution, months: months,
                                   margin: income - expenses - contribution)
        }
    }

    /// The entire plan has one contribution pool: emergency first, then user-ordered goals.
    static func allocations(_ plan: SavingsPlan, goals: [SavingsGoal], contributions: [GoalContribution], now: Date = Date()) -> [GoalAllocation] {
        var pool = plan.monthlyContribution
        let remaining = max(0, plan.essentialMonthly * Double(plan.coverageMonths) - saved(plan, goals: goals, contributions: contributions, now: now))
        let emergency = min(pool, remaining)
        pool -= emergency
        var output: [GoalAllocation] = []
        if emergency > 0 { output.append(GoalAllocation(id: plan.goalID ?? UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, name: loc("Emergency fund"), amount: emergency)) }
        let active = goals.filter { !$0.isArchived && $0.id != plan.goalID }
        let order = plan.goalPriority + active.filter { !plan.goalPriority.contains($0.id) }.sorted { $0.createdAt < $1.createdAt }.map(\.id)
        for id in order {
            guard pool > 0, let goal = active.first(where: { $0.id == id }) else { continue }
            let amount = min(pool, max(0, goal.targetAmount - SavingsGoalAnalytics.saved(goal, contributions: contributions, now: now)))
            if amount > 0 { output.append(GoalAllocation(id: id, name: goal.name, amount: amount)); pool -= amount }
        }
        return output
    }

    /// Goal entries describe a plan, not a cash movement. Reserve the greater of the unfulfilled
    /// cash-saving target and this month's positive goal allocations, never their sum.
    /// This conservative reserve does not count a manual contribution as a real bank transfer.
    static func remainingReserve(target: Double, savedExpense: Double, contributions: [GoalContribution],
                                 month: Date, calendar: Calendar = .current) -> Double {
        let net = contributions.filter { $0.date <= month && calendar.isDate($0.date, inSameMonthAs: month) }.reduce(0) { $0 + $1.amount }
        return max(0, max(target, net) - savedExpense)
    }
}
