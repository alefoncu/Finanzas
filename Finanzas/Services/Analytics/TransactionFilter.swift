import Foundation

struct DayGroup: Identifiable {
    let day: Date
    let transactions: [FinanceTransaction]
    var id: Date { day }
    /// Transfers between own accounts are not income or expense, so they never move the day's net.
    var net: Double { transactions.filter(\.countsInFlow).reduce(0) { $0 + $1.signedAmount } }
}

/// Filters applied by the Transactions screen. Pure, so it is testable and cheap to re-run.
enum TransactionKind: String, CaseIterable, Identifiable, Hashable {
    case all, income, expense, transfer
    var id: String { rawValue }
}

struct TransactionFilter: Equatable, Hashable {
    var month: Date
    var kind: TransactionKind = .all
    var category: FinanceCategory?
    var source: TransactionSource?
    var tag: String?
    var search = ""

    /// Searching looks through the whole history, not only the month on screen.
    var isSearching: Bool { !TransactionFingerprint.normalize(search).isEmpty }

    func apply(to all: [FinanceTransaction], calendar: Calendar = .current) -> [FinanceTransaction] {
        let query = TransactionFingerprint.normalize(search)
        // "45,30" or "45.3" also finds a movement of that amount.
        let amountQuery = query.contains(where: \.isNumber) ? AmountParser.parse(search).map(abs) : nil
        return all.filter { tx in
            if query.isEmpty, !calendar.isDate(tx.accountingDate(calendar: calendar), inSameMonthAs: month) { return false }
            switch kind {
            case .all: break
            // Refunds sit with spending, which they reduce.
            case .income: if tx.incomeAmount == 0 { return false }
            case .expense: if tx.expenseAmount == 0 { return false }
            case .transfer: if !tx.isInternalTransfer { return false }
            }
            if let category, !tx.categoryParts.contains(where: { $0.category == category }) { return false }
            if let tag, !tx.tags.contains(tag) { return false }
            if let source, tx.source != source { return false }
            guard !query.isEmpty else { return true }
            if let amountQuery, abs(tx.amount - amountQuery) < 0.005 { return true }
            let haystack = TransactionFingerprint.normalize(
                ([tx.merchantName, tx.originalDescription, tx.note] + tx.categoryParts.map { $0.category.displayName } + tx.tags).compactMap { $0 }.joined(separator: " ")
            )
            return haystack.contains(query)
        }
    }

    static func groupedByDay(_ transactions: [FinanceTransaction], calendar: Calendar = .current) -> [DayGroup] {
        Dictionary(grouping: transactions) { calendar.startOfDay(for: $0.accountingDate(calendar: calendar)) }
            .map { DayGroup(day: $0.key, transactions: $0.value.sorted { $0.date > $1.date }) }
            .sorted { $0.day > $1.day }
    }
}

/// How much was spent under a tag (all time or a given month).
struct TagTotal: Identifiable, Equatable {
    let tag: String
    let expenses: Double
    let income: Double
    let count: Int
    var id: String { tag }
}

enum TagAnalytics {
    static func totals(_ all: [FinanceTransaction], month: Date? = nil, calendar: Calendar = .current) -> [TagTotal] {
        var expenses: [String: Double] = [:], income: [String: Double] = [:], counts: [String: Int] = [:]
        for tx in all {
            if let month, !calendar.isDate(tx.accountingDate(calendar: calendar), inSameMonthAs: month) { continue }
            for tag in tx.tags {
                counts[tag, default: 0] += 1
                guard tx.countsInFlow else { continue }
                expenses[tag, default: 0] += tx.expenseAmount
                income[tag, default: 0] += tx.incomeAmount
            }
        }
        return counts.keys.map { TagTotal(tag: $0, expenses: expenses[$0] ?? 0, income: income[$0] ?? 0, count: counts[$0] ?? 0) }
            .sorted { ($0.expenses, $0.count, $1.tag) > ($1.expenses, $1.count, $0.tag) }
    }

    static func allTags(_ all: [FinanceTransaction]) -> [String] {
        Array(Set(all.flatMap(\.tags))).sorted()
    }
}
