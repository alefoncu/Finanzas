import Testing
import Foundation
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Spoken summary")
struct SpokenSummaryTests {
    @Test func mentionsDaysLeftAndAmountsWhenThereIsRoom() {
        let text = SpokenSummary.text(perDay: 42, remainingDays: 17, projectedEnd: 300, overCommitted: false, code: "EUR")
        #expect(text.contains("17"))
        #expect(text.contains("42"))
        #expect(text.contains("300"))
    }

    @Test func overCommittedNeverQuotesADailyAmount() {
        let text = SpokenSummary.text(perDay: 0, remainingDays: 9, projectedEnd: -50, overCommitted: true, code: "EUR")
        #expect(!text.isEmpty)
        #expect(!text.contains("9"))
    }

    @Test func negativeProjectionIsPhrasedAsShortfallWithAbsoluteAmount() {
        let text = SpokenSummary.text(perDay: 10, remainingDays: 5, projectedEnd: -120, overCommitted: false, code: "EUR")
        #expect(text.contains("120"))
        #expect(!text.contains("-120"))
    }

    @Test func hideAmountsKeyIsStable() {
        #expect(AppPreferences.hideAmountsKey == "hideAmounts")
    }

    @Test func hiddenAmountsAreMaskedOnScreenButNeverInExports() {
        #expect(CurrencyFormatter.shown(1234.5, code: "EUR", hidden: true) == CurrencyFormatter.hiddenMask)
        #expect(CurrencyFormatter.shownCompact(99, code: "EUR", hidden: true) == CurrencyFormatter.hiddenMask)
        #expect(CurrencyFormatter.shown(1234.5, code: "EUR", hidden: false) == CurrencyFormatter.string(1234.5, code: "EUR"))
        #expect(CurrencyFormatter.string(1234.5, code: "EUR") != CurrencyFormatter.hiddenMask)
    }
}
