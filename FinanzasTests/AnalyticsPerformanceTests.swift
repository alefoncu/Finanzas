import Foundation
import Testing
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Analytics performance regressions")
struct AnalyticsPerformanceTests {
    @Test func compactSnapshotPreservesDisplayedFigures() {
        let now = TestSupport.date(2026, 10, 9)
        let all = [TestSupport.tx(2000, .income, .salary, 2026, 9, 28),
                   TestSupport.tx(80, .expense, .supermarket, 2026, 10, 5),
                   TestSupport.tx(500, .expense, .transfers, 2026, 10, 3, transfer: true),
                   TestSupport.tx(30, .expense, .subscriptions, 2026, 9, 1, merchant: "Netflix")]
        let budgets = [Budget(category: .supermarket, monthlyLimit: 100, month: now)]
        let recurring = [RecurringPayment(merchantKey: "NETFLIX", name: "Netflix", amount: 30, category: .subscriptions, dayOfMonth: 20)]
        func snapshot(details: Bool) -> DashboardSnapshot {
            DashboardSnapshot.make(transactions: all, budgets: budgets, loans: [], loanPayments: [], positions: [],
                                   recurring: recurring, openingBalance: 0, savingsTarget: 100, now: now, includeDetails: details)
        }
        let full = snapshot(details: true), compact = snapshot(details: false)
        #expect(compact.income == full.income)
        #expect(compact.expenses == full.expenses)
        #expect(compact.available == full.available)
        #expect(compact.budgets == full.budgets)
        #expect(compact.safeToSpend == full.safeToSpend)
        #expect(compact.history.isEmpty && compact.insights.isEmpty)
    }

    @Test func scheduleMatchesLegacyKeysAndIgnoresOtherMonthsAndUsageCredits() {
        let now = TestSupport.date(2026, 10, 9)
        let all = [TestSupport.tx(18, .expense, .subscriptions, 2026, 10, 2, merchant: "NETFLIX ES"),
                   TestSupport.tx(30, .expense, .subscriptions, 2026, 9, 2, merchant: "Spotify"),
                   TestSupport.tx(20, .expense, .subscriptions, 2026, 10, 2, merchant: "OPENAI API CREDIT"),
                   TestSupport.tx(50, .expense, .transfers, 2026, 10, 2, transfer: true, merchant: "Revolut")]
        let keys = ["NETFLIX", "NETFLIX ES", "SPOTIFY", "OPENAI API CREDIT", "REVOLUT"]
        let payments = keys.map { RecurringPayment(merchantKey: $0, name: $0, amount: 20, category: .subscriptions, dayOfMonth: 2) }
        let result = RecurringAnalytics.schedule(confirmed: payments, transactions: all, now: now)
        for charge in result {
            let paid = RecurringAnalytics.isPaid(charge.payment, in: all, month: now)
            #expect(Calendar.current.component(.month, from: charge.date) == (paid ? 11 : 10))
            #expect(charge.isOverdue == !paid)
        }
    }

    @Test func syntheticScheduleBenchmark() {
        // Synthetic data only. Verify the old paid/unpaid results as well as reporting time.
        let now = TestSupport.date(2026, 10, 9)
        var all = (0..<400).map { TestSupport.tx(10, .expense, .supermarket, 2026, 9, 2, merchant: "LOCAL SHOP \($0)") }
        all.append(TestSupport.tx(18, .expense, .subscriptions, 2026, 10, 2, merchant: "Netflix"))
        let payments = (0..<8).map { RecurringPayment(merchantKey: $0 == 0 ? "NETFLIX" : "UNPAID \($0)", name: "Payment \($0)", amount: 20, category: .subscriptions, dayOfMonth: 2) }
        let clock = ContinuousClock()
        var expected: [Bool] = []
        let before = clock.measure {
            expected = payments.map { payment in
                all.contains { RecurringDetector.isEligibleExpense($0) && Calendar.current.isDate($0.date, inSameMonthAs: now) && RecurringDetector.matches($0, key: payment.merchantKey) }
            }
        }
        var schedule: [UpcomingCharge] = []
        let after = clock.measure { schedule = RecurringAnalytics.schedule(confirmed: payments, transactions: all, now: now) }
        for (payment, paid) in zip(payments, expected) {
            let charge = schedule.first { $0.payment.id == payment.id }
            #expect(charge?.isOverdue == !paid)
        }
        print("Synthetic recurring schedule (401 movements, 8 payments): previous \(before), indexed \(after)")
    }
}
