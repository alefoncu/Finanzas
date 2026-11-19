import Testing
import Foundation
import SwiftData
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Month tide, curiosity and summary service")
struct TideAndCuriosityTests {
    private func expense(_ amount: Double, _ date: Date, _ category: FinanceCategory = .supermarket, transfer: Bool = false) -> FinanceTransaction {
        FinanceTransaction(amount: amount, date: date, category: category, type: .expense, isInternalTransfer: transfer)
    }

    @Test func tideAccumulatesPerDayAndIgnoresOwnTransfers() {
        let now = TestSupport.date(2026, 10, 4)
        let list = [
            expense(10, TestSupport.date(2026, 10, 1)),
            expense(5, TestSupport.date(2026, 10, 1)),
            expense(20, TestSupport.date(2026, 10, 3)),
            expense(999, TestSupport.date(2026, 10, 2), transfer: true)
        ]
        let points = MonthTide.points(transactions: list, now: now)
        #expect(points.map(\.day) == [1, 2, 3, 4])
        #expect(points.map(\.cumulative) == [15, 15, 35, 35])
    }

    @Test func projectionAddsPaceForRemainingDays() {
        #expect(MonthTide.projectedEnd(spentSoFar: 100, dailyPace: 10, today: 20, daysInMonth: 30) == 200)
        #expect(MonthTide.projectedEnd(spentSoFar: 100, dailyPace: -5, today: 30, daysInMonth: 30) == 100)
    }

    @Test func timeOfDayBoundariesAndTintStayFaint() {
        #expect(TimeOfDay.from(hour: 5) == .night)
        #expect(TimeOfDay.from(hour: 6) == .morning)
        #expect(TimeOfDay.from(hour: 12) == .afternoon)
        #expect(TimeOfDay.from(hour: 18) == .evening)
        #expect(TimeOfDay.from(hour: 22) == .night)
        for hour in 0..<24 { #expect(TimeOfDay.from(hour: hour).tintStrength <= 0.06) }
    }

    @Test func curiosityNeedsEnoughDataAndAClearDifference() {
        let now = TestSupport.date(2026, 10, 28)
        #expect(WeeklyCuriosity.insight(transactions: [], now: now) == nil)
        // Spending only on one weekday: every other day is lighter, so there is something to say.
        var list: [FinanceTransaction] = []
        for week in 1...8 {
            for offset in 0..<2 {
                let day = Calendar.current.date(byAdding: .day, value: -(week * 7) + offset, to: now)!
                list.append(expense(30, day))
            }
        }
        #expect(WeeklyCuriosity.insight(transactions: list, now: now) != nil)
    }

    @Test func curiosityIgnoresFixedCommitments() {
        let now = TestSupport.date(2026, 10, 28)
        var list: [FinanceTransaction] = []
        for week in 1...8 {
            for offset in 0..<3 {
                let day = Calendar.current.date(byAdding: .day, value: -(week * 7) + offset, to: now)!
                list.append(expense(500, day, .housing))
            }
        }
        #expect(WeeklyCuriosity.insight(transactions: list, now: now) == nil)
    }

    @Test func addExpenseValidatesAmountAndStoresItLocally() throws {
        let container = try SchemaRegistry.makeContainer(inMemory: true)
        let context = ModelContext(container)
        #expect(!MonthSummaryService.addExpense(amount: 0, note: "", category: .other, in: context))
        #expect(!MonthSummaryService.addExpense(amount: .nan, note: "", category: .other, in: context))
        #expect(!MonthSummaryService.addExpense(amount: -5, note: "", category: .other, in: context))
        #expect(MonthSummaryService.addExpense(amount: 12.345, note: " coffee ", category: .eatingOut, in: context))
        let stored = try context.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(stored.count == 1)
        #expect(stored[0].type == .expense)
        #expect(stored[0].note == "coffee")
        #expect(stored[0].category == .eatingOut)
        #expect(MonthSummaryService.snapshot(in: context)?.safeToSpend != nil)
    }
}
