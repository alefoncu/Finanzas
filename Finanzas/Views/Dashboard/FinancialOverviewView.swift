import SwiftUI

/// A single month statement: the balance leads, income and expenses explain it.
struct FinancialOverviewView: View {
    let snapshot: DashboardSnapshot

    var body: some View {
        FinanceCard(fillsHeight: true) {
            VStack(alignment: .leading, spacing: 16) {
                Label(loc("Your month"), systemImage: "calendar")
                    .font(.headline).foregroundStyle(AppTheme.textPrimary)
                VStack(alignment: .leading, spacing: 6) {
                    Text(loc("Available this month")).font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                    FittingCurrencyText(amount: snapshot.available, sizes: (34, 28, 22),
                                        color: snapshot.available < 0 ? AppTheme.negative : AppTheme.accent)
                    Text(loc("Income minus expenses")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                }
                Divider().overlay(AppTheme.separator)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 32) {
                        figure(loc("Income this month"), snapshot.income, color: AppTheme.positive)
                        figure(loc("Expenses this month"), snapshot.expenses, color: AppTheme.textPrimary)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        figure(loc("Income this month"), snapshot.income, color: AppTheme.positive)
                        figure(loc("Expenses this month"), snapshot.expenses, color: AppTheme.textPrimary)
                    }
                }
                if snapshot.income > 0 {
                    VStack(alignment: .leading, spacing: 8) {
                        ProgressBar(progress: snapshot.expenses / snapshot.income, tint: snapshot.expenses > snapshot.income ? AppTheme.negative : AppTheme.accent)
                        Text(loc("You have spent %@ of this month's income", CurrencyFormatter.percent(snapshot.expenses / snapshot.income, digits: 0)))
                            .font(.caption).foregroundStyle(AppTheme.textSecondary)
                    }
                }
                if snapshot.internalTransfers > 0 {
                    Label(loc("%@ moved between your own accounts this month (not counted as income or expenses)", CurrencyFormatter.string(snapshot.internalTransfers)), systemImage: "arrow.left.arrow.right")
                        .font(.caption).foregroundStyle(AppTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(minHeight: 240, alignment: .topLeading)
        }
    }

    private func figure(_ title: String, _ amount: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline).foregroundStyle(AppTheme.textSecondary)
            CurrencyText(amount: amount, font: AppTheme.amountFont(.title2), color: color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
