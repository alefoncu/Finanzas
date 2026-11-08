import Testing
import Foundation
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Bulk edit and all-month search")
struct BulkEditTests {
    @Test func categoryChangesOnlyWhatCanTakeIt() {
        let a = TestSupport.tx(10, .expense, .shopping)
        let b = TestSupport.tx(20, .expense, .other)
        let salary = TestSupport.tx(1000, .income, .salary)
        let same = TestSupport.tx(5, .expense, .leisure)
        let result = TransactionBulkEdit.setCategory(.leisure, on: [a, b, salary, same])
        #expect(a.category == .leisure && b.category == .leisure)
        #expect(a.categoryWasConfirmed && b.categoryWasConfirmed)
        // Income may take a spending category as a refund of that purchase.
        #expect(salary.category == .leisure)
        #expect(result == BulkEditResult(changed: 3, skipped: 1))
        #expect(!same.categoryWasConfirmed)   // already in that category: untouched
    }

    @Test func expenseCannotTakeIncomeCategory() {
        let expense = TestSupport.tx(10, .expense, .shopping)
        let result = TransactionBulkEdit.setCategory(.salary, on: [expense])
        #expect(expense.category == .shopping)
        #expect(result == BulkEditResult(changed: 0, skipped: 1))
    }

    @Test func splitMovementsAreSkipped() {
        let split = TestSupport.tx(100, .expense, .supermarket)
        split.splits = [TransactionSplit(category: .health, amount: 30)]
        #expect(split.isSplit)
        let result = TransactionBulkEdit.setCategory(.leisure, on: [split])
        #expect(split.category == .supermarket)
        #expect(result.skipped == 1 && result.changed == 0)
    }

    @Test func tagsAreAddedOnceAndRemoved() {
        let a = TestSupport.tx(10), b = TestSupport.tx(20)
        b.tags = ["viaje"]
        let added = TransactionBulkEdit.addTag("#Viaje", to: [a, b])
        #expect(added == BulkEditResult(changed: 1, skipped: 1))
        #expect(a.tags == ["viaje"] && b.tags == ["viaje"])
        #expect(TransactionBulkEdit.tags(in: [a, b]) == ["viaje"])
        let removed = TransactionBulkEdit.removeTag("viaje", from: [a, b, TestSupport.tx(1)])
        #expect(removed == BulkEditResult(changed: 2, skipped: 1))
        #expect(a.tags.isEmpty && b.tags.isEmpty)
        #expect(TransactionBulkEdit.addTag("  ", to: [a]).changed == 0)
    }

    @Test func searchLooksThroughEveryMonthAndMatchesAmounts() {
        let march = TestSupport.tx(45.30, .expense, .supermarket, 2026, 3, 5, merchant: "Mercadona")
        let october = TestSupport.tx(12, .expense, .supermarket, 2026, 10, 5, merchant: "Mercadona")
        let other = TestSupport.tx(99, .expense, .leisure, 2026, 6, 5, merchant: "Cine")
        let all = [march, october, other]
        let month = TestSupport.date(2026, 10, 15)

        var filter = TransactionFilter(month: month)
        #expect(filter.apply(to: all).count == 1)           // no search: only the month on screen
        filter.search = "mercadona"
        #expect(filter.isSearching)
        #expect(Set(filter.apply(to: all).map(\.amount)) == [45.30, 12])
        filter.search = "45,30"
        #expect(filter.apply(to: all).map(\.amount) == [45.30])
        filter.search = "99"
        #expect(filter.apply(to: all).map(\.amount) == [99])
    }
}
