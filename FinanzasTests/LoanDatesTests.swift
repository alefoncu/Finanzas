import Testing
import Foundation
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Loan dates")
struct LoanDatesTests {
    private func loan(balance: Double, payment: Double, rate: Double = 0, due: Date = TestSupport.date(2026, 11, 3), confirmed: Bool = true) -> Loan {
        let l = Loan(name: "L", lender: "B", originalPrincipal: 10_000, currentBalance: balance, annualInterestRate: rate,
                     monthlyPayment: payment, startDate: TestSupport.date(2025, 1, 1), termMonths: 60, nextPaymentDate: due)
        l.nextPaymentConfirmed = confirmed
        return l
    }

    @Test func debtFreeDateIsTheLatestPayoff() throws {
        let short = loan(balance: 300, payment: 100)     // 3 payments → Jan 3 2027
        let long = loan(balance: 1200, payment: 100)     // 12 payments → Oct 3 2027
        let date = try #require(LoanAnalytics.debtFreeDate([short, long]))
        #expect(date == LoanAnalytics.estimatedPayoffDate(long))
        #expect(date > LoanAnalytics.estimatedPayoffDate(short)!)
    }

    @Test func noDateWhenAnythingIsUnknownOrNothingIsOwed() {
        #expect(LoanAnalytics.debtFreeDate([]) == nil)
        #expect(LoanAnalytics.debtFreeDate([loan(balance: 0, payment: 100)]) == nil)
        // A payment below the monthly interest never repays: the combined date would be invented.
        #expect(LoanAnalytics.debtFreeDate([loan(balance: 1000, payment: 100), loan(balance: 100_000, payment: 10, rate: 12)]) == nil)
    }

    @Test func countsCalendarDaysToTheNextPayment() {
        let now = TestSupport.date(2026, 10, 30)
        #expect(LoanAnalytics.daysUntilNextPayment(loan(balance: 500, payment: 100, due: TestSupport.date(2026, 11, 3)), now: now) == 4)
        #expect(LoanAnalytics.daysUntilNextPayment(loan(balance: 500, payment: 100, due: TestSupport.date(2026, 10, 30)), now: now) == 0)
        #expect(LoanAnalytics.daysUntilNextPayment(loan(balance: 500, payment: 100, due: TestSupport.date(2026, 10, 28)), now: now) == -2)
        #expect(LoanAnalytics.daysUntilNextPayment(loan(balance: 500, payment: 100, confirmed: false), now: now) == nil)
        #expect(LoanAnalytics.daysUntilNextPayment(loan(balance: 0, payment: 100), now: now) == nil)
    }
}
