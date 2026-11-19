import SwiftUI
import SwiftData
import Charts

// Hallmark · native portfolio workbench · existing AppTheme / system typography
// Pre-emit critique: philosophy 4, hierarchy 5, execution 4, specificity 5, restraint 5, variety 4.
struct InvestmentsView: View {
    @Query(sort: \InvestmentPosition.symbol) private var positions: [InvestmentPosition]
    @Query private var transactions: [InvestmentTransaction]
    @Query private var entries: [PriceEntry]
    @Environment(\.modelContext) private var context
    @State private var marketStatus = ""
    @State private var updatingPrices = false
    @State private var showPriceProgress = false
    @State private var positionFilter = PositionFilter.all
    @State private var range: MarketRange = .oneYear
    @State private var showAdd = false
    @State private var series: [ValuePoint] = []
    @State private var reviewPosition: InvestmentPosition?

    @State private var overview = PortfolioOverview(positions: [], transactions: [])

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if positions.isEmpty && overview.crypto.isEmpty {
                        EmptyStateView(
                            symbol: "chart.line.uptrend.xyaxis", title: loc("Track your portfolio in one place."),
                            message: loc("This app only records your investments. It never trades."),
                            actionTitle: loc("Add investment"), action: { showAdd = true }
                        )
                    } else {
                        header
                        AdaptiveColumns(sideMin: 310, sideMax: 350, spacing: 20, primaryMin: 480) {
                            VStack(alignment: .leading, spacing: 24) {
                                if !overview.crypto.isEmpty { cryptoHoldings }
                                positionsList
                                performance
                            }
                        } secondary: {
                            VStack(spacing: 20) {
                                PortfolioAllocationView(positions: positions, overview: overview)
                                PlanningLink(tab: .independence)
                            }
                        }
                        Text(loc("Informational tracking only. This app does not execute trades or give investment advice."))
                            .font(.caption).foregroundStyle(AppTheme.textSecondary).multilineTextAlignment(.center)
                    }
                }
                .padding(AppTheme.Spacing.screen)
                .contentColumn(maxWidth: 1200)
            }
            .screenBackground()
            .financeTouchBar(context: "investments", items: [
                .popover(id: "positionFilter", title: "", symbol: "line.3.horizontal.decrease", label: loc("All positions"), items: [
                    .segments(TouchBarSegments(id: "positions", label: loc("All positions"),
                        options: [loc("All"), loc("Active"), loc("Pending confirmation"), loc("Closed")].map { TouchBarSegment(title: $0) },
                        selected: PositionFilter.allCases.firstIndex(of: positionFilter) ?? 0,
                        select: { positionFilter = PositionFilter.allCases[$0] }))
                ]),
                .button(TouchBarButton(id: "prices", title: updatingPrices ? loc("Updating prices…") : loc("Update prices"),
                    symbol: "arrow.clockwise", label: loc("Update market prices"), enabled: !updatingPrices,
                    action: refreshMarketPrices))
            ], primary: TouchBarButton(id: "newInvestment", title: loc("Add"), symbol: "plus", label: loc("Add investment"),
                                       prominent: true, action: { showAdd = true }),
                             isPresented: showAdd || reviewPosition != nil)
            .navigationTitle(loc("Investments"))
            .navigationDestination(for: InvestmentPosition.self) { InvestmentDetailView(position: $0) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showAdd = true } label: { Label(loc("Add investment"), systemImage: "plus") }
                }
            }
            .settingsToolbar()
            .sheet(isPresented: $showAdd) { AddInvestmentView() }
            .sheet(item: $reviewPosition) { ConfirmHoldingView(position: $0) }
            .refreshOnFinanceSave(id: range) {
                overview = PortfolioOverview(positions: positions, transactions: transactions)
                series = InvestmentAnalytics.valueSeries(positions: positions, entries: entries, transactions: transactions, range: range)
            }
        }
    }

    private var cryptoHoldings: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionTitle(loc("Cryptocurrency investments"))
                Spacer()
                Text(loc("Historical estimate"))
                    .font(.caption.weight(.medium)).foregroundStyle(AppTheme.warning)
            }
            Text(loc("Your crypto is included in the estimated total when a price and EUR exchange rate are available. Confirm balances and costs to calculate returns."))
                .font(.caption).foregroundStyle(AppTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            FinanceCard(padding: 0) {
                VStack(spacing: 0) {
                    ForEach(Array(overview.crypto.enumerated()), id: \.element.id) { index, holding in
                        cryptoRow(holding)
                        if index < overview.crypto.count - 1 { Divider().padding(.horizontal, 16) }
                    }
                }
            }
        }
    }

    private func cryptoRow(_ holding: CryptoHoldings.Holding) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Text(String(holding.symbol.prefix(4)))
                    .font(.caption.weight(.bold)).foregroundStyle(AppTheme.accent)
                    .frame(width: 44, height: 44)
                    .background(AppTheme.accent.opacity(0.10), in: .rect(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(holding.symbol).font(.headline)
                    Text(holding.quantity.formatted(.number.precision(.fractionLength(0...8)).locale(AppPreferences.locale)) + " " + holding.symbol)
                        .font(.caption.monospacedDigit()).foregroundStyle(AppTheme.textSecondary)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 5) {
                    if holding.price > 0 && !holding.hasUnmatchedWithdrawal {
                        CurrencyText(amount: holding.estimatedValueEUR ?? holding.value,
                                     code: holding.estimatedValueEUR == nil ? holding.currency : "EUR",
                                     font: AppTheme.amountFont(.title3))
                        Text(loc("Historical price") + " · " + holding.date.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption).foregroundStyle(AppTheme.textSecondary)
                    } else {
                        Text("—").font(.title3)
                        Text(loc("Balance needs confirmation")).font(.caption).foregroundStyle(AppTheme.warning)
                    }
                }
            }
            HStack(spacing: 12) {
                Label(holding.hasUnmatchedWithdrawal ? loc("Incomplete balance history") : holding.price <= 0 ? loc("Missing price") : holding.estimatedValueEUR == nil ? loc("EUR exchange rate missing") : loc("Included in estimated total"),
                      systemImage: holding.estimatedValueEUR == nil ? "exclamationmark.circle" : "checkmark.circle")
                    .font(.caption).foregroundStyle(holding.estimatedValueEUR == nil ? AppTheme.warning : AppTheme.textSecondary)
                Spacer(minLength: 0)
                if let position = positions.first(where: { $0.symbol.uppercased() == holding.symbol.uppercased() }) {
                    NavigationLink(value: position) { Text(loc("Details")) }.buttonStyle(.borderless)
                    Button(loc("Confirm holdings")) { reviewPosition = position }
                        .buttonStyle(.bordered).controlSize(.small)
                }
            }
        }
        .padding(16)
    }

    private var header: some View {
        let snapshot = overview
        let gain = InvestmentAnalytics.totalGainEUR(positions)
        return FinanceCard {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(snapshot.estimatedCryptoValueEUR > 0 ? loc("Portfolio with historical estimates") : loc("Portfolio · valued in EUR")).eyebrowStyle()
                        FittingCurrencyText(amount: snapshot.displayedValueEUR, code: "EUR", sizes: (38, 30, 24))
                        Text(loc("A clear view of your investments")).font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                    }
                    Spacer()
                    priceButton
                }
                Divider()
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 32) {
                        summaryMetric(loc("Confirmed portfolio"), amount: snapshot.confirmedValueEUR)
                        cryptoMetric(snapshot)
                        returnMetric(gain)
                    }
                    VStack(alignment: .leading, spacing: 16) {
                        summaryMetric(loc("Confirmed portfolio"), amount: snapshot.confirmedValueEUR)
                        cryptoMetric(snapshot)
                        returnMetric(gain)
                    }
                }
                if InvestmentAnalytics.investedCapitalEUR(positions) > 0 {
                    contributionBar(invested: InvestmentAnalytics.investedCapitalEUR(positions), value: InvestmentAnalytics.portfolioValueEUR(positions))
                }
                if !snapshot.crypto.isEmpty {
                    Label(loc("Historical estimates are not current prices. Unpriced balances are excluded; returns cover confirmed positions only."), systemImage: "info.circle")
                        .font(.caption).foregroundStyle(AppTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if positions.contains(where: { !$0.hasCompleteValuation && $0.assetType != .crypto }) {
                    Text(loc("Some holdings need confirmation and are excluded from portfolio value and return."))
                        .font(.caption).foregroundStyle(AppTheme.warning)
                }
                priceStatus
            }
        }
    }

    /// What you put in against what it is worth now: the gain (or loss) read as a share of the bar.
    private func contributionBar(invested: Double, value: Double) -> some View {
        let total = max(invested, value, 0.01)
        let gain = value - invested
        return VStack(alignment: .leading, spacing: 8) {
            GeometryReader { proxy in
                HStack(spacing: 2) {
                    Capsule().fill(AppTheme.accent.opacity(0.55))
                        .frame(width: max(4, proxy.size.width * min(invested, value) / total))
                    if gain > 0.005 {
                        Capsule().fill(AppTheme.positive).frame(width: max(4, proxy.size.width * gain / total))
                    } else if gain < -0.005 {
                        Capsule().fill(AppTheme.negative.opacity(0.55)).frame(width: max(4, proxy.size.width * -gain / total))
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
            HStack(spacing: 16) {
                legend(AppTheme.accent.opacity(0.55), loc("Contributed %@", CurrencyFormatter.shownCompact(invested, code: "EUR")))
                legend(gain >= 0 ? AppTheme.positive : AppTheme.negative.opacity(0.55),
                       gain >= 0 ? loc("Gain %@", CurrencyFormatter.shownCompact(gain, code: "EUR")) : loc("Loss %@", CurrencyFormatter.shownCompact(-gain, code: "EUR")))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(text).font(.caption.monospacedDigit()).foregroundStyle(AppTheme.textSecondary)
        }
    }

    /// Share of the confirmed portfolio this position represents; nil when it is not valued yet.
    private func portfolioShare(of position: InvestmentPosition) -> Double? {
        let total = InvestmentAnalytics.portfolioValueEUR(positions)
        guard total > 0, position.hasCompleteValuation else { return nil }
        return position.currentValueEUR / total
    }

    private func summaryMetric(_ title: String, amount: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).eyebrowStyle()
            CurrencyText(amount: amount, code: "EUR", font: AppTheme.amountFont(.title2))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func cryptoMetric(_ snapshot: PortfolioOverview) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(loc("Crypto · historical estimate")).eyebrowStyle()
            if snapshot.estimatedCryptoValueEUR > 0 || snapshot.unconvertedCryptoTotals.isEmpty {
                CurrencyText(amount: snapshot.estimatedCryptoValueEUR, code: "EUR", font: AppTheme.amountFont(.title2))
            }
            ForEach(snapshot.unconvertedCryptoTotals, id: \.currency) { subtotal in
                CurrencyText(amount: subtotal.value, code: subtotal.currency, font: AppTheme.amountFont(.title2))
            }
            if !snapshot.unconvertedCryptoTotals.isEmpty {
                Text(loc("Separate amount · EUR exchange rate needed"))
                    .font(.caption).foregroundStyle(AppTheme.warning)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func returnMetric(_ gain: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(loc("Return · confirmed positions")).eyebrowStyle()
            HStack(spacing: 8) {
                CurrencyText(amount: gain, code: "EUR", signed: true, font: AppTheme.amountFont(.title2), color: gain.signColor)
                Text(CurrencyFormatter.percent(InvestmentAnalytics.returnPercentage(positions), signed: true, digits: 2))
                    .font(.caption.monospacedDigit()).foregroundStyle(gain.signColor)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var priceStatus: some View {
        Text(marketStatus.isEmpty ? loc("Configure daily prices in each position. Prices use the last completed market day.") : marketStatus)
            .font(.caption).foregroundStyle(AppTheme.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func refreshMarketPrices() {
        guard !updatingPrices else { return }
        updatingPrices = true
        Task {
            defer { updatingPrices = false }
            marketStatus = await DailyPriceCoordinator.shared.refresh(context: context, force: true)
        }
    }

    private var priceButton: some View {
        Button(action: refreshMarketPrices) {
            HStack(spacing: 8) {
                ZStack {
                    if showPriceProgress { ProgressView().controlSize(.small) }
                    else { Image(systemName: "arrow.clockwise") }
                }
                .frame(width: 16, height: 16)
                Text(updatingPrices ? loc("Updating prices…") : loc("Update market prices"))
            }
            .fixedSize()
        }
        .buttonStyle(SecondaryButtonStyle())
        .disabled(updatingPrices)
        .task(id: updatingPrices) {
            showPriceProgress = false
            guard updatingPrices else { return }
            do { try await Task.sleep(for: .milliseconds(150)) }
            catch { return }
            if updatingPrices { showPriceProgress = true }
        }
    }

    private var performance: some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(loc("Confirmed value over time")).font(.headline)
                    Spacer()
                    RangePicker(range: $range)
                }
                Text(loc("Confirmed history only. Historical crypto estimates are excluded. Purchases and sales affect the chart; it does not measure return."))
                    .font(.caption).foregroundStyle(AppTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                ValueChart(points: series)
            }
        }
    }

    private var positionsList: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                SectionTitle(loc("Positions"))
                Spacer()
                Picker(loc("Show positions"), selection: $positionFilter) {
                    ForEach(PositionFilter.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu).fixedSize()
            }
            ForEach(PositionFilter.groups) { group in
                if positionFilter == .all || positionFilter == group {
                    let items = positions.filter { position in
                        group.includes(position) && !overview.crypto.contains { $0.symbol.uppercased() == position.symbol.uppercased() }
                    }
                    if !items.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(group.title).font(.headline).foregroundStyle(AppTheme.textPrimary)
                                .accessibilityAddTraits(.isHeader)
                            if group == .pending {
                                Text(loc("These positions are excluded from portfolio totals until their holdings and valuation are confirmed."))
                                    .font(.caption).foregroundStyle(AppTheme.warning)
                            }
                            FinanceCard(padding: 6) {
                                VStack(spacing: 0) {
                                    ForEach(Array(items.enumerated()), id: \.element.id) { index, position in
                                        NavigationLink(value: position) { PositionRow(position: position, share: portfolioShare(of: position)).padding(12) }
                                            .buttonStyle(.plain)
                                        if index < items.count - 1 { Divider().overlay(AppTheme.separator) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            if positionFilter != .all && !positions.contains(where: { positionFilter.includes($0) }) {
                Text(loc("No positions in this group.")).foregroundStyle(AppTheme.textSecondary).padding(.vertical, 12)
            }
        }
    }

    private enum PositionFilter: String, CaseIterable, Identifiable {
        case all, active, pending, closed
        var id: Self { self }
        static let groups: [Self] = [.active, .pending, .closed]
        var title: String {
            switch self {
            case .all: return loc("All positions")
            case .active: return loc("Active positions")
            case .pending: return loc("Pending confirmation")
            case .closed: return loc("Closed positions")
            }
        }
        func includes(_ position: InvestmentPosition) -> Bool {
            switch self {
            case .all: return true
            case .active: return position.hasCompleteValuation && position.quantity != 0
            case .pending: return !position.hasCompleteValuation
            case .closed: return position.hasCompleteValuation && position.quantity == 0
            }
        }
    }

}

struct RangePicker: View {
    @Binding var range: MarketRange
    var body: some View {
        Picker(loc("Range"), selection: $range) {
            ForEach(MarketRange.allCases) { Text($0.label).tag($0) }
        }
        .pickerStyle(.segmented).labelsHidden().frame(width: 220)
    }
}

struct ValueChart: View {
    let points: [ValuePoint]

    var body: some View {
        if points.count < 2 {
            Text(loc("Not enough price history yet. Record price updates to build the chart."))
                .font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 120)
        } else {
            let tint = AppTheme.accent
            Chart(points) { point in
                LineMark(x: .value(loc("Date"), point.date), y: .value(loc("Value"), point.valueEUR)).foregroundStyle(tint)
                AreaMark(x: .value(loc("Date"), point.date), y: .value(loc("Value"), point.valueEUR))
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom))
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartYAxis { AxisMarks { value in AxisGridLine().foregroundStyle(AppTheme.separator); AxisValueLabel { if let amount = value.as(Double.self) { Text(CurrencyFormatter.shownCompact(amount, code: "EUR")) } }.foregroundStyle(AppTheme.textSecondary) } }
            .frame(height: 220)
            .accessibilityElement()
            .accessibilityLabel(loc("Value over time"))
            .accessibilityValue("\(CurrencyFormatter.shownCompact(points.first?.valueEUR ?? 0)) → \(CurrencyFormatter.shownCompact(points.last?.valueEUR ?? 0))")
        }
    }
}

struct PositionRow: View {
    let position: InvestmentPosition
    /// Share of the portfolio, shown next to the type ("Stock · 14 %").
    var share: Double?

    /// Cash movements imported from a broker are tracked under an internal placeholder symbol.
    private var isCashPlaceholder: Bool { ["PORTFOLIO-CASH", "CFD-CASH"].contains(position.symbol) }

    var body: some View {
        HStack(spacing: 14) {
            Group {
                if isCashPlaceholder {
                    Image(systemName: "banknote")
                } else {
                    Text(String(position.symbol.prefix(4)))
                }
            }
            .font(.caption.weight(.bold)).foregroundStyle(AppTheme.accent)
            .frame(width: 44, height: 44)
            .background(AppTheme.accent.opacity(0.12), in: .circle)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(isCashPlaceholder ? loc("Portfolio cash") : position.name).font(.subheadline.weight(.medium)).foregroundStyle(AppTheme.textPrimary)
                Text(isCashPlaceholder ? loc("Deposits and withdrawals") : "\(position.symbol) · \(position.assetType.displayName)" + (share.map { " · " + CurrencyFormatter.percent($0, digits: 0) } ?? "")).font(.caption).foregroundStyle(AppTheme.textSecondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if position.hasCompleteValuation {
                CurrencyText(amount: position.currentValueEUR, code: "EUR", font: .subheadline.weight(.semibold).monospacedDigit(), animatesChanges: false)
                HStack(spacing: 6) {
                    Text(CurrencyFormatter.shown(position.unrealizedGainEUR, code: "EUR", signed: true))
                    Text(CurrencyFormatter.percent(position.returnPercentage, signed: true, digits: 2))
                }
                .font(.caption.monospacedDigit()).foregroundStyle(position.unrealizedGainEUR.signColor)
                } else { Label(loc("Holdings and valuation need confirmation"), systemImage: "exclamationmark.circle").font(.caption).foregroundStyle(AppTheme.warning) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
