import Foundation
import Testing
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Refunds")
struct RefundTests {
    let sept = TestSupport.date(2026, 9, 15)

    @Test func refundLowersSpendingInsteadOfAddingIncome() {
        let all = [
            TestSupport.tx(2000, .income, .salary, 2026, 9, 1),
            TestSupport.tx(120, .expense, .clothing, 2026, 9, 5, merchant: "Zara"),
            TestSupport.tx(50, .income, .clothing, 2026, 9, 12, merchant: "Zara"),
            TestSupport.tx(30, .expense, .supermarket, 2026, 9, 6)
        ]
        #expect(all[2].isRefund)
        #expect(FinanceAnalytics.monthlyIncome(all, month: sept) == 2000)
        #expect(FinanceAnalytics.monthlyExpenses(all, month: sept) == 100)
        // The balance is unchanged: refunds are still money in.
        #expect(FinanceAnalytics.availableBalance(all, month: sept) == 1900)
        #expect(FinanceAnalytics.cashBalance(all) == 1900)

        let categories = FinanceAnalytics.expensesByCategory(all, month: sept)
        #expect(categories.first { $0.category == .clothing }?.amount == 70)
        #expect(abs(categories.reduce(0) { $0 + $1.amount } - 100) < 0.001)
        #expect(FinanceAnalytics.incomeByCategory(all, month: sept).map(\.category) == [.salary])

        let budget = Budget(category: .clothing, monthlyLimit: 100, month: TestSupport.date(2026, 9, 1))
        #expect(FinanceAnalytics.budgetProgress(budgets: [budget], transactions: all, month: sept).first?.spent == 70)

        let history = FinanceAnalytics.monthlyHistory(all, months: 1, endingAt: sept)
        #expect(history.first?.income == 2000 && history.first?.expenses == 100)

        let report = ReportBuilder.make(period: .month(sept), transactions: all, now: sept)
        #expect(report.income == 2000 && report.expenses == 100)
        #expect(report.topMerchants.first { $0.name == "Zara" }?.amount == 70)

        let input = SafeToSpendAnalytics.input(transactions: all, loans: [], recurring: [], savingsTarget: 0, today: sept)
        #expect(input.availableThisMonth == 1900)
        #expect(input.variableSpendToDate == 100)
    }

    @Test func incomeCategoriesAreNotRefunds() {
        for category in FinanceCategory.incomeCategories {
            #expect(!TestSupport.tx(10, .income, category).isRefund)
        }
        #expect(!TestSupport.tx(10, .income, .clothing, transfer: true).isRefund)
        #expect(!TestSupport.tx(10, .expense, .clothing).isRefund)
    }

    @Test func refundLargerThanMonthSpendingStaysOutOfShares() {
        // Returning in October something bought in September.
        let all = [
            TestSupport.tx(80, .income, .clothing, 2026, 10, 2),
            TestSupport.tx(40, .expense, .supermarket, 2026, 10, 3)
        ]
        let october = TestSupport.date(2026, 10, 10)
        #expect(FinanceAnalytics.monthlyExpenses(all, month: october) == -40)
        #expect(FinanceAnalytics.expensesByCategory(all, month: october).map(\.category) == [.supermarket])
        let budget = Budget(category: .clothing, monthlyLimit: 100, month: october)
        #expect(FinanceAnalytics.budgetProgress(budgets: [budget], transactions: all, month: october).first?.spent == 0)
    }

    @Test func filterPutsRefundsWithSpending() {
        let all = [TestSupport.tx(900, .income, .salary), TestSupport.tx(20, .income, .shopping), TestSupport.tx(30, .expense, .shopping)]
        let month = TestSupport.date(2026, 9, 1)
        #expect(TransactionFilter(month: month, kind: .income).apply(to: all).count == 1)
        #expect(TransactionFilter(month: month, kind: .expense).apply(to: all).count == 2)
    }

    @Test func knownMerchantIncomeIsSuggestedAsRefund() {
        let prediction = TransactionCategorizer.categorize(description: "DEVOLUCION ZARA", amount: 25)
        #expect(FinanceCategory.refundCategories.contains(prediction.category))
        #expect(prediction.needsReview)
    }

    @Test func pickerOffersRefundCategoriesOnlyForIncome() {
        #expect(FinanceCategory.selectableCategories(for: .expense) == FinanceCategory.expenseCategories)
        #expect(FinanceCategory.selectableCategories(for: .income).contains(.clothing))
        #expect(FinanceCategory.clothing.pickerName(for: .expense) == FinanceCategory.clothing.displayName)
        #expect(FinanceCategory.clothing.pickerName(for: .income) != FinanceCategory.clothing.displayName)
        // Switching a draft to income still starts from a real income category.
        var draft = TransactionDraft()
        draft.category = .clothing
        draft.setType(.income)
        #expect(FinanceCategory.incomeCategories.contains(draft.category))
    }
}

@Suite("Loan instalments already charged")
struct ChargedInstalmentTests {
    let today = TestSupport.date(2026, 10, 10)

    @Test func importedInstalmentIsNotReservedTwice() {
        let loan = TestSupport.loan()   // 364 € due October 3
        let charge = TestSupport.tx(364, .expense, .loans, 2026, 10, 3, merchant: "Recibo préstamo")
        charge.source = .bankImport
        let input = SafeToSpendAnalytics.input(transactions: [charge], loans: [loan], recurring: [], savingsTarget: 0, today: today)
        #expect(input.upcomingDebtPayments == 0)
        #expect(input.availableThisMonth == -364)
    }

    @Test func unpaidInstalmentIsStillReserved() {
        let loan = TestSupport.loan()
        let unrelated = TestSupport.tx(364, .expense, .shopping, 2026, 10, 3)
        let input = SafeToSpendAnalytics.input(transactions: [unrelated], loans: [loan], recurring: [], savingsTarget: 0, today: today)
        #expect(input.upcomingDebtPayments == 364)
    }

    @Test func oneChargeSettlesOneLoan() {
        let a = TestSupport.loan(), b = TestSupport.loan()
        b.name = "Moto"
        let charge = TestSupport.tx(365, .expense, .loans, 2026, 10, 3, merchant: "Moto")
        let charged = LoanAnalytics.chargedInstalments([a, b], transactions: [charge], month: today)
        #expect(charged == [b.id])
    }

    @Test func confirmedRecurringLoanIsReservedOnce() {
        let loan = TestSupport.loan()
        let recurring = RecurringPayment(merchantKey: "PRESTAMO COCHE", name: "Préstamo", amount: 364, category: .loans, dayOfMonth: 25)
        let input = SafeToSpendAnalytics.input(transactions: [], loans: [loan], recurring: [recurring], savingsTarget: 0, today: today)
        #expect(input.upcomingDebtPayments == 364)
        #expect(input.upcomingRecurring == 0)
    }

    @Test func noReminderForChargedInstalment() {
        let loan = TestSupport.loan()
        loan.nextPaymentDate = TestSupport.date(2026, 10, 12)
        let charge = TestSupport.tx(364, .expense, .loans, 2026, 10, 9)
        let plan = NotificationPlanner.plan(budgets: [], loans: [loan], recurring: [], transactions: [charge],
                                            preferences: NotificationPreferences(), delivered: [], now: today)
        #expect(!plan.contains { $0.kind == .loan })
    }
}

@Suite("Smarter insights")
struct SmartInsightTests {
    @Test func monthInProgressIsComparedWithSameStretch() {
        // Last month: 100 by day 10, 400 in total. This month: 150 by day 10 → +50 %, not −62 %.
        let all = [
            TestSupport.tx(100, .expense, .leisure, 2026, 9, 5),
            TestSupport.tx(300, .expense, .leisure, 2026, 9, 25),
            TestSupport.tx(150, .expense, .leisure, 2026, 10, 8)
        ]
        let now = TestSupport.date(2026, 10, 10)
        let change = FinanceAnalytics.spendingChangeVsPreviousMonth(all, month: now, category: .leisure, throughDay: 10)
        #expect(change.map { abs($0 - 0.5) < 0.0001 } == true)
        // A tiny base would produce a meaningless percentage.
        #expect(FinanceAnalytics.spendingChangeVsPreviousMonth(all, month: now, category: .leisure, throughDay: 10, minimumBase: 120) == nil)

        let insights = InsightsEngine.generate(transactions: all, budgets: [], loanPayments: [],
                                               netWorth: NetWorthSummary(cash: 0, investments: 0, otherAssets: 0, debt: 0),
                                               safeToSpend: nil, recurringCandidates: [], now: now)
        #expect(insights.contains { $0.id == "increase-leisure" })
    }

    @Test func budgetPaceWarnsBeforeTheLimit() {
        // 150 of 300 spent by day 10 of a 31-day month → about 465 at this pace.
        let all = [TestSupport.tx(150, .expense, .eatingOut, 2026, 10, 4)]
        let now = TestSupport.date(2026, 10, 10)
        let budget = Budget(category: .eatingOut, monthlyLimit: 300, month: TestSupport.date(2026, 10, 1))
        let progress = FinanceAnalytics.budgetProgress(budgets: [budget], transactions: all, month: now)
        let risk = InsightsEngine.budgetAtRisk(progress, now: now)
        #expect(risk?.progress.category == .eatingOut)
        #expect(risk.map { abs($0.projected - 465) < 0.01 } == true)
        // Rent is fixed, not paced.
        let rent = Budget(category: .housing, monthlyLimit: 300, month: TestSupport.date(2026, 10, 1))
        let rentProgress = FinanceAnalytics.budgetProgress(budgets: [rent], transactions: [TestSupport.tx(150, .expense, .housing, 2026, 10, 1)], month: now)
        #expect(InsightsEngine.budgetAtRisk(rentProgress, now: now) == nil)
        // Too early in the month to extrapolate.
        #expect(InsightsEngine.budgetAtRisk(progress, now: TestSupport.date(2026, 10, 3)) == nil)
    }

    @Test func subscriptionsUseConfirmedMonthlyCost() {
        let netflix = RecurringPayment(merchantKey: "NETFLIX", name: "Netflix", amount: 12, category: .subscriptions, dayOfMonth: 20)
        let yearly = RecurringPayment(merchantKey: "ICLOUD", name: "iCloud", amount: 120, category: .subscriptions, dayOfMonth: 1)
        yearly.intervalMonths = 12
        let insights = InsightsEngine.generate(transactions: [], budgets: [], loanPayments: [],
                                               netWorth: NetWorthSummary(cash: 0, investments: 0, otherAssets: 0, debt: 0),
                                               safeToSpend: nil, recurringCandidates: [], confirmedRecurring: [netflix, yearly],
                                               now: TestSupport.date(2026, 10, 2))
        let text = insights.first { $0.id == "subscriptions" }?.text ?? ""
        #expect(text.contains(CurrencyFormatter.string(22)))
    }

    @Test func budgetDetailListsWhatTheBudgetCounts() {
        let october = TestSupport.date(2026, 10, 10)
        let split = TestSupport.tx(100, .expense, .supermarket, 2026, 10, 2)
        split.splits = [TransactionSplit(category: .eatingOut, amount: 30)]
        let transfer = TestSupport.tx(50, .expense, .eatingOut, 2026, 10, 3, transfer: true)
        let refund = TestSupport.tx(10, .income, .eatingOut, 2026, 10, 4)
        let lastMonth = TestSupport.tx(20, .expense, .eatingOut, 2026, 9, 30)
        let items = FinanceAnalytics.budgetTransactions([split, transfer, refund, lastMonth], category: .eatingOut, month: october)
        #expect(Set(items.map(\.id)) == [split.id, refund.id])
    }
}
