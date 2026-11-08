import Foundation
import Testing
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Recurring workbench")
struct RecurringWorkbenchTests {
    @Test func futureForecastSeparatesMissingPastCharges() {
        let payment = RecurringPayment(merchantKey: "GYM", name: "Gym", amount: 30, category: .subscriptions, dayOfMonth: 4)
        let now = TestSupport.date(2026, 10, 20)
        let forecast = RecurringAnalytics.forecast(confirmed: [payment], transactions: [], within: 30, now: now)
        #expect(forecast.count == 1)
        #expect(Calendar.current.component(.month, from: forecast[0].date) == 11)
        #expect(RecurringAnalytics.schedule(confirmed: [payment], transactions: [], now: now)[0].isOverdue)
    }

    @Test func thirtyDaysCanIncludeTwoOccurrencesWithDistinctIDs() {
        let payment = RecurringPayment(merchantKey: "GYM", name: "Gym", amount: 30, category: .subscriptions, dayOfMonth: 28)
        let forecast = RecurringAnalytics.forecast(confirmed: [payment], transactions: [], within: 30, now: TestSupport.date(2026, 2, 28))
        #expect(forecast.count == 2)
        #expect(Set(forecast.map(\.id)).count == 2)
        let paid = TestSupport.tx(30, .expense, .subscriptions, 2026, 2, 28, merchant: "GYM")
        #expect(RecurringAnalytics.forecast(confirmed: [payment], transactions: [paid], within: 30, now: TestSupport.date(2026, 2, 28)).count == 1)
    }

    @Test func annualForecastClampsDateAndSkipsNonDueMonths() {
        let payment = RecurringPayment(merchantKey: "INSURER", name: "Insurance", amount: 600, category: .insurance, dayOfMonth: 31)
        payment.intervalMonths = 12; payment.monthOfYear = 2
        let forecast = RecurringAnalytics.forecast(confirmed: [payment], transactions: [], within: 30, now: TestSupport.date(2026, 2, 1))
        #expect(forecast.count == 1)
        #expect(Calendar.current.component(.day, from: forecast[0].date) == 28)
        #expect(RecurringAnalytics.forecast(confirmed: [payment], transactions: [], within: 30, now: TestSupport.date(2026, 3, 1)).isEmpty)
    }

    @Test func reviewUsesLatestRealExpenseAndIgnoresTransfersFutureAndStaleCharges() {
        let payment = RecurringPayment(merchantKey: "GYM", name: "Gym", amount: 30, category: .subscriptions, dayOfMonth: 4)
        let now = TestSupport.date(2026, 10, 20)
        let old = TestSupport.tx(35, .expense, .subscriptions, 2026, 9, 4, merchant: "GYM")
        let latest = TestSupport.tx(32, .expense, .subscriptions, 2026, 10, 4, merchant: "GYM")
        let transfer = TestSupport.tx(100, .expense, .subscriptions, 2026, 10, 5, transfer: true, merchant: "GYM")
        let future = TestSupport.tx(100, .expense, .subscriptions, 2026, 11, 4, merchant: "GYM")
        let review = RecurringAnalytics.amountReviews(confirmed: [payment], transactions: [old, latest, transfer, future], now: now)
        #expect(review.count == 1)
        #expect(review.first?.observedAmount == 32)
        #expect(payment.amount == 30)
        latest.amount = 30
        #expect(RecurringAnalytics.amountReviews(confirmed: [payment], transactions: [old, latest], now: now).isEmpty)
        #expect(RecurringAnalytics.amountReviews(confirmed: [payment], transactions: [TestSupport.tx(99, .expense, .subscriptions, 2025, 10, 4, merchant: "GYM")], now: now).isEmpty)
    }
}
