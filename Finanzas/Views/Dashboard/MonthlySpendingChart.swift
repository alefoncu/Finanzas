import SwiftUI
import Charts

struct MonthlySpendingChart: View {
    let history: [MonthlyTotal]

    /// Average of the closed months, the yardstick for the month in progress.
    private var average: Double? {
        let closed = history.dropLast().map(\.expenses).filter { $0 > 0 }
        return closed.count >= 2 ? closed.reduce(0, +) / Double(closed.count) : nil
    }

    var body: some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 14) {
                Text(loc("Spending history")).font(.headline).foregroundStyle(AppTheme.textPrimary)
                Text(loc("Last six months")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                Chart(history) { item in
                    BarMark(x: .value(loc("Month"), item.month, unit: .month), y: .value(loc("Expenses"), item.expenses))
                        .cornerRadius(5)
                        .foregroundStyle(item.id == history.last?.id ? AppTheme.accent : AppTheme.accent.opacity(0.45))
                        .annotation(position: .top, spacing: 4) {
                            if item.id == history.last?.id {
                                Text(CurrencyFormatter.compact(item.expenses)).font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(AppTheme.textPrimary)
                            }
                        }
                    if let average {
                        RuleMark(y: .value(loc("Average"), average))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .foregroundStyle(AppTheme.textSecondary.opacity(0.7))
                            .annotation(position: .top, alignment: .leading, spacing: 2) {
                                Text(loc("Average %@", CurrencyFormatter.compact(average))).font(.caption2).foregroundStyle(AppTheme.textSecondary)
                            }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .month)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).locale(AppPreferences.locale))
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine().foregroundStyle(AppTheme.separator)
                        AxisValueLabel {
                            if let amount = value.as(Double.self) {
                                Text(CurrencyFormatter.compact(amount)).foregroundStyle(AppTheme.textSecondary)
                            }
                        }
                    }
                }
                .frame(height: 218)
                .accessibilityElement()
                .accessibilityLabel(loc("Spending history"))
                .accessibilityValue(history.map { "\(DateFormat.shortMonth($0.month)) \(CurrencyFormatter.compact($0.expenses))" }.joined(separator: ", "))
            }
        }
    }
}
