import SwiftUI
import Charts

/// A complete spending ring with a compact, readable legend beside it.
struct CategoryChart: View {
    let categories: [CategoryTotal]
    let total: Double
    @State private var showAll = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var visibleCategories: [CategoryTotal] {
        showAll ? categories : Array(categories.prefix(5))
    }

    var body: some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 16) {
                Label(loc("Expenses by category"), systemImage: "chart.pie.fill")
                    .font(.headline).foregroundStyle(AppTheme.textPrimary)
                if categories.isEmpty {
                    Text(loc("No expenses recorded this month."))
                        .font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 218)
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 24) {
                            donut.frame(width: 230)
                            legend.frame(minWidth: 220, maxWidth: 300)
                        }
                        .frame(maxWidth: .infinity)
                        VStack(spacing: 20) {
                            donut
                            legend
                        }
                    }
                }
            }
        }
    }

    private var donut: some View {
        Chart(categories) { item in
            SectorMark(angle: .value(loc("Amount"), item.amount),
                       innerRadius: .ratio(0.72), angularInset: 2)
                .cornerRadius(5)
                .foregroundStyle(item.category.color)
        }
        .chartLegend(.hidden)
        .frame(height: 230)
        .chartBackground { proxy in
            GeometryReader { geometry in
                if let frame = proxy.plotFrame {
                    let rect = geometry[frame]
                    VStack(spacing: 4) {
                        Text(loc("spent")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                        CurrencyText(amount: total, font: AppTheme.amountFont(.title2))
                            .lineLimit(1).minimumScaleFactor(0.65)
                    }
                    .frame(width: rect.width * 0.65)
                    .position(x: rect.midX, y: rect.midY)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel(loc("Expenses by category"))
        .accessibilityValue(categories.map { "\($0.category.displayName) \(CurrencyFormatter.percent($0.share, digits: 0))" }.joined(separator: ", "))
    }

    private var legend: some View {
        VStack(spacing: 14) {
            ForEach(visibleCategories) { item in
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 3).fill(item.category.color)
                        .frame(width: 10, height: 10).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.category.displayName).font(.subheadline.weight(.medium))
                            .foregroundStyle(AppTheme.textPrimary)
                        Text(CurrencyFormatter.string(item.amount)).font(.caption.monospacedDigit())
                            .foregroundStyle(AppTheme.textSecondary)
                    }
                    Spacer(minLength: 8)
                    Text(CurrencyFormatter.percent(item.share, digits: 0))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(AppTheme.textPrimary)
                }
                .accessibilityElement(children: .combine)
                .transition(reduceMotion ? .identity : .opacity)
            }
            if categories.count > 5 {
                Button(showAll ? loc("Show fewer categories") : loc("Show all categories")) {
                    withAnimation(reduceMotion ? nil : AppTheme.Motion.layout) { showAll.toggle() }
                }
                    .buttonStyle(.plain).font(.footnote.weight(.semibold)).foregroundStyle(AppTheme.accent)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 4)
            }
        }
    }
}
