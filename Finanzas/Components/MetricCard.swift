import SwiftUI

struct MetricCard: View {
    let title: String
    let amount: Double
    var subtitle: String?
    var symbol: String?
    var valueColor: Color = AppTheme.textPrimary
    var signed = false
    var highlighted = false

    var body: some View {
        FinanceCard(secondary: false) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    if let symbol {
                        Image(systemName: symbol)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AppTheme.accent)
                            .accessibilityHidden(true)
                    }
                    Text(title).eyebrowStyle().fixedSize(horizontal: false, vertical: true)
                }
                CurrencyText(amount: amount, signed: signed, font: AppTheme.amountFont(.title2), color: valueColor)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(AppTheme.textSecondary)
                        .lineLimit(2)
                }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.Radius.card, style: .continuous)
                .strokeBorder(AppTheme.accent.opacity(highlighted ? 0.7 : 0), lineWidth: 1)
        )
        .accessibilityElement(children: .combine)
    }
}
