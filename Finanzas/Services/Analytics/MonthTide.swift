import Foundation

/// Day-by-day running total of the month's expenses, the data behind the "tide" chart on the dashboard.
struct TidePoint: Identifiable, Equatable {
    let day: Int
    let cumulative: Double
    var id: Int { day }
}

enum MonthTide {
    /// One point per day from the 1st to `now`'s day. Own-account transfers are not expenses.
    static func points(transactions: [FinanceTransaction], now: Date, calendar: Calendar = .current) -> [TidePoint] {
        let today = calendar.component(.day, from: now)
        var perDay = [Int: Double]()
        for transaction in transactions where transaction.type == .expense && transaction.countsInFlow {
            let accounting = transaction.accountingDate(calendar: calendar)
            guard calendar.isDate(accounting, equalTo: now, toGranularity: .month) else { continue }
            let day = calendar.component(.day, from: transaction.date)
            perDay[min(max(day, 1), today), default: 0] += transaction.amount
        }
        var running = 0.0
        return (1...max(today, 1)).map { day in
            running += perDay[day] ?? 0
            return TidePoint(day: day, cumulative: running)
        }
    }

    /// Where the running total would end the month if the current daily pace continued (an estimate).
    static func projectedEnd(spentSoFar: Double, dailyPace: Double, today: Int, daysInMonth: Int) -> Double {
        spentSoFar + max(dailyPace, 0) * Double(max(daysInMonth - today, 0))
    }
}
