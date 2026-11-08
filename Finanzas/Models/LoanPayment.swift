import Foundation
import SwiftData

@Model
final class LoanPayment {
    var id: UUID = UUID()
    var loanID: UUID = UUID()
    var date: Date = Date()
    var amount: Double = 0
    var principalAmount: Double = 0
    var interestAmount: Double = 0
    var isExtraPayment: Bool = false
    /// Balance left right after this payment, kept for the debt-reduction chart.
    var balanceAfter: Double = 0

    init(
        loanID: UUID,
        date: Date,
        amount: Double,
        principalAmount: Double,
        interestAmount: Double,
        isExtraPayment: Bool,
        balanceAfter: Double
    ) {
        self.id = UUID()
        self.loanID = loanID
        self.date = date
        self.amount = amount
        self.principalAmount = principalAmount
        self.interestAmount = interestAmount
        self.isExtraPayment = isExtraPayment
        self.balanceAfter = balanceAfter
    }
}
