import SwiftUI

struct NetWorthCard: View {
    let summary: NetWorthSummary
    var monthlyDebtPayments: Double = 0

    var body: some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(loc("Net worth")).font(.headline).foregroundStyle(AppTheme.textPrimary)
                CurrencyText(amount: summary.netWorth, font: AppTheme.amountFont(.title), color: summary.netWorth < 0 ? AppTheme.negative : AppTheme.textPrimary)
                VStack(spacing: 12) {
                    line(loc("Cash"), summary.cash)
                    line(loc("Investments"), summary.investments)
                    Text(loc("Includes crypto estimates · not spendable cash")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if summary.otherAssets > 0 { line(loc("Other assets"), summary.otherAssets) }
                    Divider().overlay(AppTheme.separator)
                    line(loc("Assets"), summary.totalAssets, bold: true)
                    line(loc("Debt"), -summary.debt, color: summary.debt > 0 ? AppTheme.negative : AppTheme.textPrimary)
                    if monthlyDebtPayments > 0 {
                        Text(loc("%@ / month", CurrencyFormatter.shown(monthlyDebtPayments)))
                            .font(.caption).foregroundStyle(AppTheme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func line(_ title: String, _ amount: Double, bold: Bool = false, color: Color = AppTheme.textPrimary) -> some View {
        HStack {
            Text(title).foregroundStyle(AppTheme.textSecondary)
            Spacer()
            Text(CurrencyFormatter.shown(amount))
                .font(.system(size: 13, weight: bold ? .semibold : .medium).monospacedDigit())
                .foregroundStyle(color)
                .fixedSize(horizontal: true, vertical: false)
        }
        .font(.subheadline)
    }
}
