import Foundation
import SwiftData

enum InvestmentAssetType: String, Codable, CaseIterable, Identifiable {
    case stock, etf, fund, crypto, other
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .stock: return loc("Stock")
        case .etf: return loc("ETF")
        case .fund: return loc("Fund")
        case .crypto: return loc("Cryptocurrency")
        case .other: return loc("Other")
        }
    }
}

@Model
final class InvestmentPosition {
    var id: UUID = UUID()
    var symbol: String = ""
    var name: String = ""
    var assetTypeRawValue: String = InvestmentAssetType.stock.rawValue
    var quantity: Double = 0
    /// Average purchase price in the asset's own currency.
    var averagePurchasePrice: Double = 0
    var currentPrice: Double = 0
    var currencyCode: String = "EUR"
    /// EUR per 1 unit of `currencyCode` at purchase time (weighted average).
    var averageFXRateToEUR: Double = 1
    /// EUR per 1 unit of `currencyCode` now.
    var currentFXRateToEUR: Double = 1
    var lastPriceUpdate: Date = Date()
    var createdAt: Date = Date()
    var isIncompleteHistory: Bool = false

    var hasCompleteValuation: Bool {
        let pending = name.lowercased()
        return !isIncompleteHistory && !pending.contains("pendiente") && !pending.contains("por confirmar")
            && currentFXRateToEUR > 0 && (quantity == 0 || currentPrice > 0)
    }

    init(
        symbol: String,
        name: String,
        assetType: InvestmentAssetType,
        quantity: Double,
        averagePurchasePrice: Double,
        currentPrice: Double,
        currencyCode: String = "EUR",
        averageFXRateToEUR: Double = 1,
        currentFXRateToEUR: Double = 1,
        lastPriceUpdate: Date = Date()
    ) {
        self.id = UUID()
        self.symbol = symbol
        self.name = name
        self.assetTypeRawValue = assetType.rawValue
        self.quantity = quantity
        self.averagePurchasePrice = averagePurchasePrice
        self.currentPrice = currentPrice
        self.currencyCode = currencyCode
        self.averageFXRateToEUR = averageFXRateToEUR
        self.currentFXRateToEUR = currentFXRateToEUR
        self.lastPriceUpdate = lastPriceUpdate
        self.createdAt = Date()
    }

    var assetType: InvestmentAssetType {
        get { InvestmentAssetType(rawValue: assetTypeRawValue) ?? .other }
        set { assetTypeRawValue = newValue.rawValue }
    }

    var investedCapitalNative: Double { quantity * averagePurchasePrice }
    var currentValueNative: Double { quantity * currentPrice }
    var investedCapitalEUR: Double { hasCompleteValuation ? investedCapitalNative * averageFXRateToEUR : 0 }
    var currentValueEUR: Double { hasCompleteValuation ? currentValueNative * currentFXRateToEUR : 0 }
    var unrealizedGainEUR: Double { currentValueEUR - investedCapitalEUR }
    var unrealizedGainNative: Double { currentValueNative - investedCapitalNative }

    /// Fraction (0.12 = 12 %), measured in EUR so FX moves are part of the return.
    var returnPercentage: Double {
        investedCapitalEUR > 0 ? unrealizedGainEUR / investedCapitalEUR : 0
    }
}
