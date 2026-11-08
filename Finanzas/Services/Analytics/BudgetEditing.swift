import Foundation
import SwiftData

/// Budget changes. Limits carry over month to month until a newer one replaces them.
enum BudgetEditing {
    static func setLimit(
        category: FinanceCategory, limit: Double, month: Date, carriesOver: Bool? = nil,
        existing: [Budget], context: ModelContext, calendar: Calendar = .current
    ) {
        let start = calendar.startOfMonth(for: month)
        // Unless told otherwise, keep what the budget in force already does with unspent money.
        let carries = carriesOver ?? FinanceAnalytics.effectiveBudgets(existing, month: start, calendar: calendar)
            .first { $0.category == category }?.carriesOver ?? false
        if let sameMonth = existing.first(where: { $0.category == category && calendar.startOfMonth(for: $0.month) == start }) {
            sameMonth.monthlyLimit = limit
            sameMonth.carriesOver = carries
        } else {
            context.insert(Budget(category: category, monthlyLimit: limit, month: start, carriesOver: carries))
        }
    }

    /// Removes the budget from this month onward while keeping history for earlier months intact.
    static func remove(
        category: FinanceCategory, from month: Date,
        existing: [Budget], context: ModelContext, calendar: Calendar = .current
    ) {
        let start = calendar.startOfMonth(for: month)
        for budget in existing where budget.category == category && calendar.startOfMonth(for: budget.month) >= start {
            context.delete(budget)
        }
        let hasEarlier = existing.contains { $0.category == category && calendar.startOfMonth(for: $0.month) < start }
        if hasEarlier { context.insert(Budget(category: category, monthlyLimit: 0, month: start)) }
    }
}
