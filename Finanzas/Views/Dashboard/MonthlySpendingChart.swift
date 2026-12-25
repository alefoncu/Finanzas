import SwiftUI
import Charts

struct MonthlySpendingChart: View {
    let history: [MonthlyTotal]
    @State private var selectedDate: Date?
    @AppStorage(AppPreferences.hideAmountsKey) private var hideAmounts = false

    /// The month under the pointer, if any (hover or drag over the chart).
    private var selected: MonthlyTotal? {
        guard let selectedDate else { return nil }
        return history.first { Calendar.current.isDate($0.month, equalTo: selectedDate, toGranularity: .month) }
    }

    /// Average of the closed months, the yardstick for the month in progress.
    private var average: Double? {
        let closed = history.dropLast().map(\.expenses).filter { $0 > 0 }
        return closed.count >= 2 ? closed.reduce(0, +) / Double(closed.count) : nil
    }

    var body: some View {
        FinanceCard(fillsHeight: true) {
            VStack(alignment: .leading, spacing: 14) {
                Text(loc("Spending history")).font(.headline).foregroundStyle(AppTheme.textPrimary)
                Text(loc("Last six months")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                Chart(history) { item in
                    BarMark(x: .value(loc("Month"), item.month, unit: .month), y: .value(loc("Expenses"), item.expenses))
                        .cornerRadius(5)
                        .foregroundStyle(item.id == history.last?.id ? AppTheme.accent : AppTheme.accent.opacity(0.45))
                        .annotation(position: .top, spacing: 4) {
                            if item.id == history.last?.id {
                                Text(CurrencyFormatter.shownCompact(item.expenses)).font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(AppTheme.textPrimary)
                            }
                        }
                    if let selected {
                        // Stops just above the tallest bar, so the value sits in the headroom without the line poking through.
                        RuleMark(x: .value(loc("Month"), selected.month, unit: .month),
                                 yStart: .value(loc("Expenses"), 0),
                                 yEnd: .value(loc("Expenses"), (history.map(\.expenses).max() ?? 0) * 1.03))
                            .foregroundStyle(AppTheme.textSecondary.opacity(0.35))
                            .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                                VStack(spacing: 2) {
                                    Text(DateFormat.shortMonth(selected.month)).font(.caption2).foregroundStyle(AppTheme.textSecondary)
                                    CurrencyText(amount: selected.expenses, font: .caption.weight(.semibold).monospacedDigit(),
                                                 fractionDigits: 0...0)
                                }
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(AppTheme.card, in: RoundedRectangle(cornerRadius: AppTheme.Radius.small))
                            }
                    }
                    if let average {
                        RuleMark(y: .value(loc("Average"), average))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .foregroundStyle(AppTheme.textSecondary.opacity(0.7))
                            .annotation(position: .top, alignment: .leading, spacing: 2) {
                                Text(loc("Average %@", CurrencyFormatter.shownCompact(average))).font(.caption2).foregroundStyle(AppTheme.textSecondary)
                                    // The label sits over the first bar: make way for the pointer's rule there.
                                    .opacity(selected?.id == history.first?.id && selected != nil ? 0 : 1)
                            }
                    }
                }
                // Headroom so the value shown under the pointer never climbs onto the card's heading.
                .chartYScale(domain: 0...max(1, (history.map(\.expenses).max() ?? 0) * 1.35))
                .chartXSelection(value: $selectedDate)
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
                                Text(CurrencyFormatter.shownCompact(amount)).foregroundStyle(AppTheme.textSecondary)
                            }
                        }
                    }
                }
                .frame(height: 218)
                .modifier(SpendingAccessibility(history: history, hidden: hideAmounts))
            }
        }
    }
}

/// VoiceOver users get an audio graph (pitch follows the amount) unless amounts are hidden, in which case
/// the chart only announces that. Either way it replaces reading the bars one by one.
private struct SpendingAccessibility: ViewModifier {
    let history: [MonthlyTotal]
    let hidden: Bool

    func body(content: Content) -> some View {
        if hidden || history.isEmpty {
            content
                .accessibilityElement()
                .accessibilityLabel(loc("Spending history"))
                .accessibilityValue(loc("Amount hidden"))
        } else {
            content.accessibilityChartDescriptor(SpendingDescriptor(history: history))
        }
    }
}

private struct SpendingDescriptor: AXChartDescriptorRepresentable {
    let history: [MonthlyTotal]

    func makeChartDescriptor() -> AXChartDescriptor {
        let months = history.map { DateFormat.shortMonth($0.month) }
        let values = history.map(\.expenses)
        let low = values.min() ?? 0
        let high = max(values.max() ?? 0, low + 1)
        let xAxis = AXCategoricalDataAxisDescriptor(title: loc("Month"), categoryOrder: months)
        let yAxis = AXNumericDataAxisDescriptor(
            title: loc("Expenses"), range: low...high, gridlinePositions: []
        ) { CurrencyFormatter.compact($0) }
        let series = AXDataSeriesDescriptor(
            name: loc("Spending history"), isContinuous: false,
            dataPoints: zip(months, values).map { AXDataPoint(x: $0, y: $1) }
        )
        let total = values.reduce(0, +)
        return AXChartDescriptor(
            title: loc("Spending history"),
            summary: loc("Last six months; total %@.", CurrencyFormatter.compact(total)),
            xAxis: xAxis, yAxis: yAxis, additionalAxes: [], series: [series]
        )
    }

    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {
        descriptor.series = makeChartDescriptor().series
    }
}
