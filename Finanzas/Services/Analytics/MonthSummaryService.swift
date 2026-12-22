import Foundation
import SwiftData

/// Month totals computed straight from the store, for places outside the dashboard (App Intents, menu bar).
enum MonthSummaryService {
    /// `nil` when the store cannot be read. Uses the same formulas as the dashboard.
    static func snapshot(in context: ModelContext, now: Date = Date(), calendar: Calendar = .current,
                         openingBalance: Double = AppPreferences.openingBalance,
                         savingsTarget: Double = AppPreferences.savingsTarget,
                         includeDetails: Bool = false) -> DashboardSnapshot? {
        do {
            return DashboardSnapshot.make(
                transactions: try context.fetch(FetchDescriptor<FinanceTransaction>()),
                budgets: try context.fetch(FetchDescriptor<Budget>()),
                loans: try context.fetch(FetchDescriptor<Loan>()),
                loanPayments: try context.fetch(FetchDescriptor<LoanPayment>()),
                positions: try context.fetch(FetchDescriptor<InvestmentPosition>()),
                investmentTransactions: try context.fetch(FetchDescriptor<InvestmentTransaction>()),
                recurring: try context.fetch(FetchDescriptor<RecurringPayment>()),
                openingBalance: openingBalance, savingsTarget: savingsTarget,
                now: now, calendar: calendar, includeDetails: includeDetails,
                contributions: try context.fetch(FetchDescriptor<GoalContribution>())
            )
        } catch {
            ErrorLog.shared.record(.error, "summary", "Could not read the month summary.", error: error)
            return nil
        }
    }

    /// Records an expense typed in by the user (App Intents). Returns `false` if the amount is unusable or saving failed.
    @discardableResult
    static func addExpense(amount: Double, note: String, category: FinanceCategory, in context: ModelContext, date: Date = Date()) -> Bool {
        guard amount.isFinite, amount > 0, amount < 10_000_000 else { return false }
        let transaction = FinanceTransaction(
            amount: CurrencyFormatter.roundedCents(amount), date: date,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines), category: category, type: .expense
        )
        context.insert(transaction)
        return context.saveOrRollback("intent")
    }
}
