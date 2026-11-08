import Foundation

struct SafeToSpendInput: Equatable {
    /// Income minus expenses of the current month (investments are never included).
    var availableThisMonth: Double
    var today: Date
    /// Expected inflows still to arrive this month (not assumed by default).
    var expectedIncome: Double = 0
    /// Confirmed recurring payments not yet charged this month.
    var upcomingRecurring: Double = 0
    /// Loan instalments still due this month.
    var upcomingDebtPayments: Double = 0
    var savingsTarget: Double = 0
    var savedThisMonth: Double = 0
    /// Spending in variable categories so far this month (rent, loans… excluded).
    var variableSpendToDate: Double = 0
}

struct SafeToSpendResult: Equatable {
    let input: SafeToSpendInput
    let remainingDays: Int
    let remainingSavingsTarget: Double
    /// Money that can still be spent before month end after reserving known commitments.
    let spendablePool: Double
    let perDay: Double
    let paceDailySpend: Double
    /// Estimated balance at month end if the current variable spending pace continues.
    let projectedEndBalance: Double

    var isOverCommitted: Bool { spendablePool < 0 }
}

/// Deterministic V1 formula. Kept separate so it can evolve (budgets, expected income…) on its own.
///
///     pool       = available + expectedIncome − upcomingRecurring − upcomingDebt − remainingSavingsTarget
///     perDay     = max(pool, 0) / remainingDays          (today included)
///     projected  = pool − paceDailySpend × remainingDays
enum SafeToSpendAnalytics {

    /// Categories treated as fixed commitments, excluded from the day-to-day spending pace.
    static let fixedCategories: Set<FinanceCategory> = [.housing, .loans, .insurance, .taxes, .subscriptions, .savings, .transfers]

    static func compute(_ input: SafeToSpendInput, calendar: Calendar = .current) -> SafeToSpendResult {
        let remaining = calendar.remainingDaysInMonth(from: input.today)
        let elapsed = max(calendar.component(.day, from: input.today), 1)
        let remainingSavings = max(0, input.savingsTarget - input.savedThisMonth)
        let pool = input.availableThisMonth + input.expectedIncome
            - input.upcomingRecurring - input.upcomingDebtPayments - remainingSavings
        let pace = input.variableSpendToDate / Double(elapsed)
        return SafeToSpendResult(
            input: input,
            remainingDays: remaining,
            remainingSavingsTarget: remainingSavings,
            spendablePool: pool,
            perDay: max(0, pool) / Double(remaining),
            paceDailySpend: pace,
            projectedEndBalance: pool - pace * Double(remaining)
        )
    }

    /// Builds the input from raw data so every screen computes it the same way.
    static func input(
        transactions: [FinanceTransaction],
        loans: [Loan],
        recurring: [RecurringPayment],
        savingsTarget: Double,
        today: Date = Date(),
        calendar: Calendar = .current,
        contributions: [GoalContribution] = []
    ) -> SafeToSpendInput {
        let month = transactions.filter { $0.countsInFlow && calendar.isDate($0.accountingDate(calendar: calendar), inSameMonthAs: today) }
        let income = month.reduce(0) { $0 + $1.incomeAmount }
        let spent = month.reduce(0) { $0 + $1.expenseAmount }
        let parts = month.flatMap(\.expenseParts)
        let variable = max(0, parts.filter { !fixedCategories.contains($0.category) }.reduce(0) { $0 + $1.amount })
        let saved = max(0, parts.filter { $0.category == .savings }.reduce(0) { $0 + $1.amount })
        let monthEnd = calendar.monthInterval(for: today).end
        // An instalment the bank already charged this month (imported, not registered as a loan
        // payment) is already inside `spent`; reserving it again would count it twice.
        let charged = LoanAnalytics.chargedInstalments(loans, transactions: transactions, month: today, calendar: calendar)
        let dueLoans = loans.filter { $0.isActive && $0.nextPaymentDate < monthEnd && !charged.contains($0.id) }   // includes instalments already overdue and unpaid
        let debtDue = dueLoans.reduce(0) { $0 + LoanAnalytics.nextInstalment($1) }
        // A loan instalment also confirmed as a recurring payment is reserved once, as debt.
        let activeLoans = loans.filter(\.isActive)
        let recurringOnly = recurring.filter { payment in
            !(payment.category == .loans && activeLoans.contains { LoanAnalytics.isInstalmentAmount(payment.amount, of: $0) })
        }

        return SafeToSpendInput(
            availableThisMonth: income - spent,
            today: today,
            upcomingRecurring: RecurringDetector.upcomingAmount(confirmed: recurringOnly, transactions: transactions, month: today, calendar: calendar),
            upcomingDebtPayments: debtDue,
            savingsTarget: SavingsPlanAnalytics.remainingReserve(target: savingsTarget, savedExpense: 0, contributions: contributions, month: today, calendar: calendar),
            savedThisMonth: saved,
            variableSpendToDate: variable
        )
    }
}
