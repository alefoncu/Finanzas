import Foundation
import SwiftData

enum InvestmentTransactionType: String, Codable, CaseIterable, Identifiable {
    case buy, sell, dividend, deposit, withdrawal, fee
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .buy: return loc("Buy")
        case .sell: return loc("Sell")
        case .dividend: return loc("Dividend")
        case .deposit: return loc("Deposit")
        case .withdrawal: return loc("Withdrawal")
        case .fee: return loc("Fee")
        }
    }

    /// Activity types that change the number of units held.
    var changesQuantity: Bool { self == .buy || self == .sell }
}

/// A record of historical portfolio activity. It never executes a real trade.
@Model
final class InvestmentTransaction {
    var id: UUID = UUID()
    var positionID: UUID?
    var symbol: String = ""
    var date: Date = Date()
    var transactionTypeRawValue: String = InvestmentTransactionType.buy.rawValue
    var quantity: Double = 0
    var price: Double = 0
    var currencyCode: String = "EUR"
    var fxRateToEUR: Double = 1
    var fees: Double = 0
    var notes: String = ""
    var importFingerprint: String?
    var originalTypeRawValue: String = ""
    var hasKnownAmount: Bool = true

    init(
        positionID: UUID?,
        symbol: String,
        date: Date,
        type: InvestmentTransactionType,
        quantity: Double,
        price: Double,
        currencyCode: String,
        fxRateToEUR: Double,
        fees: Double = 0,
        notes: String = ""
    ) {
        self.id = UUID()
        self.positionID = positionID
        self.symbol = symbol
        self.date = date
        self.transactionTypeRawValue = type.rawValue
        self.quantity = quantity
        self.price = price
        self.currencyCode = currencyCode
        self.fxRateToEUR = fxRateToEUR
        self.fees = fees
        self.notes = notes
    }

    var transactionType: InvestmentTransactionType {
        get { InvestmentTransactionType(rawValue: transactionTypeRawValue) ?? .buy }
        set { transactionTypeRawValue = newValue.rawValue }
    }

    /// Gross cash amount in the asset currency (quantity × price, or just `price` for cash events).
    var grossAmount: Double {
        transactionType.changesQuantity ? quantity * price : price
    }
}

/// A manually recorded price observation; the raw material for performance charts.
@Model
final class PriceEntry {
    var id: UUID = UUID()
    var symbol: String = ""
    var date: Date = Date()
    var price: Double = 0
    var fxRateToEUR: Double = 1

    init(symbol: String, date: Date, price: Double, fxRateToEUR: Double) {
        self.id = UUID()
        self.symbol = symbol
        self.date = date
        self.price = price
        self.fxRateToEUR = fxRateToEUR
    }
}
