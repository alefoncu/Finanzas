import Foundation

struct GoalProgress: Equatable {
    enum Status: Equatable { case completed, onTrack, behind, overdue, noDeadline }

    let saved: Double
    let target: Double
    var remaining: Double { max(0, target - saved) }
    /// 0…1 (never above 1).
    var fraction: Double { target > 0 ? min(1, max(0, saved / target)) : 0 }
    /// Whole months until the deadline (rounded up); nil without a deadline, 0 once it has passed.
    let monthsLeft: Int?
    /// What has to be saved per month from now on to arrive on time.
    let requiredMonthly: Double?
    /// Net contributions per month over the recent past.
    let averageMonthly: Double
    /// When the goal would be reached at the recent pace (nil when there is no pace).
    let projectedCompletion: Date?
    let status: Status
}

enum SavingsGoalAnalytics {

    static func saved(_ goal: SavingsGoal, contributions: [GoalContribution], now: Date = Date()) -> Double {
        goal.startingAmount + contributions.filter { $0.goalID == goal.id && $0.date <= now }.reduce(0) { $0 + $1.amount }
    }

    static func progress(
        _ goal: SavingsGoal,
        contributions all: [GoalContribution],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> GoalProgress {
        let contributions = all.filter { $0.goalID == goal.id && $0.date <= now }
        let saved = goal.startingAmount + contributions.reduce(0) { $0 + $1.amount }
        let remaining = max(0, goal.targetAmount - saved)

        let average = averageMonthly(goal, contributions: contributions, now: now, calendar: calendar)
        let projected: Date? = (average > 0 && remaining > 0)
            ? calendar.addingMonths(Int((remaining / average).rounded(.up)), to: now) : nil

        var monthsLeft: Int?
        var required: Double?
        if let deadline = goal.targetDate {
            let months = monthsBetween(now, deadline, calendar: calendar)
            monthsLeft = months
            required = remaining > 0 ? remaining / Double(max(months, 1)) : 0
        }

        let status: GoalProgress.Status
        if goal.targetAmount > 0, saved >= goal.targetAmount - 0.004 {
            status = .completed
        } else if let deadline = goal.targetDate {
            if calendar.startOfDay(for: deadline) < calendar.startOfDay(for: now) { status = .overdue }
            else { status = average >= (required ?? 0) * 0.95 && average > 0 ? .onTrack : .behind }
        } else {
            status = .noDeadline
        }
        return GoalProgress(saved: saved, target: goal.targetAmount, monthsLeft: monthsLeft, requiredMonthly: required,
                            averageMonthly: average, projectedCompletion: projected, status: status)
    }

    /// Net contributions per month over the last (up to) three months, counting only months the goal has existed.
    static func averageMonthly(_ goal: SavingsGoal, contributions: [GoalContribution], now: Date, calendar: Calendar) -> Double {
        let first = ([goal.createdAt] + contributions.map(\.date)).min() ?? now
        let monthsActive = max(1, min(3, monthsBetween(calendar.startOfMonth(for: first), calendar.startOfMonth(for: now), calendar: calendar) + 1))
        let windowStart = calendar.addingMonths(-(monthsActive - 1), to: calendar.startOfMonth(for: now))
        let total = contributions.filter { $0.date >= windowStart && $0.date <= now }.reduce(0) { $0 + $1.amount }
        return total / Double(monthsActive)
    }

    /// Whole months from `from` to `to`, rounded up; never negative.
    static func monthsBetween(_ from: Date, _ to: Date, calendar: Calendar) -> Int {
        guard to > from else { return 0 }
        let parts = calendar.dateComponents([.year, .month, .day], from: from, to: to)
        let months = (parts.year ?? 0) * 12 + (parts.month ?? 0)
        return months + ((parts.day ?? 0) > 0 ? 1 : 0)
    }

    /// Active goals first (closest deadline first), completed and archived last.
    static func sorted(_ goals: [SavingsGoal], contributions: [GoalContribution], now: Date = Date(), calendar: Calendar = .current) -> [SavingsGoal] {
        func key(_ goal: SavingsGoal) -> (Int, Date) {
            if goal.isArchived { return (2, goal.createdAt) }
            let p = progress(goal, contributions: contributions, now: now, calendar: calendar)
            return (p.status == .completed ? 1 : 0, goal.targetDate ?? .distantFuture)
        }
        return goals.sorted { key($0) < key($1) }
    }
}
