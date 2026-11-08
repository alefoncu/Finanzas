import Foundation

/// Reconstructs documented crypto units without counting staking transfers as purchases.
/// Quotes remain historical observations, never live market prices.
enum CryptoHoldings {
    struct Holding: Identifiable {
        let symbol: String
        let quantity: Double
        let price: Double
        let currency: String
        let date: Date
        let hasUnmatchedWithdrawal: Bool
        let fxRateToEUR: Double
        var estimatedValueEUR: Double? {
            guard !hasUnmatchedWithdrawal, quantity > 0, price > 0, fxRateToEUR > 0,
                  value.isFinite, fxRateToEUR.isFinite else { return nil }
            return value * fxRateToEUR
        }
        var id: String { symbol }
        var value: Double { quantity * price }
    }

    static func isCryptoActivity(_ tx: InvestmentTransaction) -> Bool {
        tx.notes.localizedCaseInsensitiveContains("Cripto") ||
        tx.notes.localizedCaseInsensitiveContains("crypto") ||
        ["Recompensa de staking", "Staking", "Comprar - Revolut X"].contains(tx.originalTypeRawValue)
    }

    static func derive(positions: [InvestmentPosition], transactions: [InvestmentTransaction]) -> [Holding] {
        let cryptoIDs = Set(positions.filter { $0.assetType == .crypto }.map(\.id))
        let activities = transactions.filter {
            $0.positionID.map { cryptoIDs.contains($0) } == true ||
            isCryptoActivity($0)
        }
        return Dictionary(grouping: activities.filter { !["USD", "EUR", "PORTFOLIO-CASH", "CFD-CASH"].contains($0.symbol) }, by: { $0.symbol.uppercased() })
            .compactMap { symbol, trades in
                var units = 0.0
                var unmatched = false
                for tx in trades.sorted(by: { $0.date < $1.date }) {
                    let reward = tx.originalTypeRawValue == "Recompensa de staking" ||
                        tx.notes.contains("Tipo original: Recompensa de staking.")
                    var quantity = tx.quantity
                    // Earlier imports retained reward units in their local audit notes.
                    if quantity == 0,
                       let range = tx.notes.range(of: #"Unidades: ([0-9]+(?:\.[0-9]+)?)"#, options: .regularExpression) {
                        quantity = Double(tx.notes[range].dropFirst("Unidades: ".count)) ?? 0
                    }
                    if tx.transactionType == .buy || reward { units += quantity }
                    if tx.transactionType == .sell || tx.transactionType == .withdrawal {
                        if quantity > units { unmatched = true }
                        units = max(0, units - quantity)
                    }
                }
                guard units > 0 || unmatched else { return nil }
                let position = positions.first { $0.symbol.uppercased() == symbol }
                let lastTrade = trades.filter { $0.transactionType == .buy && $0.price > 0 }.max { $0.date < $1.date }
                // Legacy holdings already carry the exact export quote for BTC/SOL.
                let legacyQuote = position.map { $0.name.contains("historial importado") && $0.currentPrice > 0 } ?? false
                let lastPricedActivity = trades.filter { $0.price > 0 }.max { $0.date < $1.date }
                // Keep the price, currency and FX from the same observation.
                // Legacy position quotes have no reliable currency metadata: only use
                // them when the statement agrees with the position currency.
                let useLegacy = legacyQuote && position?.currencyCode == "EUR" && lastTrade?.currencyCode == "EUR"
                let currency = useLegacy ? position!.currencyCode : lastTrade?.currencyCode ?? lastPricedActivity?.currencyCode ?? "EUR"
                let fx = currency == "EUR" ? 1 : (useLegacy ? position!.currentFXRateToEUR : lastTrade?.fxRateToEUR ?? 0)
                return Holding(symbol: symbol, quantity: units,
                    price: useLegacy ? position!.currentPrice : lastTrade?.price ?? 0,
                    currency: currency, date: useLegacy ? position!.lastPriceUpdate : lastTrade?.date ?? trades[0].date,
                    hasUnmatchedWithdrawal: unmatched, fxRateToEUR: fx)
            }.sorted { $0.symbol < $1.symbol }
    }
}
