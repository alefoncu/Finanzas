import Foundation
import Testing
@testable import FinanceLogic

@Suite("Portfolio overview")
struct PortfolioOverviewTests {
    private func trade(_ symbol: String = "BTC", currency: String = "EUR", fx: Double = 1) -> InvestmentTransaction {
        InvestmentTransaction(positionID: nil, symbol: symbol, date: Date(timeIntervalSince1970: 100), type: .buy,
                              quantity: 2, price: 100, currencyCode: currency, fxRateToEUR: fx, notes: "crypto")
    }

    @Test func estimatesAreVisibleWithoutChangingConfirmedReturns() {
        let stock = InvestmentPosition(symbol: "A", name: "A", assetType: .stock, quantity: 1, averagePurchasePrice: 40, currentPrice: 50)
        let snapshot = PortfolioOverview(positions: [stock], transactions: [trade()])
        #expect(snapshot.confirmedValueEUR == 50)
        #expect(snapshot.estimatedCryptoValueEUR == 200)
        #expect(snapshot.displayedValueEUR == 250)
        #expect(InvestmentAnalytics.totalGainEUR([stock]) == 10)
        #expect(abs(snapshot.allocation.map(\.share).reduce(0, +) - 1) < 1e-10)
        #expect(snapshot.allocationByType.first?.id == "crypto")
    }

    @Test func confirmingCryptoDoesNotCountItTwice() {
        let position = InvestmentPosition(symbol: "BTC", name: "Bitcoin", assetType: .crypto, quantity: 3, averagePurchasePrice: 90, currentPrice: 120)
        let tx = trade(); tx.positionID = position.id
        let snapshot = PortfolioOverview(positions: [position], transactions: [tx])
        #expect(snapshot.displayedValueEUR == 360)
        #expect(snapshot.crypto.isEmpty)
        #expect(snapshot.allocation.count == 1)
    }

    @Test func unknownFXDoesNotTreatDollarsAsEuros() {
        let snapshot = PortfolioOverview(positions: [], transactions: [trade(currency: "USD", fx: 0)])
        #expect(snapshot.displayedValueEUR == 0)
        #expect(snapshot.crypto.first?.value == 200)
        #expect(snapshot.unresolvedCryptoCount == 1)
        #expect(snapshot.allocation.isEmpty)
        let converted = PortfolioOverview(positions: [], transactions: [trade(currency: "USD", fx: 0.9)])
        #expect(converted.estimatedCryptoValueEUR == 180)
    }

    @Test func unmatchedWithdrawalIsNotValued() {
        let withdrawal = trade(); withdrawal.transactionType = .withdrawal; withdrawal.quantity = 5
        withdrawal.date = Date(timeIntervalSince1970: 200)
        let snapshot = PortfolioOverview(positions: [], transactions: [trade(), withdrawal])
        #expect(snapshot.crypto.count == 1)
        #expect(snapshot.estimatedCryptoValueEUR == 0)
        #expect(snapshot.unresolvedCryptoCount == 1)
    }

    @Test func priceAndCurrencyComeFromSameTrade() {
        let buy = trade(currency: "USD", fx: 0.9)
        let sale = trade(currency: "EUR"); sale.transactionType = .sell; sale.quantity = 1
        sale.date = Date(timeIntervalSince1970: 200)
        let holding = CryptoHoldings.derive(positions: [], transactions: [buy, sale])[0]
        #expect(holding.currency == "USD")
        #expect(holding.estimatedValueEUR == 90)
    }
    @Test func legacyDollarQuoteDoesNotSupplyADefaultExchangeRate() {
        let position = InvestmentPosition(symbol: "BTC", name: "BTC · historial importado", assetType: .crypto,
                                          quantity: 0, averagePurchasePrice: 0, currentPrice: 120, currencyCode: "USD")
        position.isIncompleteHistory = true
        let buy = trade(currency: "USD", fx: 0); buy.positionID = position.id
        let snapshot = PortfolioOverview(positions: [position], transactions: [buy])
        #expect(snapshot.crypto.first?.currency == "USD")
        #expect(snapshot.estimatedCryptoValueEUR == 0)
        #expect(snapshot.unresolvedCryptoCount == 1)
    }

    @Test func zeroPlaceholderDoesNotHideDocumentedCrypto() {
        let placeholder = InvestmentPosition(symbol: "BTC", name: "BTC", assetType: .crypto,
                                             quantity: 0, averagePurchasePrice: 0, currentPrice: 0)
        let buy = trade(currency: "USD", fx: 0); buy.positionID = placeholder.id
        let snapshot = PortfolioOverview(positions: [placeholder], transactions: [buy])
        #expect(snapshot.crypto.count == 1)
        #expect(snapshot.unconvertedCryptoTotals.first?.currency == "USD")
        #expect(snapshot.unconvertedCryptoTotals.first?.value == 200)
        #expect(snapshot.displayedValueEUR == 0)
    }

}
