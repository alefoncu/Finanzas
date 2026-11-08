import Foundation

/// A presentation snapshot. Historical estimates never change confirmed wealth or returns.
struct PortfolioOverview {
    let confirmedValueEUR: Double
    let estimatedCryptoValueEUR: Double
    let crypto: [CryptoHoldings.Holding]
    let allocation: [AllocationSlice]
    let allocationByType: [AllocationSlice]
    var displayedValueEUR: Double { confirmedValueEUR + estimatedCryptoValueEUR }
    var unconvertedCryptoTotals: [(currency: String, value: Double)] {
        Dictionary(grouping: crypto.filter { $0.estimatedValueEUR == nil && !$0.hasUnmatchedWithdrawal && $0.price > 0 }, by: \.currency)
            .map { (currency: $0.key, value: $0.value.reduce(0) { $0 + $1.value }) }
            .sorted { $0.currency < $1.currency }
    }
    var unresolvedCryptoCount: Int { crypto.filter { $0.estimatedValueEUR == nil }.count }

    init(positions: [InvestmentPosition], transactions: [InvestmentTransaction]) {
        confirmedValueEUR = InvestmentAnalytics.portfolioValueEUR(positions)
        let confirmedSymbols = Set(positions.filter { $0.hasCompleteValuation && $0.quantity > 0 }.map { $0.symbol.uppercased() })
        crypto = CryptoHoldings.derive(positions: positions, transactions: transactions)
            .filter { !confirmedSymbols.contains($0.symbol.uppercased()) }
        estimatedCryptoValueEUR = crypto.compactMap(\.estimatedValueEUR).reduce(0, +)
        let total = confirmedValueEUR + estimatedCryptoValueEUR
        var assets = positions.filter { $0.currentValueEUR > 0 }.map {
            (id: $0.id.uuidString, label: $0.symbol, value: $0.currentValueEUR)
        }
        assets += crypto.compactMap { holding in
            guard let value = holding.estimatedValueEUR, value > 0 else { return nil }
            return (id: "crypto-" + holding.symbol, label: holding.symbol + " *", value: value)
        }
        allocation = assets.map { AllocationSlice(id: $0.id, label: $0.label, valueEUR: $0.value, share: total > 0 ? $0.value / total : 0) }
            .sorted { $0.valueEUR > $1.valueEUR }
        var types: [InvestmentAssetType: Double] = [:]
        for position in positions { types[position.assetType, default: 0] += position.currentValueEUR }
        types[.crypto, default: 0] += estimatedCryptoValueEUR
        allocationByType = types.filter { $0.value > 0 }.map {
            AllocationSlice(id: $0.key.rawValue, label: $0.key.displayName, valueEUR: $0.value, share: total > 0 ? $0.value / total : 0)
        }.sorted { $0.valueEUR > $1.valueEUR }
    }
}
