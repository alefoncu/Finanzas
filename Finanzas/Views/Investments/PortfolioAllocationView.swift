import SwiftUI
import Charts

struct PortfolioAllocationView: View {
    let positions: [InvestmentPosition]
    var overview: PortfolioOverview? = nil
    @State private var byType = false

    var body: some View {
        let slices = byType ? (overview?.allocationByType ?? InvestmentAnalytics.allocationByAssetType(positions)) : (overview?.allocation ?? InvestmentAnalytics.allocationByAsset(positions))
        FinanceCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(loc("Portfolio allocation")).font(.headline)
                    Spacer()
                    Picker(loc("Portfolio allocation"), selection: $byType) {
                        Text(loc("By asset")).tag(false)
                        Text(loc("By type")).tag(true)
                    }
                    .pickerStyle(.menu).labelsHidden().fixedSize()
                }
                if slices.isEmpty {
                    Text(loc("No confirmed holdings to display."))
                        .font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 252)
                } else {
                VStack(alignment: .leading, spacing: 18) {
                    Chart(slices) { slice in
                        SectorMark(angle: .value(loc("Value"), slice.valueEUR), innerRadius: .ratio(0.62), angularInset: 1.5)
                            .cornerRadius(4)
                            .foregroundStyle(by: .value(loc("Asset"), slice.label))
                    }
                    .chartForegroundStyleScale(domain: slices.map(\.label), range: palette(slices.count))
                    .chartLegend(.hidden)
                    .frame(height: 132).frame(maxWidth: .infinity)
                    .accessibilityElement()
                    .accessibilityLabel(loc("Portfolio allocation"))
                    .accessibilityValue(slices.map { "\($0.label) \(CurrencyFormatter.percent($0.share, digits: 0))" }.joined(separator: ", "))

                    VStack(spacing: 12) {
                        ForEach(Array(slices.enumerated()), id: \.element.id) { index, slice in
                            HStack(spacing: 10) {
                                Circle().fill(palette(slices.count)[index]).frame(width: 10, height: 10).accessibilityHidden(true)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(slice.label).font(.subheadline.weight(.medium))
                                    Text(CurrencyFormatter.string(slice.valueEUR, code: "EUR"))
                                        .font(.caption.monospacedDigit()).foregroundStyle(AppTheme.textSecondary)
                                }
                                Spacer(minLength: 4)
                                Text(CurrencyFormatter.percent(slice.share, digits: 0)).font(.caption.monospacedDigit())
                                    .foregroundStyle(AppTheme.textSecondary)
                            }
                        }
                        let topShare = slices.first?.share ?? 0
                        Text(loc("Largest holding: %@ of the portfolio.", CurrencyFormatter.percent(topShare, digits: 0)))
                            .font(.caption).foregroundStyle(AppTheme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
                    }
                }
                .frame(minHeight: 220)
                if let overview, overview.estimatedCryptoValueEUR > 0 {
                    Text(loc("* Includes historical crypto estimates. Not a current market valuation."))
                        .font(.caption).foregroundStyle(AppTheme.textSecondary)
                }
                }
            }
        }
    }

    private func palette(_ count: Int) -> [Color] {
        let base = AppTheme.chartPalette
        return (0..<count).map { base[$0 % base.count] }
    }
}
