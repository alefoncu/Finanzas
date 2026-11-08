import Foundation
import Testing
import SwiftData
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Fixed expenses and card repayment detection")
struct DetectionRegressionTests {
    @Test func importAuditLabelDoesNotHideKnownSubscription() {
        let tx = TestSupport.tx(23, .expense, .subscriptions, 2026, 9, 7, merchant: "OpenAI")
        tx.note = "Revolut.csv · fila 997 · Revolut\nConsumo: Pago externo liquidado"
        #expect(RecurringDetector.knownSubscription(for: tx)?.name == "OpenAI")
        #expect(RecurringDetector.detect([tx], now: TestSupport.date(2026, 10, 9)).count == 1)
        let other = TestSupport.tx(10, .expense, .subscriptions, 2026, 9, 10, merchant: "OpenAI")
        #expect(RecurringDetector.detect([tx, other], now: TestSupport.date(2026, 10, 9)).count == 2)
    }
    @Test func monthlyAppleChargeCanCrossCalendarMonthBoundaries() throws {
        let payments = [(3, 2), (3, 31), (5, 4), (6, 1), (7, 2), (7, 31), (8, 31), (10, 1)]
            .map { TestSupport.tx(9.99, .expense, .subscriptions, 2026, $0.0, $0.1, merchant: "Apple.com/bill") }
        let candidate = try #require(RecurringDetector.detect(payments, now: TestSupport.date(2026, 10, 9)).first)
        #expect(candidate.key == "APPLE|AMOUNT:999")
        #expect(candidate.intervalMonths == 1)
    }
    @Test func appleSubscriptionsAreSeparatedByAmountAcrossBankNames() throws {
        let claude = [TestSupport.tx(22, .expense, .other, 2026, 8, 27, merchant: "Apple"),
                      TestSupport.tx(22, .expense, .subscriptions, 2026, 9, 27, merchant: "APPLE.COM/BILL")]
        let cloud = [TestSupport.tx(9.99, .expense, .subscriptions, 2026, 9, 1, merchant: "Apple.com/bill"),
                     TestSupport.tx(9.99, .expense, .subscriptions, 2026, 10, 1, merchant: "Apple.com/bill")]
        let found = RecurringDetector.detect(claude + cloud, now: TestSupport.date(2026, 10, 9))
        #expect(Set(found.map(\.key)) == ["APPLE|AMOUNT:2200", "APPLE|AMOUNT:999"])
        let payment = RecurringPayment(merchantKey: "APPLE|AMOUNT:2200", name: "Claude", amount: 22, category: .subscriptions, dayOfMonth: 27)
        #expect(!RecurringAnalytics.isPaid(payment, in: cloud, month: TestSupport.date(2026, 10, 9)))
        let due = try #require(RecurringAnalytics.schedule(confirmed: [payment], transactions: cloud, now: TestSupport.date(2026, 10, 9)).first)
        #expect(Calendar.current.isDate(due.date, inSameDayAs: TestSupport.date(2026, 10, 27)))
        #expect(RecurringDetector.detect(claude + cloud, excluding: [payment.merchantKey], now: TestSupport.date(2026, 10, 9)).count == 1)
        #expect(!RecurringDetector.isAppleBilling(TestSupport.tx(22, .expense, .transfers, merchant: "Una recarga de Apple Pay")))
    }

    @Test func genericBankRentUsesFullDescriptionAndRemainsReviewable() throws {
        let payments = [rent(1, "Transfer completed | Alquiler Enero Alejandro Ejemplo"),
                        rent(2, "Transfer completed | Alquiler Febrero Alejandro Ejemplo"),
                        rent(3, "Transfer completed | Alquiler Marzo Alejandro Ejemplo")]
        for tx in payments { tx.merchantName = "Transfer completed" }
        let unrelated = rent(3, "Transfer completed | Pago a otra persona")
        unrelated.merchantName = "Transfer completed"
        let candidate = try #require(RecurringDetector.detect(payments + [unrelated], now: TestSupport.date(2026, 10, 9)).first)
        #expect(candidate.occurrences == 3)
        #expect(candidate.category == .housing)
        #expect(!RecurringDetector.matches(unrelated, key: candidate.key))
    }

    @Test func electricityBillsCanVaryInAmountAndInvoiceReference() throws {
        let payments = [TestSupport.tx(40, .expense, .other, 2026, 7, 15, merchant: "ENDESA FACTURA 123"),
                        TestSupport.tx(85, .expense, .other, 2026, 8, 15, merchant: "ENDESA FACTURA 456"),
                        TestSupport.tx(60, .expense, .other, 2026, 9, 15, merchant: "ENDESA FACTURA 789")]
        let candidate = try #require(RecurringDetector.detect(payments, now: TestSupport.date(2026, 10, 9)).first)
        #expect(candidate.name == "Endesa")
        #expect(candidate.category == .housing)
        #expect(candidate.typicalAmount == 60)
    }

    func rent(_ month: Int, _ description: String, transfer: Bool = false) -> FinanceTransaction {
        FinanceTransaction(amount: 850, date: TestSupport.date(2026, month, 2), category: .other, type: .expense,
                           originalDescription: description, source: .bankImport, isInternalTransfer: transfer)
    }

    @Test func rentWithHolderNameAndChangingMonthIsOnePayment() throws {
        let august = rent(8, "TRANSFERENCIA ALEJANDRO EJEMPLO ALQUILER AGOSTO 2026", transfer: true)
        let september = rent(9, "TRANSFERENCIA ALEJANDRO EJEMPLO ALQUILER SEPTIEMBRE 2026", transfer: true)
        let candidate = try #require(RecurringDetector.detect([august, september], now: TestSupport.date(2026, 10, 1)).first)
        #expect(candidate.occurrences == 2)
        #expect(candidate.category == .housing)
        #expect(candidate.intervalMonths == 1)
        #expect(candidate.typicalAmount == 850)
        let payment = RecurringPayment(merchantKey: candidate.key, name: "Alquiler", amount: 850, category: .housing, dayOfMonth: 2)
        let october = rent(10, "TRANSFERENCIA ALEJANDRO EJEMPLO ALQUILER OCTUBRE 2026", transfer: true)
        #expect(RecurringAnalytics.isPaid(payment, in: [october], month: october.date))
        #expect(RecurringDetector.detect([august, september], excluding: [candidate.key], now: TestSupport.date(2026, 10, 1)).isEmpty)
    }

    @Test func rentWithHolderNameIsNotAnInternalTransferOnImport() {
        let config = OwnAccountsConfig(banks: OwnAccountsConfig.defaultBanks, ownNames: ["ALEJANDRO EJEMPLO"])
        #expect(InternalTransferDetector.textVerdict(description: "TRANSFERENCIA ALEJANDRO EJEMPLO ALQUILER SEPTIEMBRE 2026", bankName: "BBVA", config: config) == nil)
        #expect(InternalTransferDetector.textVerdict(description: "TRANSFERENCIA ALEJANDRO EJEMPLO", bankName: "BBVA", config: config) != nil)
    }

    @Test func singleExplicitRentIsSuggestedButCarRentalIsNot() {
        let tx = rent(10, "ALEJANDRO EJEMPLO ALQUILER OCTUBRE 2026")
        #expect(RecurringDetector.detect([tx], now: TestSupport.date(2026, 10, 9)).count == 1)
        #expect(!RecurringDetector.isRent("ALQUILER COCHE"))
    }

    @Test func insuranceHasQuarterlyRhythmDespiteSmallPriceChange() throws {
        let insurance = [TestSupport.tx(120, .expense, .insurance, 2026, 3, 15, merchant: "Mapfre"),
                         TestSupport.tx(122, .expense, .insurance, 2026, 6, 15, merchant: "Mapfre"),
                         TestSupport.tx(125, .expense, .insurance, 2026, 9, 15, merchant: "Mapfre")]
        let candidate = try #require(RecurringDetector.detect(insurance, now: TestSupport.date(2026, 10, 9)).first)
        #expect(candidate.intervalMonths == 3)
        #expect(candidate.typicalAmount == 122)
        let payment = RecurringPayment(merchantKey: candidate.key, name: candidate.name, amount: candidate.typicalAmount, category: candidate.category, dayOfMonth: candidate.dayOfMonth)
        payment.intervalMonths = candidate.intervalMonths
        payment.monthOfYear = 9
        #expect(RecurringAnalytics.monthlyTotal([payment]) == 122.0 / 3)
        let due = try #require(RecurringAnalytics.schedule(confirmed: [payment], transactions: insurance, now: TestSupport.date(2026, 10, 9)).first)
        #expect(Calendar.current.component(.month, from: due.date) == 12)
    }

    @Test func annualInsuranceRemainsDetectableAfterFortyFiveDays() throws {
        let payments = [TestSupport.tx(450, .expense, .insurance, 2025, 1, 15, merchant: "Mapfre"),
                        TestSupport.tx(470, .expense, .insurance, 2026, 1, 15, merchant: "Mapfre")]
        let candidate = try #require(RecurringDetector.detect(payments, now: TestSupport.date(2026, 10, 9)).first)
        #expect(candidate.intervalMonths == 12)
    }

    @Test func cardRepaymentsRemainVisibleWithoutCountingPurchasesOrIncomingMirror() {
        let debit = FinanceTransaction(amount: 500, date: TestSupport.date(2026, 10, 3), category: .transfers, type: .expense,
                                       originalDescription: "RECIBO MES ANTERIOR TARJETA", isInternalTransfer: true)
        let credit = FinanceTransaction(amount: 500, date: debit.date, category: .transfers, type: .income,
                                        originalDescription: "INGRESO DESDE CUENTA", isInternalTransfer: true)
        let purchase = FinanceTransaction(amount: 50, date: debit.date, category: .shopping, type: .expense,
                                          originalDescription: "COMPRA TARJETA TIENDA")
        let september = FinanceTransaction(amount: 300, date: TestSupport.date(2026, 9, 3), category: .transfers, type: .expense,
                                            originalDescription: "MONTHLY CARD DEBIT", isInternalTransfer: true)
        let all = [debit, credit, purchase, september]
        #expect(CreditCardAnalytics.total(all, month: debit.date) == 500)
        #expect(CreditCardAnalytics.total(all, month: september.date) == 300)
        #expect(!CreditCardAnalytics.isRepayment(purchase))
        #expect(!debit.countsInFlow)
        #expect(RecurringDetector.detect(all, now: TestSupport.date(2026, 10, 9)).isEmpty)
    }

    @Test @MainActor func existingImportsAreRepairedOnceAfterSafetyCopy() throws {
        let container = try SchemaRegistry.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let tx = rent(9, "TRANSFERENCIA ALEJANDRO EJEMPLO ALQUILER SEPTIEMBRE 2026", transfer: true)
        let position = InvestmentPosition(symbol: "BTC", name: "BTC", assetType: .other, quantity: 0, averagePurchasePrice: 0, currentPrice: 0)
        position.isIncompleteHistory = true
        let trade = InvestmentTransaction(positionID: position.id, symbol: "BTC", date: tx.date, type: .buy, quantity: 0.1, price: 70000, currencyCode: "EUR", fxRateToEUR: 1, notes: "[crypto]")
        let ownTransfer = TestSupport.tx(300, .expense, .transfers, transfer: true, merchant: "Revolut")
        context.insert(tx); context.insert(position); context.insert(trade); context.insert(ownTransfer)
        try context.save()
        var copies = 0
        let config = OwnAccountsConfig(banks: OwnAccountsConfig.defaultBanks, ownNames: ["ALEJANDRO EJEMPLO"])
        let count = try ImportClassificationRepair.repair(context: context, config: config) {
            #expect(tx.isInternalTransfer)
            #expect(position.assetType == .other)
            copies += 1
        }
        #expect(count == 2)
        #expect(copies == 1)
        #expect(tx.category == .housing && tx.countsInFlow)
        #expect(ownTransfer.isInternalTransfer)
        #expect(position.assetType == .crypto)
        #expect(!position.hasCompleteValuation && position.quantity == 0)
        #expect(try ImportClassificationRepair.repair(context: context, config: config, beforeRepair: { copies += 1 }) == 0)
        #expect(copies == 1)
    }

    @Test @MainActor func cryptoImportUsesItsOwnAssetTypeWithoutInventingAValuation() throws {
        let container = try SchemaRegistry.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let preview = try InvestmentImportTests().parse("""
        Symbol,Type,Quantity,Price,Value,Fees,Date
        BTC,Compra,"0,1","70.000,00€","7.000,00€","0,00€","2 ene 2026, 13:15:53"
        """)
        try InvestmentStatementImportService.commit(preview, fileName: "crypto.csv", in: context)
        let position = try #require(context.fetch(FetchDescriptor<InvestmentPosition>()).first)
        let activities = try context.fetch(FetchDescriptor<InvestmentTransaction>())
        #expect(position.assetType == .crypto)
        #expect(!position.hasCompleteValuation)
        let holding = try #require(CryptoHoldings.derive(positions: [position], transactions: activities).first)
        #expect(holding.quantity == 0.1)
        #expect(holding.price == 70000)
        #expect(try context.fetchCount(FetchDescriptor<FinanceTransaction>()) == 0)
    }

    @Test func confirmedPersonalCategoriesAndRentTransfersToOwnBankStayExcluded() {
        let confirmed = rent(10, "TRANSFERENCIA EJEMPLO ALQUILER OCTUBRE 2026", transfer: true)
        confirmed.categoryWasConfirmed = true
        let ownBank = rent(10, "TRANSFERENCIA REVOLUT ALQUILER OCTUBRE 2026", transfer: true)
        ownBank.bankName = "BBVA"
        #expect(RecurringDetector.detect([confirmed, ownBank], now: TestSupport.date(2026, 10, 9)).isEmpty)
    }

    @Test func ordinaryOwnAccountTransfersAreStillExcluded() {
        let payments = [TestSupport.tx(300, .expense, .transfers, 2026, 8, 2, transfer: true, merchant: "Revolut"),
                        TestSupport.tx(300, .expense, .transfers, 2026, 9, 2, transfer: true, merchant: "Revolut")]
        #expect(RecurringDetector.detect(payments, now: TestSupport.date(2026, 10, 1)).isEmpty)
    }
}
