import Foundation

/// One neutral observation per week about the user's own habits. It states a fact, never advice.
enum WeeklyCuriosity {
    static let weeks = 8

    static func insight(transactions: [FinanceTransaction], now: Date = Date(), calendar: Calendar = .current) -> Insight? {
        guard let start = calendar.date(byAdding: .day, value: -(weeks * 7), to: calendar.startOfDay(for: now)) else { return nil }
        let end = calendar.startOfDay(for: now)
        // Variable spending only: rent, loans or taxes would always dominate their weekday.
        let variable = transactions.filter {
            $0.type == .expense && $0.countsInFlow && !SafeToSpendAnalytics.fixedCategories.contains($0.category)
                && $0.date >= start && $0.date < end
        }
        guard variable.count >= 12 else { return nil }
        var totals = [Int: Double]()
        for transaction in variable { totals[calendar.component(.weekday, from: transaction.date), default: 0] += transaction.amount }
        let averages = (1...7).map { ($0, (totals[$0] ?? 0) / Double(weeks)) }
        guard let lowest = averages.min(by: { $0.1 < $1.1 }), let highest = averages.max(by: { $0.1 < $1.1 }),
              highest.1 > 0, lowest.1 <= highest.1 * 0.75 else { return nil }
        let formatter = DateFormatter()
        formatter.locale = AppPreferences.locale
        let names = formatter.weekdaySymbols ?? []
        guard lowest.0 - 1 < names.count else { return nil }
        let week = calendar.component(.weekOfYear, from: now)
        let year = calendar.component(.yearForWeekOfYear, from: now)
        return Insight(
            id: "curiosity-\(year)-W\(week)", symbol: "sparkles",
            text: loc("Over the last %d weeks, %@ was your lightest day for everyday spending: about %@ on average.",
                      weeks, names[lowest.0 - 1], CurrencyFormatter.shown(lowest.1, fractionDigits: 0...0)),
            tone: .neutral
        )
    }
}
