import Foundation

/// This month so far against the same stretch of the previous one ("up to the 25th of each month"),
/// so a month in progress is never compared with a whole month.
struct MonthComparison: Equatable {
    struct CategoryChange: Identifiable, Equatable {
        let category: FinanceCategory
        let current: Double
        let previous: Double
        var id: String { category.rawValue }
        var delta: Double { current - previous }
        /// 0.2 = 20 % more; `nil` when there was nothing to compare with.
        var relative: Double? { previous > 0 ? delta / previous : nil }
    }

    /// Both months are cut at this day of the month.
    let throughDay: Int
    let currentIncome: Double
    let previousIncome: Double
    let currentExpenses: Double
    let previousExpenses: Double
    /// The categories whose spending grew the most, then those that fell the most.
    let increases: [CategoryChange]
    let decreases: [CategoryChange]

    var currentNet: Double { currentIncome - currentExpenses }
    var previousNet: Double { previousIncome - previousExpenses }
    var expensesDelta: Double { currentExpenses - previousExpenses }
    var incomeDelta: Double { currentIncome - previousIncome }
    var netDelta: Double { currentNet - previousNet }
    var expensesRelative: Double? { previousExpenses > 0 ? expensesDelta / previousExpenses : nil }
    var incomeRelative: Double? { previousIncome > 0 ? incomeDelta / previousIncome : nil }
}

enum MonthComparisonAnalytics {
    /// Differences under this amount are noise, not a change worth showing.
    static let minimumCategoryChange = 5.0

    /// `nil` when the previous month has no movements at all (nothing to compare with yet).
    static func make(
        transactions: [FinanceTransaction], now: Date, maxPerSide: Int = 3, calendar: Calendar = .current
    ) -> MonthComparison? {
        let previousMonth = calendar.addingMonths(-1, to: now)
        let hasPrevious = transactions.contains { calendar.isDate($0.accountingDate(calendar: calendar), inSameMonthAs: previousMonth) }
        guard hasPrevious else { return nil }

        // A 31st compared with a 30-day month simply takes all of it.
        let day = calendar.component(.day, from: now)
        let previousDay = min(day, calendar.daysInMonth(of: previousMonth))

        func income(_ month: Date, through: Int) -> Double {
            transactions.reduce(0) { partial, tx in
                let date = tx.accountingDate(calendar: calendar)
                guard calendar.isDate(date, inSameMonthAs: month), calendar.component(.day, from: date) <= through else { return partial }
                return partial + tx.incomeAmount
            }
        }
        func spent(_ month: Date, through: Int, category: FinanceCategory? = nil) -> Double {
            FinanceAnalytics.spending(transactions, month: month, category: category, throughDay: through, calendar: calendar)
        }

        let changes = FinanceCategory.expenseCategories.map {
            MonthComparison.CategoryChange(category: $0, current: spent(now, through: day, category: $0), previous: spent(previousMonth, through: previousDay, category: $0))
        }.filter { abs($0.delta) >= minimumCategoryChange }

        return MonthComparison(
            throughDay: day,
            currentIncome: income(now, through: day), previousIncome: income(previousMonth, through: previousDay),
            currentExpenses: spent(now, through: day), previousExpenses: spent(previousMonth, through: previousDay),
            increases: Array(changes.filter { $0.delta > 0 }.sorted { $0.delta > $1.delta }.prefix(maxPerSide)),
            decreases: Array(changes.filter { $0.delta < 0 }.sorted { $0.delta < $1.delta }.prefix(maxPerSide))
        )
    }
}
