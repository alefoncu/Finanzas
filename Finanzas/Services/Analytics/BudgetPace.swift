import Foundation

/// How far through the month we are, so a budget bar can show whether spending is ahead of or behind the calendar.
enum BudgetPace {
    enum Status: Equatable { case behind, onPace, ahead }

    /// Share of the month gone, counting today (day 25 of a 31-day month → 25/31).
    static func elapsedFraction(now: Date = Date(), calendar: Calendar = .current) -> Double {
        let day = Double(calendar.component(.day, from: now))
        let days = Double(calendar.daysInMonth(of: now))
        return days > 0 ? min(1, max(0, day / days)) : 0
    }

    /// `ahead` means more of the budget is spent than of the month; the margin avoids flagging tiny gaps.
    static func status(spentFraction: Double, elapsed: Double, tolerance: Double = 0.1) -> Status {
        if spentFraction > elapsed + tolerance { return .ahead }
        if spentFraction < elapsed - tolerance { return .behind }
        return .onPace
    }
}

/// The same idea for a savings goal: how much of the time between creating it and its deadline has passed.
enum GoalPace {
    /// 0...1, or `nil` when the goal has no deadline or the deadline is not after its creation.
    static func timeFraction(createdAt: Date, targetDate: Date?, now: Date = Date()) -> Double? {
        guard let targetDate, targetDate > createdAt else { return nil }
        let total = targetDate.timeIntervalSince(createdAt)
        return min(1, max(0, now.timeIntervalSince(createdAt) / total))
    }
}
