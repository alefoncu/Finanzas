import Foundation
import SwiftData

enum LoanPaymentError: LocalizedError {
    case invalidAmount
    case alreadyPaidOff

    var errorDescription: String? {
        switch self {
        case .invalidAmount: return loc("Enter an amount greater than zero.")
        case .alreadyPaidOff: return loc("This loan is already fully repaid.")
        }
    }
}

/// Registers loan payments and keeps the balance consistent.
enum LoanPaymentService {

    /// A regular payment splits into interest and principal; an extra repayment is all principal.
    @discardableResult
    static func register(
        loan: Loan,
        amount: Double,
        date: Date,
        isExtra: Bool,
        recordAsExpense: Bool,
        context: ModelContext,
        calendar: Calendar = .current,
        save: (ModelContext) throws -> Void = { try $0.save() }
    ) throws -> LoanPayment {
        guard amount.isFinite, amount > 0 else { throw LoanPaymentError.invalidAmount }
        guard loan.isActive else { throw LoanPaymentError.alreadyPaidOff }

        let interest: Double
        let principal: Double
        if isExtra {
            interest = 0
            principal = min(amount, loan.currentBalance)
        } else {
            let split = LoanAnalytics.splitPayment(balance: loan.currentBalance, annualPercent: loan.annualInterestRate, payment: amount)
            interest = split.interest
            principal = split.principal
        }
        let newBalance = max(0, loan.currentBalance - principal)
        let payment = LoanPayment(
            loanID: loan.id, date: date, amount: principal + interest, principalAmount: principal,
            interestAmount: interest, isExtraPayment: isExtra, balanceAfter: newBalance
        )
        loan.currentBalance = newBalance < 0.005 ? 0 : newBalance
        if !isExtra { loan.nextPaymentDate = LoanAnalytics.nextDueDate(after: loan.nextPaymentDate, startDate: loan.startDate, calendar: calendar) }
        context.insert(payment)

        if recordAsExpense {
            context.insert(FinanceTransaction(
                amount: payment.amount, date: date, note: isExtra ? loc("Extra repayment") : loc("Loan payment"),
                category: .loans, type: .expense, merchantName: loan.name
            ))
        }
        do {
            try save(context)
            return payment
        } catch {
            // A retry must start from the persisted balance and due date.
            context.rollback()
            throw error
        }
    }
}
