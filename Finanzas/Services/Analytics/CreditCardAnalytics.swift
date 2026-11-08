import Foundation

/// Bank debits that settle a credit card. Kept visible even when excluded from spending to avoid counting purchases twice.
enum CreditCardAnalytics {
    static let repaymentPatterns = [
        "MONTHLY CARD DEBIT", "RECIBO MES ANTERIOR", "INGRESO DESDE CUENTA", "TRANSFER TO CARD",
        "LIQUIDACION TARJETA", "LIQUIDACION DE TARJETA", "PAGO TARJETA CREDITO", "PAGO DE TARJETA",
        "RECIBO TARJETA", "AMORTIZACION TARJETA", "CREDIT CARD PAYMENT",
        "CARD REPAYMENT", "PAGO MENSUAL TARJETA", "CARGO MENSUAL TARJETA"
    ]

    static func isRepayment(description: String) -> Bool {
        let text = MerchantCatalog.tokenized(description)
        return repaymentPatterns.contains { MerchantCatalog.matches(text, pattern: $0) }
    }

    static func isRepayment(_ tx: FinanceTransaction) -> Bool {
        tx.type == .expense && isRepayment(description: [tx.originalDescription, tx.merchantName, tx.note].compactMap { $0 }.joined(separator: " "))
    }

    static func payments(_ transactions: [FinanceTransaction], month: Date, calendar: Calendar = .current) -> [FinanceTransaction] {
        transactions.filter { calendar.isDate($0.date, inSameMonthAs: month) && isRepayment($0) }
            .sorted { $0.date > $1.date }
    }

    static func total(_ transactions: [FinanceTransaction], month: Date, calendar: Calendar = .current) -> Double {
        transactions.reduce(0) { total, tx in
            guard calendar.isDate(tx.date, inSameMonthAs: month), isRepayment(tx) else { return total }
            return total + tx.amount
        }
    }
}
