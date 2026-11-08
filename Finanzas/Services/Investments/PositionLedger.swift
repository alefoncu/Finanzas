import Foundation

/// Position state derived from activity, using the average-cost method.
struct LedgerState: Equatable {
    var quantity: Double = 0
    var averagePrice: Double = 0
    var averageFXRateToEUR: Double = 1
    var realizedGainNative: Double = 0
    var dividendsNative: Double = 0
    var feesNative: Double = 0
    /// True when a sale exceeded the units held (the excess is ignored).
    var hadOversell = false

    var costBasisNative: Double { quantity * averagePrice }
}

enum PositionLedger {
    static func derive(from transactions: [InvestmentTransaction]) -> LedgerState {
        var state = LedgerState()
        var costNative = 0.0
        var costEUR = 0.0

        // Same-day trades: buys first, so a sale is never wrongly flagged as an oversell.
        let ordered = transactions.sorted {
            if $0.date != $1.date { return $0.date < $1.date }
            return ($0.transactionType == .buy ? 0 : 1) < ($1.transactionType == .buy ? 0 : 1)
        }
        for tx in ordered {
            switch tx.transactionType {
            case .buy:
                let cost = tx.quantity * tx.price + tx.fees
                costNative += cost
                costEUR += cost * tx.fxRateToEUR
                state.quantity += tx.quantity
                state.feesNative += tx.fees
            case .sell:
                guard state.quantity > 0 else { state.hadOversell = true; continue }
                let sold = min(tx.quantity, state.quantity)
                if tx.quantity > state.quantity + 1e-9 { state.hadOversell = true }
                let avg = costNative / state.quantity
                let avgEUR = costEUR / state.quantity
                state.realizedGainNative += sold * (tx.price - avg) - tx.fees
                costNative -= avg * sold
                costEUR -= avgEUR * sold
                state.quantity -= sold
                state.feesNative += tx.fees
                if state.quantity < 1e-9 { state.quantity = 0; costNative = 0; costEUR = 0 }
            case .dividend:
                state.dividendsNative += tx.price
            case .fee:
                state.feesNative += tx.price
            case .deposit, .withdrawal:
                break
            }
        }

        if state.quantity > 0 {
            state.averagePrice = costNative / state.quantity
            state.averageFXRateToEUR = costNative > 0 ? costEUR / costNative : 1
        }
        return state
    }

    /// Writes the derived quantity / average price back to the position.
    static func apply(_ state: LedgerState, to position: InvestmentPosition) {
        position.quantity = state.quantity
        position.averagePurchasePrice = state.averagePrice
        position.averageFXRateToEUR = state.averageFXRateToEUR
    }
}

/// Price observations of one position: manual entries plus every priced trade.
enum PriceHistory {
    struct Point: Equatable {
        let date: Date
        let price: Double
        let fxRateToEUR: Double
    }

    static func points(
        for position: InvestmentPosition,
        entries: [PriceEntry],
        transactions: [InvestmentTransaction]
    ) -> [Point] {
        let symbol = position.symbol.uppercased()
        var result = entries.filter { $0.symbol.uppercased() == symbol }
            .map { Point(date: $0.date, price: $0.price, fxRateToEUR: $0.fxRateToEUR) }
        result += transactions
            .filter { ($0.positionID == position.id || ($0.positionID == nil && $0.symbol.uppercased() == symbol)) && $0.currencyCode == position.currencyCode && $0.hasKnownAmount && $0.fxRateToEUR > 0 && $0.transactionType.changesQuantity && $0.price > 0 }
            .map { Point(date: $0.date, price: $0.price, fxRateToEUR: $0.fxRateToEUR) }
        result.append(Point(date: position.lastPriceUpdate, price: position.currentPrice, fxRateToEUR: position.currentFXRateToEUR))
        return result.sorted { $0.date < $1.date }
    }
}
