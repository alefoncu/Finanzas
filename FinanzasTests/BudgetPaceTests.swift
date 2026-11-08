import Testing
import Foundation
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Budget pace")
struct BudgetPaceTests {
    @Test func elapsedFractionCountsToday() {
        #expect(abs(BudgetPace.elapsedFraction(now: TestSupport.date(2026, 10, 31)) - 1) < 1e-9)
        #expect(abs(BudgetPace.elapsedFraction(now: TestSupport.date(2026, 10, 1)) - 1.0 / 31) < 1e-9)
        #expect(abs(BudgetPace.elapsedFraction(now: TestSupport.date(2026, 2, 14)) - 0.5) < 1e-9)   // 14 of 28
    }

    @Test func statusUsesAMarginAroundTheCalendar() {
        #expect(BudgetPace.status(spentFraction: 0.8, elapsed: 0.5) == .ahead)
        #expect(BudgetPace.status(spentFraction: 0.2, elapsed: 0.5) == .behind)
        #expect(BudgetPace.status(spentFraction: 0.55, elapsed: 0.5) == .onPace)
        #expect(BudgetPace.status(spentFraction: 0.45, elapsed: 0.5) == .onPace)
    }
}

@Suite("Goal pace")
struct GoalPaceTests {
    @Test func timeFractionRunsFromCreationToDeadline() {
        let created = TestSupport.date(2026, 1, 1), target = TestSupport.date(2026, 1, 11)
        #expect(GoalPace.timeFraction(createdAt: created, targetDate: target, now: TestSupport.date(2026, 1, 6)) == 0.5)
        #expect(GoalPace.timeFraction(createdAt: created, targetDate: target, now: TestSupport.date(2026, 3, 1)) == 1)
        #expect(GoalPace.timeFraction(createdAt: created, targetDate: target, now: TestSupport.date(2025, 12, 1)) == 0)
        #expect(GoalPace.timeFraction(createdAt: created, targetDate: nil) == nil)
        #expect(GoalPace.timeFraction(createdAt: target, targetDate: created) == nil)
    }
}
