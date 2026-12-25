import Foundation

struct Insight: Identifiable, Equatable {
    enum Tone { case neutral, positive, attention }

    let id: String
    let symbol: String
    let text: String
    let tone: Tone
    /// Set when the insight proposes a recurring payment the user can confirm.
    var recurringCandidate: RecurringCandidate?
}

/// Deterministic, rule-based observations. Not AI, and forecasts are phrased as estimates.
enum InsightsEngine {

    static func generate(
        transactions: [FinanceTransaction],
        budgets: [Budget],
        loanPayments: [LoanPayment],
        netWorth: NetWorthSummary,
        safeToSpend: SafeToSpendResult?,
        recurringCandidates: [RecurringCandidate],
        confirmedRecurring: [RecurringPayment] = [],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [Insight] {
        var insights: [Insight] = []

        if let safeToSpend, calendar.component(.day, from: now) >= 3 {
            let end = CurrencyFormatter.shown(safeToSpend.projectedEndBalance)
            insights.append(Insight(
                id: "forecast", symbol: "chart.line.uptrend.xyaxis",
                text: safeToSpend.projectedEndBalance >= 0
                    ? loc("At your current pace you may finish the month with approximately %@ available.", end)
                    : loc("At your current pace you may finish the month about %@ short.", CurrencyFormatter.shown(-safeToSpend.projectedEndBalance)),
                tone: safeToSpend.projectedEndBalance >= 0 ? .neutral : .attention
            ))
        }

        // Biggest month-over-month category increase, measured on the same stretch of both months
        // (1st–today), so a month in progress is not compared with a whole month.
        let day = calendar.component(.day, from: now)
        let current = FinanceAnalytics.expensesByCategory(transactions, month: now, calendar: calendar)
        let increases: [(CategoryTotal, Double)] = current.compactMap { total in
            guard total.amount >= 20,
                  let change = FinanceAnalytics.spendingChangeVsPreviousMonth(
                      transactions, month: now, category: total.category, throughDay: day, minimumBase: 20, calendar: calendar),
                  change >= 0.10 else { return nil }
            return (total, change)
        }
        if let top = increases.max(by: { $0.1 < $1.1 }) {
            insights.append(Insight(
                id: "increase-\(top.0.category.rawValue)", symbol: "arrow.up.right",
                text: loc("You spent %@ more on %@ than by this day last month.", CurrencyFormatter.percent(top.1, digits: 0), top.0.category.displayName),
                tone: .attention
            ))
        }

        // Confirmed subscriptions give the real monthly cost; otherwise use last full month's spending.
        let confirmedSubscriptions = confirmedRecurring.filter { $0.category == .subscriptions }
        let subscriptions = confirmedSubscriptions.isEmpty
            ? FinanceAnalytics.expensesByCategory(transactions, month: calendar.addingMonths(-1, to: now), calendar: calendar)
                .first { $0.category == .subscriptions }?.amount
            : RecurringAnalytics.monthlyTotal(confirmedSubscriptions)
        if let subscriptions, subscriptions > 0 {
            insights.append(Insight(
                id: "subscriptions", symbol: "repeat",
                text: loc("Subscriptions total %@ per month.", CurrencyFormatter.shown(subscriptions)),
                tone: .neutral
            ))
        }

        let progress = FinanceAnalytics.budgetProgress(budgets: budgets, transactions: transactions, month: now, calendar: calendar)
        if let nearest = progress.first(where: { $0.fraction >= 0.8 }) {
            insights.append(Insight(
                id: "budget-\(nearest.category.rawValue)", symbol: "gauge.with.dots.needle.67percent",
                text: nearest.isOver
                    ? loc("%@ spending is currently %@ of your monthly budget.", nearest.category.displayName, CurrencyFormatter.percent(nearest.fraction, digits: 0))
                    : loc("You are close to your %@ budget: %@ used, %@ left.", nearest.category.displayName,
                          CurrencyFormatter.percent(nearest.fraction, digits: 0), CurrencyFormatter.shown(nearest.remaining)),
                tone: .attention
            ))
        } else if let risk = budgetAtRisk(progress, now: now, calendar: calendar) {
            // Not near the limit yet, but the day-to-day pace points past it.
            insights.append(Insight(
                id: "budget-pace-\(risk.progress.category.rawValue)", symbol: "speedometer",
                text: loc("At this pace %@ would reach about %@, above its %@ budget.",
                          risk.progress.category.displayName, CurrencyFormatter.shown(risk.projected), CurrencyFormatter.shown(risk.progress.limit)),
                tone: .attention
            ))
        }

        let debtReduced = LoanAnalytics.principalPaid(in: now, payments: loanPayments, calendar: calendar)
        if debtReduced > 0 {
            insights.append(Insight(
                id: "debt", symbol: "arrow.down.right",
                text: loc("Your debt decreased by %@ this month.", CurrencyFormatter.shown(debtReduced)),
                tone: .positive
            ))
        }

        if netWorth.investments > 0, netWorth.totalAssets > 0 {
            insights.append(Insight(
                id: "investment-share", symbol: "chart.pie",
                text: loc("Investments represent %@ of tracked assets.", CurrencyFormatter.percent(netWorth.investmentShare, digits: 0)),
                tone: .neutral
            ))
        }

        for candidate in recurringCandidates.prefix(2) {
            var insight = Insight(
                id: "recurring-\(candidate.key)", symbol: "arrow.triangle.2.circlepath",
                text: loc("%@ appears to be a monthly payment of about %@.", candidate.name, CurrencyFormatter.shown(candidate.typicalAmount)),
                tone: .neutral
            )
            insight.recurringCandidate = candidate
            insights.append(insight)
        }
        if let curiosity = WeeklyCuriosity.insight(transactions: transactions, now: now, calendar: calendar) {
            insights.append(curiosity)
        }
        return insights
    }

    /// A variable-spending budget that the month-to-date pace would overrun by at least 10 %.
    /// Needs a week of data; fixed commitments (rent, loans…) are not paced.
    static func budgetAtRisk(
        _ progress: [BudgetProgress], now: Date, calendar: Calendar = .current
    ) -> (progress: BudgetProgress, projected: Double)? {
        let day = calendar.component(.day, from: now)
        let days = calendar.daysInMonth(of: now)
        guard day >= 7, day < days else { return nil }
        return progress
            .filter { !SafeToSpendAnalytics.fixedCategories.contains($0.category) && $0.limit > 0 && $0.spent > 0 }
            .map { ($0, $0.spent / Double(day) * Double(days)) }
            .filter { $0.1 >= $0.0.limit * 1.1 }
            .max { $0.1 / $0.0.limit < $1.1 / $1.0.limit }
    }
}
