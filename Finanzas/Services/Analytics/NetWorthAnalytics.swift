import Foundation

/// Extra assets the model can grow into (real estate, vehicles, crypto…) without rewriting the maths.
struct OtherAsset: Identifiable, Equatable {
    let id: UUID
    let name: String
    let valueEUR: Double
}

struct NetWorthSummary: Equatable {
    let cash: Double
    let investments: Double
    let otherAssets: Double
    let debt: Double

    var totalAssets: Double { cash + investments + otherAssets }
    var netWorth: Double { totalAssets - debt }

    /// Share of tracked assets held as investments (0…1).
    var investmentShare: Double { totalAssets > 0 ? investments / totalAssets : 0 }
}

enum NetWorthAnalytics {
    static func summary(
        cash: Double,
        positions: [InvestmentPosition],
        loans: [Loan],
        otherAssets: [OtherAsset] = []
    ) -> NetWorthSummary {
        NetWorthSummary(
            cash: cash,
            investments: InvestmentAnalytics.portfolioValueEUR(positions),
            otherAssets: otherAssets.reduce(0) { $0 + $1.valueEUR },
            debt: LoanAnalytics.totalDebt(loans)
        )
    }
}
