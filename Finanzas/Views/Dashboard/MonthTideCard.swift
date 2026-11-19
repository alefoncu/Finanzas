import SwiftUI
import Charts

/// The month as a rising tide: what has been spent day by day, an estimate of where it is heading,
/// and the level at which the money you can still spend would run out.
struct MonthTideCard: View {
    let transactions: [FinanceTransaction]
    let result: SafeToSpendResult
    @AppStorage(AppPreferences.hideAmountsKey) private var hideAmounts = false

    private var today: Date { result.input.today }
    private var day: Int { Calendar.current.component(.day, from: today) }
    private var daysInMonth: Int { Calendar.current.daysInMonth(of: today) }
    private var points: [TidePoint] { MonthTide.points(transactions: transactions, now: today) }
    private var spent: Double { points.last?.cumulative ?? 0 }
    private var projected: Double {
        MonthTide.projectedEnd(spentSoFar: spent, dailyPace: result.paceDailySpend, today: day, daysInMonth: daysInMonth)
    }
    /// Total spending at which nothing would be left after known commitments.
    private var ceiling: Double? { result.spendablePool > 0 ? spent + result.spendablePool : nil }

    var body: some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 14) {
                Label(loc("The month's tide"), systemImage: "water.waves")
                    .font(.headline).foregroundStyle(AppTheme.textPrimary)
                Text(loc("Spending so far, with an estimate to month end"))
                    .font(.caption).foregroundStyle(AppTheme.textSecondary)
                chart
                    .frame(height: 200)
                    .accessibilityElement()
                    .accessibilityLabel(loc("The month's tide"))
                    .accessibilityValue(hideAmounts
                        ? loc("Amount hidden")
                        : loc("Spent %@ by day %d of %d; estimated %@ by month end.",
                              CurrencyFormatter.compact(spent), day, daysInMonth, CurrencyFormatter.compact(projected)))
            }
        }
    }

    private var chart: some View {
        Chart {
            ForEach(points) { point in
                AreaMark(x: .value(loc("Day"), point.day), y: .value(loc("Spent"), point.cumulative))
                    .foregroundStyle(LinearGradient(colors: [AppTheme.accent.opacity(0.45), AppTheme.accent.opacity(0.05)],
                                                    startPoint: .top, endPoint: .bottom))
                LineMark(x: .value(loc("Day"), point.day), y: .value(loc("Spent"), point.cumulative))
                    .foregroundStyle(AppTheme.accent)
                    .interpolationMethod(.monotone)
            }
            if day < daysInMonth {
                LineMark(x: .value(loc("Day"), day), y: .value(loc("Estimate"), spent), series: .value("s", "estimate"))
                    .foregroundStyle(AppTheme.textSecondary)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                LineMark(x: .value(loc("Day"), daysInMonth), y: .value(loc("Estimate"), projected), series: .value("s", "estimate"))
                    .foregroundStyle(AppTheme.textSecondary)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
            }
            if let ceiling {
                RuleMark(y: .value(loc("Safe ceiling"), ceiling))
                    .foregroundStyle(AppTheme.warningFill.opacity(0.8))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                    .annotation(position: .top, alignment: .leading, spacing: 2) {
                        Text(loc("Safe ceiling %@", CurrencyFormatter.shownCompact(ceiling, hidden: hideAmounts)))
                            .font(.caption2).foregroundStyle(AppTheme.textSecondary)
                    }
            }
        }
        .chartXScale(domain: 1...daysInMonth)
        .chartXAxis { AxisMarks(values: .stride(by: 5)) { _ in AxisValueLabel().foregroundStyle(AppTheme.textSecondary) } }
        .chartYAxis {
            AxisMarks(position: .leading) { value in
                AxisGridLine().foregroundStyle(AppTheme.separator)
                AxisValueLabel {
                    if let amount = value.as(Double.self) {
                        Text(CurrencyFormatter.shownCompact(amount, hidden: hideAmounts)).foregroundStyle(AppTheme.textSecondary)
                    }
                }
            }
        }
    }
}
