import Foundation

struct IncomeSourceSummary: Identifiable {
    var id: String
    var name: String
    var confirmed: Bool
    var total: Double
    var share: Double
    var monthsWithIncome: Int
    var monthly: [Double]
    var merchantKeys: [String]
}

enum IncomeSourceAnalytics {
    static func key(_ transaction: FinanceTransaction) -> String {
        let identity = [transaction.merchantName, transaction.originalDescription, transaction.note]
            .compactMap { $0 }.first { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return TransactionFingerprint.normalize(identity ?? transaction.category.rawValue)
    }

    /// Six completed budget months; zeros mean no recorded income, not verified unemployment.
    static func sources(_ transactions: [FinanceTransaction], rules: [IncomeSourceRule],
                        now: Date = Date(), calendar: Calendar = .current) -> [IncomeSourceSummary] {
        let end = calendar.startOfMonth(for: now)
        let months = (1...6).reversed().map { calendar.addingMonths(-$0, to: end) }
        let byKey = Dictionary(rules.map { ($0.merchantKey, $0) }, uniquingKeysWith: { first, _ in first })
        let income = transactions.filter { $0.incomeAmount > 0 && $0.date <= now && $0.accountingDate(calendar: calendar) >= months[0] && $0.accountingDate(calendar: calendar) < end }
        func groupKey(_ tx: FinanceTransaction) -> String {
            if let rule = byKey[key(tx)] { return "confirmed:" + TransactionFingerprint.normalize(rule.name) }
            return "suggested:" + key(tx)
        }
        let total = income.reduce(0) { $0 + $1.incomeAmount }
        return Dictionary(grouping: income, by: groupKey).map { identity, group in
            let keys = Set(group.map(key)).sorted()
            let rule = keys.compactMap { byKey[$0] }.first
            let amounts = months.map { month in FinanceAnalytics.monthlyIncome(group, month: month, calendar: calendar) }
            let amount = amounts.reduce(0, +)
            return IncomeSourceSummary(id: identity, name: rule?.name ?? group.first?.displayTitle ?? loc("Unassigned income"),
                confirmed: rule != nil, total: amount, share: total > 0 ? amount / total : 0,
                monthsWithIncome: amounts.filter { $0 > 0 }.count, monthly: amounts, merchantKeys: keys)
        }.sorted { ($0.total, $1.id) > ($1.total, $0.id) }
    }

    static func recentCapacity(_ transactions: [FinanceTransaction], now: Date = Date(), calendar: Calendar = .current) -> (income: Double, expenses: Double) {
        let months = (1...3).map { calendar.addingMonths(-$0, to: calendar.startOfMonth(for: now)) }
        let income = months.reduce(0) { $0 + FinanceAnalytics.monthlyIncome(transactions.filter { $0.date <= now }, month: $1, calendar: calendar) } / 3
        let expenses = months.reduce(0.0) { sum, month in
            sum + FinanceAnalytics.transactions(transactions, in: month, calendar: calendar)
                .filter { $0.date <= now }.flatMap(\.expenseParts).filter { $0.category != .savings }.reduce(0) { $0 + $1.amount }
        } / 3
        return (income, max(0, expenses))
    }
}
