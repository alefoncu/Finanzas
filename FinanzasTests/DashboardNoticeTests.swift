import Foundation
import Testing
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Dashboard popup interruptions")
struct DashboardNoticeTests {
    private let now = TestSupport.date(2026, 10, 20)

    private func insight(_ id: String, tone: Insight.Tone = .neutral, text: String = "Observation") -> Insight {
        Insight(id: id, symbol: "bell", text: text, tone: tone)
    }

    @Test func informativeUpdatesStayInBellWithoutInterrupting() {
        #expect(!DashboardNoticePolicy.shouldPresent([insight("subscriptions")], backupPending: false,
            snoozedUntil: .distantPast, now: now))
        #expect(DashboardNoticePolicy.shouldPresent([insight("forecast", tone: .attention)], backupPending: false,
            snoozedUntil: .distantPast, now: now))
        #expect(DashboardNoticePolicy.shouldPresent([], backupPending: true,
            snoozedUntil: .distantPast, now: now))
    }

    @Test func snoozeSurvivesRefreshUntilTomorrow() {
        let notices = [insight("forecast", tone: .attention)]
        let tomorrow = now.addingTimeInterval(86400)
        #expect(!DashboardNoticePolicy.shouldPresent(notices, backupPending: true, snoozedUntil: tomorrow, now: now))
        #expect(DashboardNoticePolicy.shouldPresent(notices, backupPending: true, snoozedUntil: tomorrow, now: tomorrow))
    }

    @Test func ReviewedNoticeDoesNotReturnForEveryAmountChange() {
        let original = insight("forecast", tone: .attention, text: "Short by 20")
        let updated = insight("forecast", tone: .attention, text: "Short by 21")
        let reviewed: Set<String> = [DashboardNoticePolicy.key(original, month: now)]
        #expect(DashboardNoticePolicy.unread([updated], month: now, reviewed: reviewed).isEmpty)
        let nextMonth = TestSupport.date(2026, 11, 1)
        #expect(DashboardNoticePolicy.unread([updated], month: nextMonth, reviewed: reviewed).count == 1)
    }

    @Test func NewRiskReappearsAfterAnInformativeNoticeWasReviewed() {
        let original = insight("forecast")
        let risk = insight("forecast", tone: .attention)
        let reviewed: Set<String> = [DashboardNoticePolicy.key(original, month: now)]
        #expect(DashboardNoticePolicy.unread([risk], month: now, reviewed: reviewed).count == 1)
    }

    @Test func recurringQuestionsInterruptAndComeBeforeInformativeUpdates() {
        var question = insight("recurring-netflix")
        question.recurringCandidate = RecurringCandidate(key: "NETFLIX", name: "Netflix", typicalAmount: 18,
            category: .subscriptions, occurrences: 3, lastDate: now, dayOfMonth: 20)
        #expect(DashboardNoticePolicy.shouldPresent([question], backupPending: false,
            snoozedUntil: .distantPast, now: now))
        #expect(DashboardNoticePolicy.ordered([insight("info"), question]).first?.id == question.id)
    }

    @Test func rejectedRecurringSuggestionsStayOutOfDashboardAfterRefresh() {
        let transactions = [
            TestSupport.tx(18, .expense, .subscriptions, 2026, 10, 5, merchant: "Netflix"),
            TestSupport.tx(10, .expense, .subscriptions, 2026, 10, 6, merchant: "Spotify")
        ]
        func snapshot(excluding keys: Set<String>) -> DashboardSnapshot {
            DashboardSnapshot.make(transactions: transactions, budgets: [], loans: [], loanPayments: [],
                positions: [], recurring: [], openingBalance: 0, savingsTarget: 0, now: now,
                dismissedRecurringKeys: keys)
        }
        let original = snapshot(excluding: []).insights.compactMap(\.recurringCandidate)
        #expect(Set(original.map(\.key)) == ["NETFLIX", "SPOTIFY"])
        let rejected: Set<String> = ["NETFLIX"]
        for _ in 0..<2 {
            let updated = snapshot(excluding: rejected)
            #expect(updated.insights.compactMap(\.recurringCandidate).map(\.key) == ["SPOTIFY"])
            #expect(updated.expenses == 28)
        }
    }

    @Test func risksComeFirstWithoutShufflingEqualPriority() {
        let notices = [insight("neutral"), insight("risk1", tone: .attention), insight("positive", tone: .positive), insight("risk2", tone: .attention)]
        #expect(DashboardNoticePolicy.ordered(notices).map(\.id) == ["risk1", "risk2", "neutral", "positive"])
    }
}
