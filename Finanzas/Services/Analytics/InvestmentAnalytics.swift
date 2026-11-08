import Foundation

struct AllocationSlice: Identifiable, Equatable {
    let id: String
    let label: String
    let valueEUR: Double
    let share: Double
}

struct PortfolioConcentration: Equatable {
    let topShare: Double
    let topThreeShare: Double
    /// Herfindahl–Hirschman index (1 = a single holding).
    let herfindahl: Double
}

struct ValuePoint: Identifiable, Equatable {
    let date: Date
    let valueEUR: Double
    var id: Date { date }
}

/// Descriptive analytics only. No recommendations.
enum InvestmentAnalytics {

    static func portfolioValueEUR(_ positions: [InvestmentPosition]) -> Double {
        positions.reduce(0) { $0 + $1.currentValueEUR }
    }

    static func investedCapitalEUR(_ positions: [InvestmentPosition]) -> Double {
        positions.reduce(0) { $0 + $1.investedCapitalEUR }
    }

    static func totalGainEUR(_ positions: [InvestmentPosition]) -> Double {
        portfolioValueEUR(positions) - investedCapitalEUR(positions)
    }

    /// Fraction (0.124 = 12.4 %).
    static func returnPercentage(_ positions: [InvestmentPosition]) -> Double {
        let invested = investedCapitalEUR(positions)
        return invested > 0 ? totalGainEUR(positions) / invested : 0
    }

    static func allocationByAsset(_ positions: [InvestmentPosition]) -> [AllocationSlice] {
        let total = portfolioValueEUR(positions)
        guard total > 0 else { return [] }
        return positions
            .filter { $0.currentValueEUR > 0 }
            .map { AllocationSlice(id: $0.id.uuidString, label: $0.symbol, valueEUR: $0.currentValueEUR, share: $0.currentValueEUR / total) }
            .sorted { $0.valueEUR > $1.valueEUR }
    }

    static func allocationByAssetType(_ positions: [InvestmentPosition]) -> [AllocationSlice] {
        let total = portfolioValueEUR(positions)
        guard total > 0 else { return [] }
        var sums: [InvestmentAssetType: Double] = [:]
        for p in positions { sums[p.assetType, default: 0] += p.currentValueEUR }
        return sums.filter { $0.value > 0 }
            .map { AllocationSlice(id: $0.key.rawValue, label: $0.key.displayName, valueEUR: $0.value, share: $0.value / total) }
            .sorted { $0.valueEUR > $1.valueEUR }
    }

    static func largestPosition(_ positions: [InvestmentPosition]) -> InvestmentPosition? {
        positions.max { $0.currentValueEUR < $1.currentValueEUR }
    }

    static func portfolioConcentration(_ positions: [InvestmentPosition]) -> PortfolioConcentration {
        let shares = allocationByAsset(positions).map(\.share)
        return PortfolioConcentration(
            topShare: shares.first ?? 0,
            topThreeShare: shares.prefix(3).reduce(0, +),
            herfindahl: shares.reduce(0) { $0 + $1 * $1 }
        )
    }

    // MARK: History

    /// Value of one position (EUR) over time, from recorded prices and trades.
    static func valueSeries(
        positions: [InvestmentPosition],
        entries: [PriceEntry],
        transactions: [InvestmentTransaction],
        range: MarketRange,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [ValuePoint] {
        guard !positions.isEmpty else { return [] }

        struct Series {
            let prices: [PriceHistory.Point]
            let trades: [InvestmentTransaction]
        }
        let series: [Series] = positions.filter { position in
            position.hasCompleteValuation && !transactions.contains { $0.positionID == position.id && $0.importFingerprint != nil }
        }.map { position in
            let trades = transactions.filter { $0.positionID == position.id || ($0.positionID == nil && $0.symbol.uppercased() == position.symbol.uppercased()) }
            return Series(prices: PriceHistory.points(for: position, entries: entries, transactions: transactions), trades: trades)
        }
        let earliest = series.flatMap { $0.trades.map(\.date) + $0.prices.map(\.date) }.min() ?? now
        let start = max(range.startDate(now: now, calendar: calendar) ?? earliest, earliest)
        guard start < now else { return [] }

        let stepCount = 48
        let interval = now.timeIntervalSince(start) / Double(stepCount)
        let dates = (0...stepCount).map { start.addingTimeInterval(interval * Double($0)) }

        return dates.map { date in
            var total = 0.0
            for s in series {
                let held = PositionLedger.derive(from: s.trades.filter { $0.date <= date }).quantity
                guard held > 0, let valuation = interpolate(s.prices, at: date) else { continue }
                total += held * valuation.price * valuation.fxRateToEUR
            }
            return ValuePoint(date: date, valueEUR: total)
        }
    }

    /// Linear interpolation between recorded prices; flat outside the known span.
    static func interpolate(_ points: [PriceHistory.Point], at date: Date) -> (price: Double, fxRateToEUR: Double)? {
        guard let first = points.first, let last = points.last else { return nil }
        if date <= first.date { return (first.price, first.fxRateToEUR) }
        if date >= last.date { return (last.price, last.fxRateToEUR) }
        for index in 1..<points.count where points[index].date >= date {
            let a = points[index - 1], b = points[index]
            let span = b.date.timeIntervalSince(a.date)
            let t = span > 0 ? date.timeIntervalSince(a.date) / span : 1
            return (a.price + (b.price - a.price) * t, a.fxRateToEUR + (b.fxRateToEUR - a.fxRateToEUR) * t)
        }
        return (last.price, last.fxRateToEUR)
    }
}
