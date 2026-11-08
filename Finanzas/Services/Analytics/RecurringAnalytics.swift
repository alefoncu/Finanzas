import Foundation

struct UpcomingCharge: Identifiable, Equatable {
    let payment: RecurringPayment
    let date: Date
    /// This month's charge has not shown up and its day has passed.
    let isOverdue: Bool
    var id: UUID { payment.id }
    static func == (lhs: UpcomingCharge, rhs: UpcomingCharge) -> Bool { lhs.payment.id == rhs.payment.id && lhs.date == rhs.date && lhs.isOverdue == rhs.isOverdue }
}

/// Costs and dates for the recurring payments the user confirmed.
enum RecurringAnalytics {

    /// `day` inside `month`, clamped to the month length (day 31 in February is the 28th / 29th).
    static func date(day: Int, inMonthOf month: Date, calendar: Calendar = .current) -> Date {
        let start = calendar.startOfMonth(for: month)
        let clamped = min(max(day, 1), calendar.daysInMonth(of: start))
        return calendar.date(byAdding: .day, value: clamped - 1, to: start) ?? start
    }

    /// The next time the payment is expected, today included.
    static func nextChargeDate(dayOfMonth: Int, now: Date = Date(), calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: now)
        let thisMonth = date(day: dayOfMonth, inMonthOf: now, calendar: calendar)
        if thisMonth >= today { return thisMonth }
        return date(day: dayOfMonth, inMonthOf: calendar.addingMonths(1, to: calendar.startOfMonth(for: now)), calendar: calendar)
    }

    static func isPaid(_ payment: RecurringPayment, in transactions: [FinanceTransaction], month: Date, calendar: Calendar = .current) -> Bool {
        transactions.contains {
            calendar.isDate($0.date, inSameMonthAs: month) && RecurringDetector.isEligibleExpense($0)
                && RecurringDetector.matches($0, key: payment.merchantKey)
        }
    }

    /// One entry per payment, soonest first. A payment already seen this month moves on to next month.
    static func schedule(
        confirmed: [RecurringPayment], transactions: [FinanceTransaction], now: Date = Date(), calendar: Calendar = .current
    ) -> [UpcomingCharge] {
        guard !confirmed.isEmpty else { return [] }
        let today = calendar.startOfDay(for: now)
        // Classify this month's charges once, rather than the whole history once
        // per confirmed payment. Keep both keys for payments confirmed with an older name.
        var paidKeys = Set<String>()
        for tx in transactions where calendar.isDate(tx.date, inSameMonthAs: now) && RecurringDetector.isEligibleExpense(tx) {
            paidKeys.insert(RecurringDetector.merchantKey(for: tx))
            let source = tx.merchantName.flatMap { $0.isEmpty ? nil : $0 } ?? tx.originalDescription ?? tx.note
            paidKeys.insert(TransactionFingerprint.normalize(source))
        }
        return confirmed.map { payment -> UpcomingCharge in
            let currentMonth = calendar.component(.month, from: now)
            let anchor = min(max(payment.monthOfYear, 1), 12)
            let offset = ((anchor - currentMonth) % payment.frequencyMonths + payment.frequencyMonths) % payment.frequencyMonths
            if offset > 0 {
                let due = date(day: payment.dayOfMonth, inMonthOf: calendar.addingMonths(offset, to: calendar.startOfMonth(for: now)), calendar: calendar)
                return UpcomingCharge(payment: payment, date: due, isOverdue: false)
            }
            if paidKeys.contains(payment.merchantKey) {
                let next = date(day: payment.dayOfMonth, inMonthOf: calendar.addingMonths(payment.frequencyMonths, to: calendar.startOfMonth(for: now)), calendar: calendar)
                return UpcomingCharge(payment: payment, date: next, isOverdue: false)
            }
            let due = date(day: payment.dayOfMonth, inMonthOf: now, calendar: calendar)
            return UpcomingCharge(payment: payment, date: due, isOverdue: due < today)
        }
        .sorted { ($0.date, $0.payment.name) < ($1.date, $1.payment.name) }
    }

    /// Charges expected within `days` days from today (overdue ones included).
    static func upcoming(
        confirmed: [RecurringPayment], transactions: [FinanceTransaction], within days: Int, now: Date = Date(), calendar: Calendar = .current
    ) -> [UpcomingCharge] {
        let limit = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: now)) ?? now
        return schedule(confirmed: confirmed, transactions: transactions, now: now, calendar: calendar).filter { $0.date <= limit }
    }

    static func monthlyTotal(_ confirmed: [RecurringPayment]) -> Double { confirmed.reduce(0) { $0 + $1.monthlyAmount } }
    static func annualTotal(_ confirmed: [RecurringPayment]) -> Double { monthlyTotal(confirmed) * 12 }
}

/// A dated occurrence: a 30-day window can contain two charges for the same payment.
struct RecurringForecastCharge: Identifiable {
    let payment: RecurringPayment
    let date: Date
    var id: String { "\(payment.id)-\(date.timeIntervalSinceReferenceDate)" }
}

struct RecurringAmountReview: Identifiable {
    let payment: RecurringPayment
    let observedAmount: Double
    let observedDate: Date
    var id: UUID { payment.id }
}

extension RecurringAnalytics {
    /// Scope the index to one calculation so edits never leave stale merchant matches.
    /// Both canonical and legacy names preserve payments saved by older versions.
    private static func matchingIndex(_ transactions: [FinanceTransaction], from start: Date,
                                      through end: Date) -> [String: [FinanceTransaction]] {
        var index: [String: [FinanceTransaction]] = [:]
        for tx in transactions where tx.date >= start && tx.date <= end && RecurringDetector.isEligibleExpense(tx) {
            let key = RecurringDetector.merchantKey(for: tx)
            let legacy = RecurringDetector.legacyKey(for: tx)
            index[key, default: []].append(tx)
            if legacy != key { index[legacy, default: []].append(tx) }
        }
        return index
    }

    /// Future cash requirements only. Missing past charges are a separate review queue,
    /// never silently added to this forecast. Uses the confirmed amount, not an inferred price.
    static func forecast(confirmed: [RecurringPayment], transactions: [FinanceTransaction],
                         within days: Int, now: Date = Date(), calendar: Calendar = .current) -> [RecurringForecastCharge] {
        guard days >= 0, !confirmed.isEmpty else { return [] }
        let today = calendar.startOfDay(for: now)
        let limit = calendar.date(byAdding: .day, value: days, to: today) ?? today
        let start = calendar.startOfMonth(for: today)
        let paid = matchingIndex(transactions, from: start, through: now)
        var paidMonths: [String: Set<Date>] = [:]
        for (key, matches) in paid {
            paidMonths[key] = Set(matches.map { calendar.startOfMonth(for: $0.date) })
        }
        var result: [RecurringForecastCharge] = []
        for payment in confirmed {
            var month = calendar.startOfMonth(for: today)
            while month <= limit {
                let monthNumber = calendar.component(.month, from: month)
                let anchor = min(max(payment.monthOfYear, 1), 12)
                let due = date(day: payment.dayOfMonth, inMonthOf: month, calendar: calendar)
                if (monthNumber - anchor) % payment.frequencyMonths == 0,
                   due >= today, due <= limit,
                   !(paidMonths[payment.merchantKey]?.contains(month) ?? false) {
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
        guard !confirmed.isEmpty else { return [] }
        let lookback = confirmed.map { max(3, $0.frequencyMonths + 1) }.max() ?? 3
        let earliest = calendar.date(byAdding: .month, value: -lookback, to: now) ?? now
        let index = matchingIndex(transactions, from: earliest, through: now)
        return confirmed.compactMap { payment in
            let cutoff = calendar.date(byAdding: .month, value: -max(3, payment.frequencyMonths + 1), to: now) ?? now
            guard let latest = index[payment.merchantKey]?.filter({ $0.date >= cutoff }).max(by: { $0.date < $1.date }), abs(latest.amount - payment.amount) > 0.02 else { return nil }
            return RecurringAmountReview(payment: payment, observedAmount: latest.amount, observedDate: latest.date)
        }.sorted { abs($0.observedAmount - $0.payment.amount) > abs($1.observedAmount - $1.payment.amount) }
    }
}
