import Foundation
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

enum TestSupport {
    static let calendar = Calendar.current

    static func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12)) ?? Date()
    }

    static func tx(
        _ amount: Double, _ type: TransactionType = .expense, _ category: FinanceCategory = .other,
        _ y: Int = 2026, _ m: Int = 9, _ d: Int = 10, transfer: Bool = false, merchant: String? = nil
    ) -> FinanceTransaction {
        FinanceTransaction(amount: amount, date: date(y, m, d), category: category, type: type, merchantName: merchant, isInternalTransfer: transfer)
    }

    static func loan(balance: Double = 8_960, original: Double = 15_000, rate: Double = 3.49, payment: Double = 364) -> Loan {
        Loan(name: "Car", lender: "Bank", originalPrincipal: original, currentBalance: balance, annualInterestRate: rate,
             monthlyPayment: payment, startDate: date(2024, 1, 1), termMonths: 48, nextPaymentDate: date(2026, 10, 3))
    }
}
