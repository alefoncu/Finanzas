import Foundation

/// One dated payment the user already knows about.
struct UpcomingItem: Identifiable, Equatable {
    enum Kind: Equatable { case recurring, loan }
    let id: String
    let title: String
    let date: Date
    let amount: Double
    let kind: Kind
    var isOverdue = false
}

/// Recurring payments and loan instalments in one agenda, counted the same way as "safe to spend".
enum UpcomingAnalytics {
    static func items(
        recurring: [RecurringPayment], loans: [Loan], transactions: [FinanceTransaction],
        within days: Int, now: Date = Date(), calendar: Calendar = .current
    ) -> [UpcomingItem] {
        let today = calendar.startOfDay(for: now)
        guard let limit = calendar.date(byAdding: .day, value: days, to: today) else { return [] }
        let active = loans.filter(\.isActive)
        // A loan instalment also confirmed as a recurring payment is listed once, as debt.
        let recurringOnly = recurring.filter { payment in
            !(payment.category == .loans && active.contains { LoanAnalytics.isInstalmentAmount(payment.amount, of: $0) })
        }
        var items = RecurringAnalytics.forecast(confirmed: recurringOnly, transactions: transactions, within: days, now: now, calendar: calendar)
            .map { UpcomingItem(id: $0.id, title: $0.payment.name, date: $0.date, amount: $0.payment.amount, kind: .recurring) }

        let charged = LoanAnalytics.chargedInstalments(loans, transactions: transactions, month: today, calendar: calendar)
        items += active
            .filter { $0.nextPaymentConfirmed && $0.nextPaymentDate <= limit && !charged.contains($0.id) }
            .map {
                UpcomingItem(id: $0.id.uuidString, title: $0.name, date: $0.nextPaymentDate,
                             amount: LoanAnalytics.nextInstalment($0), kind: .loan,
                             isOverdue: calendar.startOfDay(for: $0.nextPaymentDate) < today)
            }
        return items.sorted { ($0.date, $0.title) < ($1.date, $1.title) }
    }
}
