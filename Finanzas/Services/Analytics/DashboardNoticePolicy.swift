import Foundation

/// Local notification identity deliberately ignores changing amounts: updating a
/// transaction must not interrupt the user with the same observation again.
enum DashboardNoticePolicy {
    static func ordered(_ insights: [Insight]) -> [Insight] {
        insights.enumerated().sorted {
            let left = priority($0.element), right = priority($1.element)
            return left == right ? $0.offset < $1.offset : left < right
        }.map(\.element)
    }

    static func priority(_ insight: Insight) -> Int {
        if insight.tone == .attention { return 0 }
        if insight.recurringCandidate != nil { return 1 }
        return 2
    }

    static func key(_ insight: Insight, month: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month], from: month)
        return "\(parts.year ?? 0)-\(parts.month ?? 0):\(insight.id):\(insight.tone)"
    }

    static func unread(_ insights: [Insight], month: Date, reviewed: Set<String>, calendar: Calendar = .current) -> [Insight] {
        ordered(insights).filter { !reviewed.contains(key($0, month: month, calendar: calendar)) }
    }

    static func shouldPresent(_ unread: [Insight], backupPending: Bool, snoozedUntil: Date, now: Date) -> Bool {
        now >= snoozedUntil && (backupPending || unread.contains { priority($0) < 2 })
    }
}
