import Testing
import Foundation
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Finance analytics")
struct AnalyticsTests {
    let sept = TestSupport.date(2026, 9, 15)
    var sample: [FinanceTransaction] {
        [
            TestSupport.tx(2850, .income, .salary, 2026, 9, 1),
            TestSupport.tx(650, .expense, .housing, 2026, 9, 2),
            TestSupport.tx(250, .expense, .supermarket, 2026, 9, 4),
            TestSupport.tx(100, .expense, .supermarket, 2026, 9, 9),
            TestSupport.tx(420, .expense, .eatingOut, 2026, 8, 20),
            TestSupport.tx(2850, .income, .salary, 2026, 8, 1)
        ]
    }

    @Test func monthlyIncomeAndExpenses() {
        #expect(FinanceAnalytics.monthlyIncome(sample, month: sept) == 2850)
        #expect(FinanceAnalytics.monthlyExpenses(sample, month: sept) == 1000)
        #expect(FinanceAnalytics.availableBalance(sample, month: sept) == 1850)
    }

    @Test func expensesByCategoryHasShares() {
        let result = FinanceAnalytics.expensesByCategory(sample, month: sept)
        #expect(result.first?.category == .housing)
        #expect(abs(result.map(\.share).reduce(0, +) - 1) < 1e-9)
        #expect(result.first { $0.category == .supermarket }?.amount == 350)
    }

    @Test func monthlyHistoryCoversSixMonths() {
        let history = FinanceAnalytics.monthlyHistory(sample, months: 6, endingAt: sept)
        #expect(history.count == 6)
        #expect(history.last?.expenses == 1000)
        #expect(history.first { Calendar.current.component(.month, from: $0.month) == 8 }?.expenses == 420)
    }

    @Test func spendingChangeVsPreviousMonth() throws {
        let change = try #require(FinanceAnalytics.spendingChangeVsPreviousMonth(sample, month: sept))
        #expect(abs(change - (1000.0 - 420) / 420) < 1e-9)
        #expect(FinanceAnalytics.spendingChangeVsPreviousMonth(sample, month: TestSupport.date(2026, 8, 5)) == nil)
    }

    @Test func budgetPercentageAndCarryOver() throws {
        let budget = Budget(category: .supermarket, monthlyLimit: 500, month: TestSupport.date(2026, 7, 1))
        let progress = FinanceAnalytics.budgetProgress(budgets: [budget], transactions: sample, month: sept)
        let item = try #require(progress.first)
        #expect(item.spent == 350)
        #expect(abs(item.fraction - 0.7) < 1e-9)
        #expect(item.remaining == 150)
        #expect(!item.isOver)
    }

    @Test func budgetOverrunIsFlagged() throws {
        let budget = Budget(category: .supermarket, monthlyLimit: 300, month: TestSupport.date(2026, 9, 1))
        let item = try #require(FinanceAnalytics.budgetProgress(budgets: [budget], transactions: sample, month: sept).first)
        #expect(item.isOver)
        #expect(item.fraction > 1)
    }

    @Test func removedBudgetDoesNotCarryOver() {
        let old = Budget(category: .supermarket, monthlyLimit: 500, month: TestSupport.date(2026, 5, 1))
        let removed = Budget(category: .supermarket, monthlyLimit: 0, month: TestSupport.date(2026, 8, 1))
        #expect(FinanceAnalytics.effectiveBudgets([old, removed], month: sept).isEmpty)
    }

    @Test func internalTransfersAreNeverIncomeOrExpenses() {
        let all = sample + [
            TestSupport.tx(1000, .expense, .transfers, 2026, 9, 5, transfer: true),
            TestSupport.tx(1000, .income, .transfers, 2026, 9, 5, transfer: true)
        ]
        #expect(FinanceAnalytics.monthlyIncome(all, month: sept) == 2850)
        #expect(FinanceAnalytics.monthlyExpenses(all, month: sept) == 1000)
        #expect(FinanceAnalytics.expensesByCategory(all, month: sept).contains { $0.category == .transfers } == false)
        #expect(FinanceAnalytics.internalTransferVolume(all, month: sept) == 1000)
        #expect(FinanceAnalytics.cashBalance(all) == FinanceAnalytics.cashBalance(sample))
    }

    @Test func cashBalanceUsesOpeningBalance() {
        #expect(FinanceAnalytics.cashBalance(sample, openingBalance: 100) == 100 + 2850 - 650 - 250 - 100 - 420 + 2850)
    }

    @Test func remainingDays() {
        #expect(FinanceAnalytics.remainingDaysInMonth(asOf: TestSupport.date(2026, 9, 30)) == 1)
        #expect(FinanceAnalytics.remainingDaysInMonth(asOf: TestSupport.date(2026, 9, 1)) == 30)
    }
}

@Suite("Loans")
struct LoanTests {
    @Test func remainingTermMatchesAmortisation() throws {
        // 10,000 at 12 % (1 %/month), 500/month → n = -ln(1 - 100/500)/ln(1.01) ≈ 22.43 → 23
        let months = try #require(LoanAnalytics.estimatedMonthsRemaining(balance: 10_000, annualPercent: 12, payment: 500))
        #expect(months == 23)
        #expect(LoanAnalytics.estimatedMonthsRemaining(balance: 1200, annualPercent: 0, payment: 100) == 12)
    }

    @Test func paymentBelowInterestNeverRepays() {
        #expect(LoanAnalytics.estimatedMonthsRemaining(balance: 10_000, annualPercent: 12, payment: 100) == nil)
        #expect(LoanAnalytics.estimatedMonthsRemaining(balance: 10_000, annualPercent: 12, payment: 0) == nil)
    }

    @Test func weightedRateAndTotals() {
        let a = TestSupport.loan(balance: 6_000, rate: 3, payment: 300)
        let b = TestSupport.loan(balance: 2_000, rate: 7, payment: 100)
        #expect(abs(LoanAnalytics.weightedAverageInterestRate([a, b]) - 4) < 1e-9)
        #expect(LoanAnalytics.totalDebt([a, b]) == 8_000)
        #expect(LoanAnalytics.totalMonthlyPayments([a, b]) == 400)
    }

    @Test func paidLoansAreIgnored() {
        let paid = TestSupport.loan(balance: 0)
        #expect(LoanAnalytics.totalDebt([paid]) == 0)
        #expect(LoanAnalytics.weightedAverageInterestRate([paid]) == 0)
    }

    @Test func percentagePaid() {
        let loan = TestSupport.loan(balance: 3_750, original: 15_000)
        #expect(abs(LoanAnalytics.percentagePaid(loan) - 0.75) < 1e-9)
        #expect(LoanAnalytics.principalPaid(loan) == 11_250)
    }

    @Test func paymentSplitsInterestAndPrincipal() {
        let split = LoanAnalytics.splitPayment(balance: 10_000, annualPercent: 12, payment: 500)
        #expect(abs(split.interest - 100) < 1e-9)
        #expect(abs(split.principal - 400) < 1e-9)
    }

    @Test func scheduleEndsAtZeroAndExtraSavesInterest() throws {
        let loan = TestSupport.loan(balance: 10_000, rate: 12, payment: 500)
        let schedule = LoanAnalytics.amortizationSchedule(balance: 10_000, annualPercent: 12, payment: 500, firstPayment: loan.nextPaymentDate)
        #expect(schedule.last?.balance == 0)
        #expect(schedule.count == 23)
        let sim = try #require(LoanAnalytics.simulateExtraMonthly(loan, extraMonthly: 200))
        #expect(sim.monthsSaved > 0)
        #expect(sim.interestSaved > 0)
    }
}

@Suite("Investments & net worth")
struct InvestmentTests {
    func apple() -> InvestmentPosition {
        InvestmentPosition(symbol: "AAPL", name: "Apple", assetType: .stock, quantity: 10, averagePurchasePrice: 150, currentPrice: 200,
                           currencyCode: "USD", averageFXRateToEUR: 0.90, currentFXRateToEUR: 0.80)
    }
    func etf() -> InvestmentPosition {
        InvestmentPosition(symbol: "VWCE", name: "Vanguard", assetType: .etf, quantity: 100, averagePurchasePrice: 100, currentPrice: 110)
    }

    @Test func nativeAndEURValues() {
        let p = apple()
        #expect(p.investedCapitalNative == 1_500)
        #expect(p.currentValueNative == 2_000)
        #expect(abs(p.investedCapitalEUR - 1_350) < 1e-9)
        #expect(abs(p.currentValueEUR - 1_600) < 1e-9)
        #expect(abs(p.unrealizedGainEUR - 250) < 1e-9)
        #expect(abs(p.returnPercentage - 250.0 / 1_350) < 1e-9)
    }

    @Test func portfolioTotalsConvertToEUR() {
        let positions = [apple(), etf()]
        #expect(abs(InvestmentAnalytics.portfolioValueEUR(positions) - 12_600) < 1e-9)
        #expect(abs(InvestmentAnalytics.investedCapitalEUR(positions) - 11_350) < 1e-9)
        #expect(abs(InvestmentAnalytics.returnPercentage(positions) - 1_250.0 / 11_350) < 1e-9)
        #expect(InvestmentAnalytics.largestPosition(positions)?.symbol == "VWCE")
    }

    @Test func allocationSumsToOne() {
        let slices = InvestmentAnalytics.allocationByAsset([apple(), etf()])
        #expect(abs(slices.map(\.share).reduce(0, +) - 1) < 1e-9)
        #expect(InvestmentAnalytics.allocationByAssetType([apple(), etf()]).count == 2)
        #expect(InvestmentAnalytics.portfolioConcentration([apple(), etf()]).topShare > 0.8)
    }

    @Test func emptyPortfolioIsSafe() {
        #expect(InvestmentAnalytics.returnPercentage([]) == 0)
        #expect(InvestmentAnalytics.allocationByAsset([]).isEmpty)
    }

    @Test func netWorthNeverMixesPortfolioIntoCash() {
        let summary = NetWorthAnalytics.summary(cash: 12_430, positions: [etf()], loans: [TestSupport.loan(balance: 8_960)])
        #expect(summary.cash == 12_430)
        #expect(summary.investments == 11_000)
        #expect(summary.totalAssets == 23_430)
        #expect(summary.netWorth == 23_430 - 8_960)
    }

    @Test func ledgerDerivesAverageCostAndRealisedGain() {
        func trade(_ type: InvestmentTransactionType, _ q: Double, _ price: Double, _ day: Int) -> InvestmentTransaction {
            InvestmentTransaction(positionID: nil, symbol: "X", date: TestSupport.date(2026, 1, day), type: type, quantity: q, price: price, currencyCode: "EUR", fxRateToEUR: 1)
        }
        let state = PositionLedger.derive(from: [trade(.buy, 10, 100, 1), trade(.buy, 10, 120, 2), trade(.sell, 5, 130, 3)])
        #expect(state.quantity == 15)
        #expect(abs(state.averagePrice - 110) < 1e-9)
        #expect(abs(state.realizedGainNative - 100) < 1e-9)
    }
}

@Suite("Safe to spend")
struct SafeToSpendTests {
    @Test func deterministicFormula() {
        let input = SafeToSpendInput(
            availableThisMonth: 1_430, today: TestSupport.date(2026, 9, 20),
            upcomingRecurring: 30, upcomingDebtPayments: 100, savingsTarget: 0, variableSpendToDate: 380
        )
        let result = SafeToSpendAnalytics.compute(input)
        #expect(result.remainingDays == 11)
        #expect(result.spendablePool == 1_300)
        #expect(abs(result.perDay - 1_300.0 / 11) < 1e-9)
        #expect(abs(result.paceDailySpend - 19) < 1e-9)
        #expect(abs(result.projectedEndBalance - (1_300 - 19 * 11)) < 1e-9)
    }

    @Test func overCommittedNeverGoesNegative() {
        let input = SafeToSpendInput(availableThisMonth: 100, today: TestSupport.date(2026, 9, 10), upcomingDebtPayments: 500)
        let result = SafeToSpendAnalytics.compute(input)
        #expect(result.perDay == 0)
        #expect(result.isOverCommitted)
    }

    @Test func savingsTargetIsReservedAndInvestmentsAreNotInvolved() {
        let input = SafeToSpendInput(availableThisMonth: 1_000, today: TestSupport.date(2026, 9, 30), savingsTarget: 300, savedThisMonth: 100)
        let result = SafeToSpendAnalytics.compute(input)
        #expect(result.remainingSavingsTarget == 200)
        #expect(result.spendablePool == 800)
        #expect(result.perDay == 800)
    }

    @Test func inputIgnoresInternalTransfers() {
        let all = [
            TestSupport.tx(2000, .income, .salary, 2026, 9, 1),
            TestSupport.tx(500, .expense, .transfers, 2026, 9, 2, transfer: true),
            TestSupport.tx(300, .expense, .supermarket, 2026, 9, 3)
        ]
        let input = SafeToSpendAnalytics.input(transactions: all, loans: [], recurring: [], savingsTarget: 0, today: TestSupport.date(2026, 9, 10))
        #expect(input.availableThisMonth == 1_700)
        #expect(input.variableSpendToDate == 300)
    }
}
