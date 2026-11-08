import Foundation

struct CategoryTotal: Identifiable, Equatable {
    let category: FinanceCategory
    let amount: Double
    /// Fraction of the total (0…1).
    let share: Double
    var id: String { category.rawValue }
}

struct MonthlyTotal: Identifiable, Equatable {
    let month: Date
    let income: Double
    let expenses: Double
    var id: Date { month }
    var net: Double { income - expenses }
}

struct BudgetProgress: Identifiable, Equatable {
    let category: FinanceCategory
    let spent: Double
    /// What can be spent this month: the monthly limit plus anything carried over from earlier months.
    let limit: Double
    /// Unspent money brought from previous months (only for budgets that carry over).
    var carriedOver: Double = 0
    var id: String { category.rawValue }
    /// The limit set by the user, without the carried-over part.
    var baseLimit: Double { limit - carriedOver }
    /// Most of the budget is used but it is not overrun yet.
    var isNearLimit: Bool { limit > 0 && fraction >= FinanceAnalytics.budgetWarningFraction && !isOver }
    var remaining: Double { limit - spent }
    /// 1.0 = 100 %; may exceed 1 when the budget is overrun.
    var fraction: Double { limit > 0 ? spent / limit : 0 }
    var isOver: Bool { spent > limit }
}

/// All reusable income / expense calculations. Views must never re-implement these.
enum FinanceAnalytics {

    // MARK: Month totals

    static func transactions(
        _ transactions: [FinanceTransaction],
        in month: Date,
        calendar: Calendar = .current
    ) -> [FinanceTransaction] {
        transactions.filter { calendar.isDate($0.accountingDate(calendar: calendar), inSameMonthAs: month) }
    }

    static func monthlyIncome(_ all: [FinanceTransaction], month: Date, calendar: Calendar = .current) -> Double {
        total(all, in: month, type: .income, calendar: calendar)
    }

    static func monthlyExpenses(_ all: [FinanceTransaction], month: Date, calendar: Calendar = .current) -> Double {
        total(all, in: month, type: .expense, calendar: calendar)
    }

    /// Income minus expenses of the month. Investment value is deliberately not part of it.
    static func availableBalance(_ all: [FinanceTransaction], month: Date, calendar: Calendar = .current) -> Double {
        monthlyIncome(all, month: month, calendar: calendar) - monthlyExpenses(all, month: month, calendar: calendar)
    }

    /// Tracked liquidity: opening balance plus every income minus every expense, all time.
    /// Transfers between own accounts are excluded: they move money, they do not create or destroy it.
    static func cashBalance(_ all: [FinanceTransaction], openingBalance: Double = 0) -> Double {
        all.reduce(openingBalance) { $1.countsInFlow ? $0 + $1.signedAmount : $0 }
    }

    private static func total(
        _ all: [FinanceTransaction], in month: Date, type: TransactionType, calendar: Calendar
    ) -> Double {
        // Refunds lower spending rather than adding income.
        all.reduce(0) { partial, tx in
            guard tx.countsInFlow, calendar.isDate(tx.accountingDate(calendar: calendar), inSameMonthAs: month) else { return partial }
            return partial + (type == .income ? tx.incomeAmount : tx.expenseAmount)
        }
    }

    /// Total moved between own accounts in the month (shown for transparency, never counted).
    static func internalTransferVolume(_ all: [FinanceTransaction], month: Date, calendar: Calendar = .current) -> Double {
        all.reduce(0) { $1.isInternalTransfer && $1.signedAmount < 0 && calendar.isDate($1.date, inSameMonthAs: month) ? $0 + $1.amount : $0 }
    }

    // MARK: Breakdowns

    static func expensesByCategory(
        _ all: [FinanceTransaction], month: Date, calendar: Calendar = .current
    ) -> [CategoryTotal] {
        breakdown(all, month: month, type: .expense, calendar: calendar)
    }

    static func incomeByCategory(
        _ all: [FinanceTransaction], month: Date, calendar: Calendar = .current
    ) -> [CategoryTotal] {
        breakdown(all, month: month, type: .income, calendar: calendar)
    }

    private static func breakdown(
        _ all: [FinanceTransaction], month: Date, type: TransactionType, calendar: Calendar
    ) -> [CategoryTotal] {
        categoryTotals(all.filter { tx in
            tx.countsInFlow && calendar.isDate(tx.accountingDate(calendar: calendar), inSameMonthAs: month)
        }, type: type)
    }

    /// Category shares of a set of movements. Spending is net of refunds; a category refunded
    /// more than it spent in the period is left out of the shares.
    static func categoryTotals(_ transactions: [FinanceTransaction], type: TransactionType) -> [CategoryTotal] {
        var sums: [FinanceCategory: Double] = [:]
        for tx in transactions {
            let parts = type == .expense ? tx.expenseParts : (tx.incomeAmount > 0 ? tx.categoryParts : [])
            for part in parts { sums[part.category, default: 0] += part.amount }
        }
        let positive = sums.filter { $0.value > 0.004 }
        let total = positive.values.reduce(0, +)
        guard total > 0 else { return [] }
        return positive
            .map { CategoryTotal(category: $0.key, amount: $0.value, share: $0.value / total) }
            .sorted { ($0.amount, $1.category.rawValue) > ($1.amount, $0.category.rawValue) }
    }

    /// One entry per month, oldest first, ending with the month containing `endingAt`.
    static func monthlyHistory(
        _ all: [FinanceTransaction], months: Int = 6, endingAt: Date, calendar: Calendar = .current
    ) -> [MonthlyTotal] {
        let end = calendar.startOfMonth(for: endingAt)
        let starts = (0..<max(months, 1)).reversed().map { calendar.addingMonths(-$0, to: end) }
        var income: [Date: Double] = [:]
        var expenses: [Date: Double] = [:]
        let allowed = Set(starts)
        for tx in all {
            let start = calendar.startOfMonth(for: tx.accountingDate(calendar: calendar))
            guard tx.countsInFlow, allowed.contains(start) else { continue }
            income[start, default: 0] += tx.incomeAmount
            expenses[start, default: 0] += tx.expenseAmount
        }
        return starts.map { MonthlyTotal(month: $0, income: income[$0] ?? 0, expenses: expenses[$0] ?? 0) }
    }

    // MARK: Pace

    /// Average expense per elapsed day of the month (the day of `asOf` counts as elapsed).
    static func averageDailySpend(
        _ all: [FinanceTransaction],
        month: Date,
        asOf: Date,
        categories: Set<FinanceCategory>? = nil,
        calendar: Calendar = .current
    ) -> Double {
        let elapsed = elapsedDays(in: month, asOf: asOf, calendar: calendar)
        let spent = all.reduce(0.0) { partial, tx in
            guard tx.countsInFlow, calendar.isDate(tx.accountingDate(calendar: calendar), inSameMonthAs: month) else { return partial }
            if let categories { return partial + tx.expenseParts.filter { categories.contains($0.category) }.reduce(0) { $0 + $1.amount } }
            return partial + tx.expenseAmount
        }
        return max(0, spent) / Double(max(elapsed, 1))
    }

    static func elapsedDays(in month: Date, asOf: Date, calendar: Calendar = .current) -> Int {
        if calendar.isDate(asOf, inSameMonthAs: month) { return calendar.component(.day, from: asOf) }
        return asOf > month ? calendar.daysInMonth(of: month) : 0
    }

    static func remainingDaysInMonth(asOf: Date, calendar: Calendar = .current) -> Int {
        calendar.remainingDaysInMonth(from: asOf)
    }

    // MARK: Budgets

    /// Budgets in force for `month`: per category, the most recent one defined at or before it.
    static func effectiveBudgets(_ budgets: [Budget], month: Date, calendar: Calendar = .current) -> [Budget] {
        let monthStart = calendar.startOfMonth(for: month)
        var latest: [FinanceCategory: Budget] = [:]
        for budget in budgets where calendar.startOfMonth(for: budget.month) <= monthStart {
            if let current = latest[budget.category], current.month >= budget.month { continue }
            latest[budget.category] = budget
        }
        return latest.values.filter { $0.monthlyLimit > 0 }.sorted { $0.category.rawValue < $1.category.rawValue }
    }

    /// From this share of a budget on, the app says you are close to the limit.
    static let budgetWarningFraction = 0.8
    /// How many earlier months a carry-over looks back (older surplus is forgotten).
    static let rolloverLookbackMonths = 12

    static func budgetProgress(
        budgets: [Budget], transactions: [FinanceTransaction], month: Date, calendar: Calendar = .current
    ) -> [BudgetProgress] {
        var spent: [FinanceCategory: Double] = [:]
        for tx in transactions where tx.countsInFlow && calendar.isDate(tx.accountingDate(calendar: calendar), inSameMonthAs: month) {
            for part in tx.expenseParts { spent[part.category, default: 0] += part.amount }
        }
        let effective = effectiveBudgets(budgets, month: month, calendar: calendar)
        let carries = rolloverCarries(for: effective.filter(\.carriesOver).map(\.category), month: month,
                                      budgets: budgets, transactions: transactions, calendar: calendar)
        return effective
            .map {
                let carried = $0.carriesOver ? (carries[$0.category] ?? 0) : 0
                return BudgetProgress(category: $0.category, spent: max(0, spent[$0.category] ?? 0), limit: $0.monthlyLimit + carried, carriedOver: carried)
            }
            .sorted { $0.fraction > $1.fraction }
    }

    /// Unspent money each category brings into `month`: month after month, whatever was left of
    /// (limit + what was carried in) is carried on. Overspending never carries a debt forward, and the
    /// chain restarts whenever the budget stops carrying over or does not exist.
    static func rolloverCarries(
        for categories: [FinanceCategory], month: Date, budgets: [Budget], transactions: [FinanceTransaction],
        calendar: Calendar = .current
    ) -> [FinanceCategory: Double] {
        guard !categories.isEmpty else { return [:] }
        let monthStart = calendar.startOfMonth(for: month)
        let first = calendar.addingMonths(-rolloverLookbackMonths, to: monthStart)

        var spent: [FinanceCategory: [Date: Double]] = [:]
        for tx in transactions where tx.countsInFlow {
            let start = calendar.startOfMonth(for: tx.accountingDate(calendar: calendar))
            guard start >= first, start < monthStart else { continue }
            for part in tx.expenseParts where categories.contains(part.category) {
                spent[part.category, default: [:]][start, default: 0] += part.amount
            }
        }

        var result: [FinanceCategory: Double] = [:]
        for category in categories {
            var carry = 0.0
            var cursor = first
            while cursor < monthStart {
                if let budget = effectiveBudgets(budgets, month: cursor, calendar: calendar).first(where: { $0.category == category }), budget.carriesOver {
                    carry = max(0, budget.monthlyLimit + carry - max(0, spent[category]?[cursor] ?? 0))
                } else {
                    carry = 0
                }
                cursor = calendar.addingMonths(1, to: cursor)
            }
            result[category] = carry
        }
        return result
    }

    /// The movements behind a budget's figure (same month rule, transfers and splits as `budgetProgress`).
    static func budgetTransactions(
        _ transactions: [FinanceTransaction], category: FinanceCategory, month: Date, calendar: Calendar = .current
    ) -> [FinanceTransaction] {
        transactions.filter { tx in
            calendar.isDate(tx.accountingDate(calendar: calendar), inSameMonthAs: month)
                && tx.expenseParts.contains { $0.category == category }
        }
    }

    /// Spending of `category` (all categories when nil) in the month containing `month`, net of refunds.
    /// With `throughDay`, only movements up to that day of the month count.
    static func spending(
        _ all: [FinanceTransaction], month: Date, category: FinanceCategory? = nil,
        throughDay: Int? = nil, calendar: Calendar = .current
    ) -> Double {
        all.reduce(0) { partial, tx in
            let date = tx.accountingDate(calendar: calendar)
            guard tx.countsInFlow, calendar.isDate(date, inSameMonthAs: month) else { return partial }
            if let throughDay, calendar.component(.day, from: date) > throughDay { return partial }
            if let category { return partial + tx.expenseParts.filter { $0.category == category }.reduce(0) { $0 + $1.amount } }
            return partial + tx.expenseAmount
        }
    }

    // MARK: Comparison

    /// Relative change of this month's expenses vs the previous month (0.18 = +18 %).
    /// With `throughDay` both months are cut at that day, so a month in progress is compared
    /// with the same stretch of the previous one instead of with a whole month.
    /// `nil` when the previous month has less than `minimumBase` to compare with.
    static func spendingChangeVsPreviousMonth(
        _ all: [FinanceTransaction],
        month: Date,
        category: FinanceCategory? = nil,
        throughDay: Int? = nil,
        minimumBase: Double = 0,
        calendar: Calendar = .current
    ) -> Double? {
        let previous = calendar.addingMonths(-1, to: month)
        let before = spending(all, month: previous, category: category, throughDay: throughDay, calendar: calendar)
        guard before > max(0, minimumBase) else { return nil }
        return (spending(all, month: month, category: category, throughDay: throughDay, calendar: calendar) - before) / before
    }
}
