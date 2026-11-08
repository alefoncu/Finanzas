import Testing
import Foundation
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Month comparison")
struct MonthComparisonTests {
    private func sample() -> [FinanceTransaction] {
        [
            // September: full month
            TestSupport.tx(2000, .income, .salary, 2026, 9, 1),
            TestSupport.tx(300, .expense, .supermarket, 2026, 9, 5),
            TestSupport.tx(100, .expense, .leisure, 2026, 9, 10),
            TestSupport.tx(500, .expense, .housing, 2026, 9, 28),   // after the cut-off day: not compared
            // October up to the 12th
            TestSupport.tx(2100, .income, .salary, 2026, 10, 1),
            TestSupport.tx(150, .expense, .supermarket, 2026, 10, 4),
            TestSupport.tx(220, .expense, .leisure, 2026, 10, 9),
            TestSupport.tx(400, .expense, .shopping, 2026, 10, 11),
            TestSupport.tx(50, .expense, .transport, 2026, 10, 20, transfer: true),   // own transfer: ignored
        ]
    }

    @Test func comparesTheSameStretchOfBothMonths() throws {
        let c = try #require(MonthComparisonAnalytics.make(transactions: sample(), now: TestSupport.date(2026, 10, 12)))
        #expect(c.throughDay == 12)
        #expect(c.previousExpenses == 400 && c.currentExpenses == 770)
        #expect(c.previousIncome == 2000 && c.currentIncome == 2100)
        #expect(c.expensesDelta == 370)
        #expect(abs((c.expensesRelative ?? 0) - 0.925) < 0.0001)
        #expect(c.netDelta == -270)
    }

    @Test func listsTheBiggestMovesInEachDirection() throws {
        let c = try #require(MonthComparisonAnalytics.make(transactions: sample(), now: TestSupport.date(2026, 10, 12)))
        #expect(c.increases.map(\.category) == [.shopping, .leisure])
        #expect(c.increases.first?.delta == 400)
        #expect(c.decreases.map(\.category) == [.supermarket])
        #expect(c.decreases.first?.delta == -150)
        #expect(c.decreases.first?.relative == -0.5)
    }

    @Test func nothingToCompareWithoutAPreviousMonth() {
        let onlyThisMonth = [TestSupport.tx(10, .expense, .shopping, 2026, 10, 3)]
        #expect(MonthComparisonAnalytics.make(transactions: onlyThisMonth, now: TestSupport.date(2026, 10, 12)) == nil)
    }

    @Test func tinyDifferencesAreNotReported() throws {
        let txs = [TestSupport.tx(100, .expense, .shopping, 2026, 9, 3), TestSupport.tx(103, .expense, .shopping, 2026, 10, 3)]
        let c = try #require(MonthComparisonAnalytics.make(transactions: txs, now: TestSupport.date(2026, 10, 12)))
        #expect(c.increases.isEmpty && c.decreases.isEmpty)
    }

    @Test func lastDayOfALongMonthTakesAllOfAShortOne() throws {
        let txs = [TestSupport.tx(80, .expense, .shopping, 2026, 9, 30), TestSupport.tx(90, .expense, .shopping, 2026, 10, 31)]
        let c = try #require(MonthComparisonAnalytics.make(transactions: txs, now: TestSupport.date(2026, 10, 31)))
        #expect(c.previousExpenses == 80 && c.currentExpenses == 90)
    }
}
