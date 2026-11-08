import Foundation
import SwiftData

@Model
final class Loan {
    var id: UUID = UUID()
    var name: String = ""
    var lender: String = ""
    var originalPrincipal: Double = 0
    var currentBalance: Double = 0
    /// Nominal annual rate in percent (3.49 means 3.49 %).
    var annualInterestRate: Double = 0
    var monthlyPayment: Double = 0
    var startDate: Date = Date()
    var termMonths: Int = 0
    var nextPaymentDate: Date = Date()
    var createdAt: Date = Date()
    var isRevolving: Bool = false
    var contractualMaturity: Date? = nil
    var annualPercentageRate: Double? = nil
    var nextInterestReview: Date? = nil
    var startDateConfirmed: Bool = true
    var nextPaymentConfirmed: Bool = true
    var originalPrincipalKnown: Bool = true
    var notes: String = ""

    init(
        name: String,
        lender: String,
        originalPrincipal: Double,
        currentBalance: Double,
        annualInterestRate: Double,
        monthlyPayment: Double,
        startDate: Date,
        termMonths: Int,
        nextPaymentDate: Date
    ) {
        self.id = UUID()
        self.name = name
        self.lender = lender
        self.originalPrincipal = originalPrincipal
        self.currentBalance = currentBalance
        self.annualInterestRate = annualInterestRate
        self.monthlyPayment = monthlyPayment
        self.startDate = startDate
        self.termMonths = termMonths
        self.nextPaymentDate = nextPaymentDate
        self.createdAt = Date()
    }

    var isActive: Bool { currentBalance > 0.005 }
}
