import SwiftUI

/// This month so far against the same stretch of the previous month, with the categories that moved most.
struct MonthComparisonCard: View {
    let comparison: MonthComparison

    var body: some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 18) {
                Text(loc("Up to day %d of each month", comparison.throughDay)).eyebrowStyle()
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 24) { figures }
                    VStack(alignment: .leading, spacing: 16) { figures }
                }
                if !comparison.increases.isEmpty || !comparison.decreases.isEmpty {
                    Divider().overlay(AppTheme.separator)
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: 32) { movers }
                        VStack(alignment: .leading, spacing: 18) { movers }
                    }
                }
            }
        }
    }

    @ViewBuilder private var figures: some View {
        figure(loc("Income"), now: comparison.currentIncome, before: comparison.previousIncome,
               delta: comparison.incomeDelta, relative: comparison.incomeRelative, goodWhenUp: true)
        figure(loc("Expenses"), now: comparison.currentExpenses, before: comparison.previousExpenses,
               delta: comparison.expensesDelta, relative: comparison.expensesRelative, goodWhenUp: false)
        figure(loc("Net"), now: comparison.currentNet, before: comparison.previousNet,
               delta: comparison.netDelta, relative: nil, goodWhenUp: true, signed: true)
    }

    @ViewBuilder private var movers: some View {
        if !comparison.increases.isEmpty { moverList(loc("You spend more on"), comparison.increases) }
        if !comparison.decreases.isEmpty { moverList(loc("You spend less on"), comparison.decreases) }
    }

    private func figure(_ title: String, now: Double, before: Double, delta: Double, relative: Double?, goodWhenUp: Bool, signed: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline).foregroundStyle(AppTheme.textSecondary)
            CurrencyText(amount: now, signed: signed, font: AppTheme.amountFont(.title2))
            deltaLabel(delta, relative: relative, goodWhenUp: goodWhenUp)
            Text(loc("Last month: %@", CurrencyFormatter.string(before, signed: signed))).font(.caption).foregroundStyle(AppTheme.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func deltaLabel(_ delta: Double, relative: Double?, goodWhenUp: Bool) -> some View {
        let flat = abs(delta) < 0.005
        let good = (delta > 0) == goodWhenUp
        let color = flat ? AppTheme.textSecondary : (good ? AppTheme.positive : AppTheme.negative)
        let symbol = flat ? "equal" : (delta > 0 ? "arrow.up.right" : "arrow.down.right")
        var text = flat ? loc("Same as last month") : CurrencyFormatter.string(delta, signed: true)
        if !flat, let relative { text += " (" + CurrencyFormatter.percent(relative, signed: true, digits: 0) + ")" }
        return Label(text, systemImage: symbol).font(.caption.weight(.semibold)).foregroundStyle(color)
    }

    private func moverList(_ title: String, _ changes: [MonthComparison.CategoryChange]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.subheadline.weight(.semibold))
            ForEach(changes) { change in
                HStack(spacing: 10) {
                    CategoryIcon(category: change.category, size: 28)
                    Text(change.category.displayName).font(.subheadline)
                    Spacer(minLength: 12)
                    Text(CurrencyFormatter.string(change.delta, signed: true)).font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(change.delta > 0 ? AppTheme.negative : AppTheme.positive)
                    if let relative = change.relative {
                        Text(CurrencyFormatter.percent(relative, signed: true, digits: 0)).font(.caption.monospacedDigit())
                            .foregroundStyle(AppTheme.textSecondary).frame(minWidth: 44, alignment: .trailing)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
