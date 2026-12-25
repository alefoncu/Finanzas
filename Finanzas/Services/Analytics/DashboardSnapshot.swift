import Foundation

/// Everything the dashboard shows, computed once per data change instead of on every render.
/// One tile of the budgets grid: a category with its spending and, if set, its monthly limit.
struct BudgetCard: Identifiable, Equatable {
    let category: FinanceCategory
    let spent: Double
    /// Everything that can be spent: the monthly limit plus what was carried over.
    let limit: Double?
    var carriedOver = 0.0
    var id: String { category.rawValue }
    var baseLimit: Double? { limit.map { $0 - carriedOver } }
    var fraction: Double { (limit ?? 0) > 0 ? spent / (limit ?? 1) : 0 }
    var isOver: Bool { (limit ?? 0) > 0 && spent > (limit ?? 0) }
    var isNearLimit: Bool { (limit ?? 0) > 0 && fraction >= FinanceAnalytics.budgetWarningFraction && !isOver }
}

struct DashboardSnapshot {
    var month: Date
    var income = 0.0
    var expenses = 0.0
    var available = 0.0
    var categories: [CategoryTotal] = []
    var history: [MonthlyTotal] = []
    var recent: [FinanceTransaction] = []
    var monthTransactions: [FinanceTransaction] = []
    var budgetCards: [BudgetCard] = []
    var internalTransfers = 0.0
    var budgets: [BudgetProgress] = []
    var netWorth = NetWorthSummary(cash: 0, investments: 0, otherAssets: 0, debt: 0)
    var safeToSpend: SafeToSpendResult?
    var insights: [Insight] = []
    /// Recurring payments and loan instalments of the next two weeks.
    var upcoming: [UpcomingItem] = []
    var creditCardPayments = 0.0
    var monthlyDebtPayments = 0.0
    var hasTransactions = false
    /// This month so far against the same stretch of the previous one; `nil` until there is a previous month.
    var comparison: MonthComparison?

    static func make(
        transactions: [FinanceTransaction],
        budgets: [Budget],
        loans: [Loan],
        loanPayments: [LoanPayment],
        positions: [InvestmentPosition],
        investmentTransactions: [InvestmentTransaction] = [],
        recurring: [RecurringPayment],
        openingBalance: Double,
        savingsTarget: Double,
        now: Date = Date(),
        calendar: Calendar = .current,
        includeDetails: Bool = true,
        contributions: [GoalContribution] = [],
        dismissedRecurringKeys: Set<String> = []
    ) -> DashboardSnapshot {
        var snapshot = DashboardSnapshot(month: calendar.startOfMonth(for: now))
        snapshot.hasTransactions = !transactions.isEmpty
        snapshot.income = FinanceAnalytics.monthlyIncome(transactions, month: now, calendar: calendar)
        snapshot.expenses = FinanceAnalytics.monthlyExpenses(transactions, month: now, calendar: calendar)
        snapshot.available = snapshot.income - snapshot.expenses
        snapshot.categories = FinanceAnalytics.expensesByCategory(transactions, month: now, calendar: calendar)
        if includeDetails {
            snapshot.history = FinanceAnalytics.monthlyHistory(transactions, months: 6, endingAt: now, calendar: calendar)
            snapshot.recent = Array(transactions.sorted { $0.date > $1.date }.prefix(5))
            snapshot.comparison = MonthComparisonAnalytics.make(transactions: transactions, now: now, calendar: calendar)
        }
        snapshot.budgets = FinanceAnalytics.budgetProgress(budgets: budgets, transactions: transactions, month: now, calendar: calendar)
        snapshot.monthTransactions = transactions.filter { calendar.isDate($0.accountingDate(calendar: calendar), inSameMonthAs: now) }.sorted { $0.date > $1.date }
        snapshot.internalTransfers = FinanceAnalytics.internalTransferVolume(transactions, month: now, calendar: calendar)
        let limits = Dictionary(uniqueKeysWithValues: snapshot.budgets.map { ($0.category, $0.limit) })
        let carried = Dictionary(uniqueKeysWithValues: snapshot.budgets.map { ($0.category, $0.carriedOver) })
        let spent = Dictionary(uniqueKeysWithValues: snapshot.categories.map { ($0.category, $0.amount) })
        let shown = Set(limits.keys).union(spent.keys)
        snapshot.budgetCards = FinanceCategory.expenseCategories.filter { shown.contains($0) }
            .map { BudgetCard(category: $0, spent: spent[$0] ?? 0, limit: limits[$0], carriedOver: carried[$0] ?? 0) }
            .sorted { ($0.limit != nil ? 0 : 1, -$0.spent) < ($1.limit != nil ? 0 : 1, -$1.spent) }
        snapshot.creditCardPayments = CreditCardAnalytics.total(transactions, month: now, calendar: calendar)
        snapshot.monthlyDebtPayments = LoanAnalytics.totalMonthlyPayments(loans)

        let cash = FinanceAnalytics.cashBalance(transactions, openingBalance: openingBalance)
        snapshot.netWorth = NetWorthAnalytics.summary(cash: cash, positions: positions, loans: loans, investmentTransactions: investmentTransactions)

        let input = SafeToSpendAnalytics.input(
            transactions: transactions, loans: loans, recurring: recurring,
            savingsTarget: savingsTarget, today: now, calendar: calendar, contributions: contributions
        )
        snapshot.safeToSpend = SafeToSpendAnalytics.compute(input, calendar: calendar)

        // Callers that only need the totals skip subscription detection, insights and chart history.
        guard includeDetails else { return snapshot }
        snapshot.upcoming = UpcomingAnalytics.items(recurring: recurring, loans: loans, transactions: transactions,
                                                    within: 14, now: now, calendar: calendar)
        let confirmed = Set(recurring.map(\.merchantKey))
        let candidates = RecurringDetector.detect(transactions, excluding: confirmed.union(dismissedRecurringKeys), now: now, calendar: calendar)
        snapshot.insights = InsightsEngine.generate(
            transactions: transactions, budgets: budgets, loanPayments: loanPayments,
            netWorth: snapshot.netWorth, safeToSpend: snapshot.safeToSpend,
            recurringCandidates: candidates, confirmedRecurring: recurring, now: now, calendar: calendar
        )
        return snapshot
    }
}
