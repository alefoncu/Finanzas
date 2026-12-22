import Foundation

enum ReportPeriod: Equatable {
    case month(Date)
    case year(Int)

    func interval(calendar: Calendar = .current) -> DateInterval {
        switch self {
        case .month(let date): return calendar.monthInterval(for: date)
        case .year(let year):
            let start = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? Date()
            let end = calendar.date(from: DateComponents(year: year + 1, month: 1, day: 1)) ?? start
            return DateInterval(start: start, end: end)
        }
    }

    var isYear: Bool { if case .year = self { return true } else { return false } }

    var title: String {
        switch self {
        case .month(let date): return DateFormat.monthYear(date).uppercasingFirstLetter
        case .year(let year): return String(year)
        }
    }

    var fileStem: String {
        switch self {
        case .month(let date):
            let c = Calendar.current.dateComponents([.year, .month], from: date)
            return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
        case .year(let year): return String(year)
        }
    }
}

struct MerchantTotal: Equatable {
    let name: String
    let amount: Double
    let count: Int
}

struct LargeExpense: Equatable {
    let title: String
    let date: Date
    let amount: Double
    let category: FinanceCategory
}

/// Everything a printable summary shows, computed once from the records (no UI, no I/O).
struct ReportData: Equatable {
    var period: ReportPeriod
    var generatedAt: Date
    var currencyCode: String
    var income = 0.0
    var expenses = 0.0
    var transfersVolume = 0.0
    var movementCount = 0
    var expenseCategories: [CategoryTotal] = []
    var incomeCategories: [CategoryTotal] = []
    var monthly: [MonthlyTotal] = []
    var topMerchants: [MerchantTotal] = []
    var largestExpenses: [LargeExpense] = []
    var budgets: [BudgetProgress] = []
    var tags: [TagTotal] = []
    var netWorth: NetWorthSummary?
    var loans: [Loan] = []
    var goals: [(name: String, saved: Double, target: Double)] = []

    var net: Double { income - expenses }
    var savingsRate: Double? { income > 0 ? net / income : nil }

    static func == (lhs: ReportData, rhs: ReportData) -> Bool {
        lhs.period == rhs.period && lhs.income == rhs.income && lhs.expenses == rhs.expenses && lhs.movementCount == rhs.movementCount
            && lhs.expenseCategories == rhs.expenseCategories && lhs.monthly == rhs.monthly
    }
}

enum ReportBuilder {
    static func make(
        period: ReportPeriod,
        transactions: [FinanceTransaction],
        budgets: [Budget] = [],
        loans: [Loan] = [],
        positions: [InvestmentPosition] = [],
        investmentTransactions: [InvestmentTransaction] = [],
        goals: [SavingsGoal] = [],
        contributions: [GoalContribution] = [],
        openingBalance: Double = 0,
        currencyCode: String = AppPreferences.currencyCode,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> ReportData {
        let interval = period.interval(calendar: calendar)
        let inPeriod = transactions.filter { $0.accountingDate(calendar: calendar) >= interval.start && $0.accountingDate(calendar: calendar) < interval.end }
        var data = ReportData(period: period, generatedAt: now, currencyCode: currencyCode)
        data.movementCount = inPeriod.count

        let flow = inPeriod.filter(\.countsInFlow)
        // Refunds lower spending; they are not income.
        data.income = flow.reduce(0) { $0 + $1.incomeAmount }
        data.expenses = flow.reduce(0) { $0 + $1.expenseAmount }
        data.transfersVolume = inPeriod.filter { $0.isInternalTransfer && $0.type == .expense }.reduce(0) { $0 + $1.amount }
        data.expenseCategories = FinanceAnalytics.categoryTotals(flow, type: .expense)
        data.incomeCategories = FinanceAnalytics.categoryTotals(flow, type: .income)

        switch period {
        case .month(let date):
            data.monthly = FinanceAnalytics.monthlyHistory(transactions, months: 6, endingAt: date, calendar: calendar)
            data.budgets = FinanceAnalytics.budgetProgress(budgets: budgets, transactions: transactions, month: date, calendar: calendar)
        case .year(let year):
            let december = calendar.date(from: DateComponents(year: year, month: 12, day: 1)) ?? now
            data.monthly = FinanceAnalytics.monthlyHistory(transactions, months: 12, endingAt: december, calendar: calendar)
        }

        // Merchants: the same shop under slightly different texts is merged by its normalised name.
        var merchants: [String: (name: String, amount: Double, count: Int)] = [:]
        // A refund from the same shop is netted against its purchases.
        for tx in flow where tx.type == .expense || tx.isRefund {
            let key = TransactionFingerprint.normalize(tx.displayTitle)
            guard !key.isEmpty else { continue }
            let current = merchants[key] ?? (tx.displayTitle, 0, 0)
            merchants[key] = (current.name, current.amount + tx.expenseAmount, current.count + (tx.type == .expense ? 1 : 0))
        }
        data.topMerchants = merchants.values.filter { $0.amount > 0.004 }.map { MerchantTotal(name: $0.name, amount: $0.amount, count: $0.count) }
            .sorted { ($0.amount, $1.name) > ($1.amount, $0.name) }.prefix(8).map { $0 }
        data.largestExpenses = flow.filter { $0.type == .expense }.sorted { $0.amount > $1.amount }.prefix(5)
            .map { LargeExpense(title: $0.displayTitle, date: $0.date, amount: $0.amount, category: $0.category) }
        data.tags = TagAnalytics.totals(inPeriod).prefix(6).map { $0 }

        // The balance sheet is a picture of today, not of the period.
        let cash = FinanceAnalytics.cashBalance(transactions, openingBalance: openingBalance)
        data.netWorth = NetWorthAnalytics.summary(cash: cash, positions: positions, loans: loans, investmentTransactions: investmentTransactions)
        data.loans = loans.filter(\.isActive)
        data.goals = goals.filter { !$0.isArchived }.map { ($0.name, SavingsGoalAnalytics.saved($0, contributions: contributions, now: now), $0.targetAmount) }
        return data
    }

}
