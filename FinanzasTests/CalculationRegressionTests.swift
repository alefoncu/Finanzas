import Testing
import Foundation
import SwiftData
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Calculation regressions")
struct CalculationRegressionTests {

    @Test func paymentBelowInterestNeverChargesMoreThanPaid() {
        let split = LoanAnalytics.splitPayment(balance: 100_000, annualPercent: 6, payment: 100)
        #expect(split.interest == 100 && split.principal == 0)
    }

    @Test func exactTermHasNoPhantomMonth() {
        // 1200 at 0 % paid 100/month is exactly 12 payments.
        #expect(LoanAnalytics.estimatedMonthsRemaining(balance: 1200, annualPercent: 0, payment: 100) == 12)
        let r = LoanAnalytics.monthlyRate(annualPercent: 6)
        let payment = 1000 * r / (1 - pow(1 + r, -24))
        #expect(LoanAnalytics.estimatedMonthsRemaining(balance: 1000, annualPercent: 6, payment: payment) == 24)
    }

    @Test func sameDaySaleAfterBuyIsNotOversell() {
        let day = TestSupport.date(2026, 5, 1)
        let sell = InvestmentTransaction(positionID: nil, symbol: "X", date: day, type: .sell, quantity: 5, price: 12, currencyCode: "EUR", fxRateToEUR: 1)
        let buy = InvestmentTransaction(positionID: nil, symbol: "X", date: day, type: .buy, quantity: 10, price: 10, currencyCode: "EUR", fxRateToEUR: 1)
        let state = PositionLedger.derive(from: [sell, buy])
        #expect(!state.hadOversell && state.quantity == 5 && state.realizedGainNative == 10)
    }

    @Test func dayNetIgnoresOwnTransfers() {
        let group = DayGroup(day: TestSupport.date(2026, 9, 1), transactions: [
            TestSupport.tx(100, .expense, .supermarket, 2026, 9, 1),
            TestSupport.tx(300, .expense, .transfers, 2026, 9, 1, transfer: true)
        ])
        #expect(group.net == -100)
    }

    @Test func glued_letters_are_not_an_amount() {
        #expect(AmountParser.parse("12A34") == nil)
        #expect(AmountParser.parse("123,45 EUR") == 123.45)
        #expect(AmountParser.parse("€ 1.234,56") == 1234.56)
    }
}

@Suite("Calculation regressions II")
struct CalculationRegressionTests2 {
    @Test func dueDayIsRestoredAfterShortMonths() {
        let start = TestSupport.date(2026, 1, 31)
        let feb = LoanAnalytics.nextDueDate(after: start, startDate: start)
        #expect(Calendar.current.component(.day, from: feb) == 28)
        let mar = LoanAnalytics.nextDueDate(after: feb, startDate: start)
        #expect(Calendar.current.component(.day, from: mar) == 31)
        let other = LoanAnalytics.nextDueDate(after: TestSupport.date(2026, 3, 15), startDate: start)
        #expect(Calendar.current.component(.day, from: other) == 15)
    }

    @Test func overdueInstalmentCountsAsPending() {
        let loan = TestSupport.loan()
        loan.nextPaymentDate = TestSupport.date(2026, 9, 2)
        let input = SafeToSpendAnalytics.input(transactions: [], loans: [loan], recurring: [], savingsTarget: 0, today: TestSupport.date(2026, 9, 20))
        #expect(input.upcomingDebtPayments == 364)
    }

    @Test func columnDecimalHintUsesBalanceStyleSamples() {
        #expect(AmountParser.detectHint(samples: ["1.234", "0.125", "12345.678", "5.50"]) == .dot)
    }
}

@Suite("Calculation audit October 2026")
struct CalculationAuditTests {
    @Test func extremeLoanTermsCannotCrashOrReturnZeroPayments() {
        #expect(LoanAnalytics.estimatedMonthsRemaining(balance: 100, annualPercent: 0, payment: 1e-300) == nil)
        #expect(LoanAnalytics.estimatedMonthsRemaining(balance: .infinity, annualPercent: 0, payment: 100) == nil)
        #expect(LoanAnalytics.estimatedMonthsRemaining(balance: 100, annualPercent: 0, payment: 1e15) == 1)
        #expect(LoanAnalytics.amortizationSchedule(balance: 100, annualPercent: -12, payment: 10,
                                                  firstPayment: TestSupport.date(2026, 1, 1)).isEmpty)
    }

    @Test func priceHistoryRespectsPositionIdentity() {
        let position = InvestmentPosition(symbol: "X", name: "X", assetType: .stock, quantity: 1,
                                          averagePurchasePrice: 10, currentPrice: 12)
        let unrelated = InvestmentTransaction(positionID: UUID(), symbol: "X", date: TestSupport.date(2026, 1, 1),
                                               type: .buy, quantity: 1, price: 999, currencyCode: "EUR", fxRateToEUR: 1)
        let points = PriceHistory.points(for: position, entries: [], transactions: [unrelated])
        #expect(points.count == 1)
        #expect(points.first?.price == 12)
    }

    @Test func oversizedAmountsAndConversionsAreRejected() {
        #expect(AmountParser.parse(String(repeating: "9", count: 400)) == nil)
        var draft = TransactionDraft()
        draft.currencyCode = draft.baseCurrency == "USD" ? "EUR" : "USD"
        draft.amountText = String(repeating: "9", count: 200)
        draft.fxRateText = String(repeating: "9", count: 200)
        #expect(!draft.isValid)
    }

    @Test func finalInstalmentReservesPrincipalAndInterest() {
        let loan = TestSupport.loan(balance: 100, rate: 12, payment: 364)
        let input = SafeToSpendAnalytics.input(transactions: [], loans: [loan], recurring: [], savingsTarget: 0,
                                               today: TestSupport.date(2026, 10, 1))
        #expect(abs(input.upcomingDebtPayments - 101) < 1e-9)
    }

    @Test func truncatedScheduleIsNotAPayoffSimulation() {
        let loan = TestSupport.loan(balance: 2000, rate: 0, payment: 1)
        #expect(LoanAnalytics.simulateExtraMonthly(loan, extraMonthly: 1) == nil)
    }

    @Test func futureContributionsDoNotCompleteGoalsOrReports() {
        let now = TestSupport.date(2026, 10, 8)
        let goal = SavingsGoal(name: "Goal", targetAmount: 1000, startingAmount: 100)
        goal.createdAt = TestSupport.date(2026, 9, 1)
        let contributions = [
            GoalContribution(goalID: goal.id, amount: 200, date: TestSupport.date(2026, 10, 1)),
            GoalContribution(goalID: goal.id, amount: 800, date: TestSupport.date(2026, 11, 1))
        ]
        #expect(SavingsGoalAnalytics.saved(goal, contributions: contributions, now: now) == 300)
        let progress = SavingsGoalAnalytics.progress(goal, contributions: contributions, now: now)
        #expect(progress.saved == 300)
        #expect(progress.status != .completed)
        let report = ReportBuilder.make(period: .month(now), transactions: [], goals: [goal], contributions: contributions, now: now)
        #expect(report.goals.first?.saved == 300)
    }

    @Test func amortizationConservesPrincipalAcrossRatesAndTerms() {
        for rate in [0.0, 3.49, 12.0, 24.0] {
            for term in [1, 12, 120, 360] {
                let balance = 12345.67
                let r = LoanAnalytics.monthlyRate(annualPercent: rate)
                let payment = r == 0 ? balance / Double(term) : balance * r / (1 - pow(1 + r, -Double(term)))
                let rows = LoanAnalytics.amortizationSchedule(balance: balance, annualPercent: rate, payment: payment,
                                                             firstPayment: TestSupport.date(2026, 1, 31))
                #expect(rows.count == term)
                #expect(abs(rows.reduce(0) { $0 + $1.principal } - balance) < 0.005)
                #expect((rows.last?.balance ?? balance) <= 0.005)
                for row in rows {
                    #expect(abs(row.payment - row.principal - row.interest) < 1e-7)
                    #expect(row.principal >= 0 && row.interest >= 0 && row.balance >= 0)
                }
            }
        }
    }

    @Test func flowCategoriesBudgetsAndReportReconcile() {
        let now = TestSupport.date(2026, 10, 8)
        let expense = TestSupport.tx(100, .expense, .supermarket, 2026, 10, 1)
        expense.splits = [TransactionSplit(category: .housing, amount: 40)]
        let transactions = [expense,
            TestSupport.tx(1000, .income, .other, 2026, 10, 1),
            TestSupport.tx(500, .expense, .transfers, 2026, 10, 1, transfer: true),
            TestSupport.tx(500, .income, .transfers, 2026, 10, 1, transfer: true)]
        let categories = FinanceAnalytics.expensesByCategory(transactions, month: now)
        #expect(categories.reduce(0) { $0 + $1.amount } == 100)
        #expect(abs(categories.reduce(0) { $0 + $1.share } - 1) < 1e-9)
        #expect(FinanceAnalytics.cashBalance(transactions, openingBalance: 50) == 950)
        let report = ReportBuilder.make(period: .month(now), transactions: transactions, now: now)
        #expect(report.expenses == 100 && report.income == 1000 && report.net == 900)
        #expect(report.expenseCategories == categories)
    }
}

@Suite("Loan payment save failures")
struct LoanPaymentSaveFailureTests {
    private enum SaveFailure: Error { case unavailable }

    @Test(arguments: [false, true], [false, true])
    func failedSaveCanBeRetriedWithoutDoublePayment(isExtra: Bool, recordExpense: Bool) throws {
        let store = try StoreTestSupport.memory()
        let loan = TestSupport.loan()
        store.context.insert(loan)
        try store.context.save()
        let balance = loan.currentBalance
        let due = loan.nextPaymentDate
        let date = TestSupport.date(2026, 10, 22)
        #expect(throws: SaveFailure.unavailable) {
            try LoanPaymentService.register(loan: loan, amount: 100, date: date,
                isExtra: isExtra, recordAsExpense: recordExpense, context: store.context,
                save: { _ in throw SaveFailure.unavailable })
        }
        #expect(loan.currentBalance == balance)
        #expect(loan.nextPaymentDate == due)
        #expect(try store.context.fetchCount(FetchDescriptor<LoanPayment>()) == 0)
        #expect(try store.context.fetchCount(FetchDescriptor<FinanceTransaction>()) == 0)
        let payment = try LoanPaymentService.register(loan: loan, amount: 100, date: date,
            isExtra: isExtra, recordAsExpense: recordExpense, context: store.context)
        #expect(abs(loan.currentBalance - (balance - payment.principalAmount)) < 0.001)
        #expect(try store.context.fetchCount(FetchDescriptor<LoanPayment>()) == 1)
        #expect(try store.context.fetchCount(FetchDescriptor<FinanceTransaction>()) == (recordExpense ? 1 : 0))
    }
}
