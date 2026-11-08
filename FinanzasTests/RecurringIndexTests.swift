import Foundation
import Testing
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Recurring index regressions")
struct RecurringIndexTests {
    @Test func indexedResultsMatchPreviousImplementation() {
        let now = TestSupport.date(2026, 10, 9)
        var all = (0..<300).map {
            TestSupport.tx(Double(10 + $0 % 7), .expense, .supermarket, 2026, 9, 2, merchant: "LOCAL SHOP \($0)")
        }
        all += [
            TestSupport.tx(18, .expense, .subscriptions, 2026, 10, 2, merchant: "NETFLIX ES"),
            TestSupport.tx(25, .expense, .subscriptions, 2026, 10, 20, merchant: "Netflix"),
            TestSupport.tx(20, .expense, .subscriptions, 2026, 10, 2, merchant: "OPENAI API CREDIT"),
            TestSupport.tx(90, .expense, .transfers, 2026, 10, 2, transfer: true, merchant: "Revolut"),
            TestSupport.tx(200, .expense, .insurance, 2025, 11, 1, merchant: "SEGURO CASA")
        ]
        let payments = ["NETFLIX", "NETFLIX ES", "OPENAI API CREDIT", "REVOLUT", "UNPAID", "SEGURO CASA"].map {
            RecurringPayment(merchantKey: $0, name: $0, amount: 15, category: .subscriptions, dayOfMonth: 15)
        }
        payments.last?.intervalMonths = 12
        payments.last?.monthOfYear = 11
        let clock = ContinuousClock()
        var before: [RecurringAmountReview] = []
        let oldTime = clock.measure { before = LegacyRecurringAnalytics.amountReviews(confirmed: payments, transactions: all, now: now) }
        var after: [RecurringAmountReview] = []
        let newTime = clock.measure { after = RecurringAnalytics.amountReviews(confirmed: payments, transactions: all, now: now) }
        #expect(before.map(\.id) == after.map(\.id))
        #expect(before.map(\.observedAmount) == after.map(\.observedAmount))
        #expect(before.map(\.observedDate) == after.map(\.observedDate))
        for days in [0, 30, 65, 400] {
            let expected = LegacyRecurringAnalytics.forecast(confirmed: payments, transactions: all, within: days, now: now)
            let actual = RecurringAnalytics.forecast(confirmed: payments, transactions: all, within: days, now: now)
            #expect(expected.map(\.id) == actual.map(\.id))
        }
        // A subsequent edit must be visible without clearing any process-wide cache.
        all[300].amount = 99
        let edited = RecurringAnalytics.amountReviews(confirmed: payments, transactions: all, now: now)
        #expect(edited.first { $0.payment.merchantKey == "NETFLIX" }?.observedAmount == 99)
        print("Synthetic amount reviews (305 movements, 6 payments): previous \(oldTime), indexed \(newTime)")
    }
}

private enum LegacyRecurringAnalytics {
    /// Future cash requirements only. Missing past charges are a separate review queue,
    /// never silently added to this forecast. Uses the confirmed amount, not an inferred price.
    static func forecast(confirmed: [RecurringPayment], transactions: [FinanceTransaction],
                         within days: Int, now: Date = Date(), calendar: Calendar = .current) -> [RecurringForecastCharge] {
        guard days >= 0 else { return [] }
        let today = calendar.startOfDay(for: now)
        let limit = calendar.date(byAdding: .day, value: days, to: today) ?? today
        var result: [RecurringForecastCharge] = []
        for payment in confirmed {
            var month = calendar.startOfMonth(for: today)
            while month <= limit {
                let monthNumber = calendar.component(.month, from: month)
                let anchor = min(max(payment.monthOfYear, 1), 12)
                let due = RecurringAnalytics.date(day: payment.dayOfMonth, inMonthOf: month, calendar: calendar)
                if (monthNumber - anchor) % payment.frequencyMonths == 0,
                   due >= today, due <= limit,
                   !RecurringAnalytics.isPaid(payment, in: transactions.filter { $0.date <= now }, month: month, calendar: calendar) {
                    result.append(RecurringForecastCharge(payment: payment, date: due))
                }
                month = calendar.addingMonths(1, to: month)
            }
        }
        return result.sorted { ($0.date, $0.payment.name) < ($1.date, $1.payment.name) }
    }

    /// Recent matching charges whose amount differs from the user's plan. This is
    /// evidence to review (e.g. a variable bill), not proof of a price increase.
    static func amountReviews(confirmed: [RecurringPayment], transactions: [FinanceTransaction],
                              now: Date = Date(), calendar: Calendar = .current) -> [RecurringAmountReview] {
        confirmed.compactMap { payment in
            let cutoff = calendar.date(byAdding: .month, value: -max(3, payment.frequencyMonths + 1), to: now) ?? now
            guard let latest = transactions.filter({
                $0.date <= now && $0.date >= cutoff && RecurringDetector.isEligibleExpense($0)
                    && RecurringDetector.matches($0, key: payment.merchantKey)
            }).max(by: { $0.date < $1.date }), abs(latest.amount - payment.amount) > 0.02 else { return nil }
            return RecurringAmountReview(payment: payment, observedAmount: latest.amount, observedDate: latest.date)
        }.sorted { abs($0.observedAmount - $0.payment.amount) > abs($1.observedAmount - $1.payment.amount) }
    }
}
