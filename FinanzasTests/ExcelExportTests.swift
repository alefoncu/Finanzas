import Testing
import Foundation
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite struct ExcelExportTests {
    @Test func buildsAValidWorkbook() throws {
        var bundle = ExportBundle()
        let loanID = UUID()
        bundle.transactions = [
            .init(id: UUID(), amount: 2000, date: TestSupport.date(2026, 9, 1), note: "", category: "salary", type: "income", originalDescription: "NOMINA", merchantName: "Empresa & Co", source: "manual", accountLastDigits: "1234", bankName: "BBVA", isInternalTransfer: false),
            .init(id: UUID(), amount: 120.5, date: TestSupport.date(2026, 9, 3), note: "<x>", category: "supermarket", type: "expense", originalDescription: nil, merchantName: "Mercadona", source: "bankImport", accountLastDigits: nil, bankName: nil, isInternalTransfer: false),
            .init(id: UUID(), amount: 500, date: TestSupport.date(2026, 9, 4), note: "", category: "transfers", type: "expense", originalDescription: nil, merchantName: nil, source: "manual", accountLastDigits: nil, bankName: nil, isInternalTransfer: true)
        ]
        bundle.budgets = [.init(category: "supermarket", monthlyLimit: 300, month: TestSupport.date(2026, 1, 1))]
        bundle.loans = [.init(id: loanID, name: "Car", lender: "Bank", originalPrincipal: 15000, currentBalance: 9000, annualInterestRate: 3.49, monthlyPayment: 364, startDate: TestSupport.date(2024, 1, 1), termMonths: 48, nextPaymentDate: TestSupport.date(2026, 10, 3))]
        bundle.loanPayments = [.init(loanID: loanID, date: TestSupport.date(2026, 9, 3), amount: 364, principalAmount: 340, interestAmount: 24, isExtraPayment: false, balanceAfter: 9000)]
        bundle.positions = [.init(id: UUID(), symbol: "VWCE", name: "Vanguard", assetType: "etf", quantity: 10, averagePurchasePrice: 100, currentPrice: 110, currencyCode: "EUR", averageFXRateToEUR: 1, currentFXRateToEUR: 1, lastPriceUpdate: Date())]
        bundle.investmentTransactions = [.init(positionID: nil, symbol: "VWCE", date: TestSupport.date(2026, 5, 1), type: "buy", quantity: 10, price: 100, currencyCode: "EUR", fxRateToEUR: 1, fees: 1, notes: "")]

        let data = ExcelReportBuilder.build(bundle, currencyCode: "EUR", year: 2026)
        #expect(data.prefix(4) == Data([0x50, 0x4B, 0x03, 0x04]))
        let out = URL(fileURLWithPath: ProcessInfo.processInfo.environment["EXCEL_TEST_OUT"] ?? NSTemporaryDirectory() + "finanzas-test.xlsx")
        try data.write(to: out)
        #expect(data.count > 5_000)
    }
}
