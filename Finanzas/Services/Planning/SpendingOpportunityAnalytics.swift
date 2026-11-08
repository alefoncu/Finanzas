import Foundation

struct SpendingOpportunity: Identifiable {
    var id: String
    var name: String
    var merchantKey: String
    var reason: String
    var baseline: Double
    var evidence: [FinanceTransaction]
}

struct SpendingFollowUp {
    var spent: Double
    var daysElapsed: Int
    var isFinished: Bool
    var targetToDate: Double
    var reductionToDate: Double
}

enum SpendingOpportunityAnalytics {
    static func merchantKey(_ tx: FinanceTransaction) -> String {
        // Recurring detection separates Apple/OpenAI subscriptions by amount. A merchant-wide
        // spending target must also include partial refunds with a different amount.
        RecurringDetector.merchantKey(for: tx).components(separatedBy: "|AMOUNT:")[0]
    }

    static func restart(_ action: SpendingAction, transactions: [FinanceTransaction], now: Date = Date(), calendar: Calendar = .current) -> SpendingAction {
        var copy = action
        let start = calendar.date(byAdding: .day, value: -29, to: calendar.startOfDay(for: now))!
        copy.baseline = max(0, transactions.filter { $0.countsInFlow && $0.date >= start && $0.date <= now && !CreditCardAnalytics.isRepayment($0) && merchantKey($0) == action.merchantKey }.reduce(0) { $0 + $1.expenseAmount })
        copy.target = min(copy.target, copy.baseline)
        copy.startedAt = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        copy.status = "active"
        return copy
    }

    static func opportunities(_ transactions: [FinanceTransaction], recurring: [RecurringPayment],
                              now: Date = Date(), calendar: Calendar = .current) -> [SpendingOpportunity] {
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        let start = calendar.date(byAdding: .day, value: -29, to: calendar.startOfDay(for: now))!
        let previous = calendar.date(byAdding: .day, value: -30, to: start)!
        let pool = transactions.filter { $0.countsInFlow && $0.date >= previous && $0.date <= now && !CreditCardAnalytics.isRepayment($0) }
        let groups = Dictionary(grouping: pool, by: merchantKey)
        return groups.compactMap { key, group -> SpendingOpportunity? in
            guard !key.isEmpty else { return nil }
            let current = group.filter { $0.date >= start && $0.date < end }
            let purchases = current.filter { $0.type == .expense }
            let baseline = max(0, current.reduce(0) { $0 + $1.expenseAmount })
            guard let latest = purchases.max(by: { $0.date < $1.date }), baseline >= 5 else { return nil }
            let text = MerchantCatalog.tokenized(purchases.map { [$0.originalDescription, $0.merchantName, $0.note].compactMap { $0 }.joined(separator: " ") }.joined(separator: " "))
            let before = max(0, group.filter { $0.date < start }.reduce(0) { $0 + $1.expenseAmount })
            let reason: String
            if ["COMISION", "COMISIONES", "COMMISSION", "BANK FEE"].contains(where: { MerchantCatalog.matches(text, pattern: $0) }) {
                reason = loc("Possible bank fees. Check the charge and your account conditions.")
            } else if latest.category == .subscriptions || RecurringDetector.knownSubscription(for: latest) != nil || recurring.contains(where: { $0.category == .subscriptions && RecurringDetector.matches(latest, key: $0.merchantKey) }) {
                reason = loc("Recurring subscription. Confirm whether you still use it before changing anything.")
            } else if purchases.filter({ $0.amount <= 15 }).count >= 4 && baseline >= 20 {
                reason = loc("Several small purchases add up. Choose a realistic limit if you want to reduce them.")
            } else if before >= 20, baseline >= before * 1.2, baseline - before >= 15 {
                reason = loc("Spending rose compared with the previous 30 days. Check for one-off purchases or seasonal changes.")
            } else { return nil }
            return SpendingOpportunity(id: key, name: latest.displayTitle, merchantKey: key,
                reason: reason, baseline: baseline, evidence: current.sorted { $0.date > $1.date })
        }.sorted { ($0.baseline, $1.id) > ($1.baseline, $0.id) }
    }

    static func followUp(_ action: SpendingAction, transactions: [FinanceTransaction], now: Date = Date(), calendar: Calendar = .current) -> SpendingFollowUp {
        let start = calendar.startOfDay(for: action.startedAt)
        let end = calendar.date(byAdding: .day, value: 30, to: start)!
        let elapsed = min(30, max(0, (calendar.dateComponents([.day], from: start, to: calendar.startOfDay(for: now)).day ?? 0) + 1))
        let spent = max(0, transactions.filter { $0.countsInFlow && $0.date >= start && $0.date < end && $0.date <= now && !CreditCardAnalytics.isRepayment($0) && merchantKey($0) == action.merchantKey }.reduce(0) { $0 + $1.expenseAmount })
        return SpendingFollowUp(spent: spent, daysElapsed: elapsed, isFinished: now >= end,
            targetToDate: action.target * Double(elapsed) / 30,
            reductionToDate: action.baseline * Double(elapsed) / 30 - spent)
    }
}
