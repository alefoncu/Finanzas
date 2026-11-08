import Testing
import Foundation
import SwiftData
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Save helper")
struct SaveFailureTests {
    @Test @MainActor func successfulSavePersistsAndReturnsTrue() throws {
        let (_, context) = try StoreTestSupport.memory()
        var posted = false
        let token = NotificationCenter.default.addObserver(forName: .finanzasSaveFailed, object: nil, queue: nil) { _ in posted = true }
        defer { NotificationCenter.default.removeObserver(token) }
        context.insert(SavingsGoal(name: "Trip", targetAmount: 100))
        #expect(context.saveOrRollback("tests"))
        #expect(!posted)
        #expect(try context.fetchCount(FetchDescriptor<SavingsGoal>()) == 1)
    }
}

@Suite("Money grouping")
struct MoneyGroupingTests {
    private let es = Locale(identifier: "es_ES")
    private let en = Locale(identifier: "en_US")

    @Test func fourDigitAmountsGetTheSeparatorInSpanish() {
        #expect(CurrencyFormatter.groupingThousands("8960,00 €", locale: es) == "8.960,00 €")
        #expect(CurrencyFormatter.groupingThousands("-1430,00 €", locale: es) == "-1.430,00 €")
        #expect(CurrencyFormatter.groupingThousands("30.094,10 €", locale: es) == "30.094,10 €")
        #expect(CurrencyFormatter.groupingThousands("364,00 €", locale: es) == "364,00 €")
    }

    @Test func fractionDigitsAreNeverGrouped() {
        #expect(CurrencyFormatter.groupingThousands("0,123456 €", locale: es) == "0,123456 €")
    }

    @Test func englishIsUntouched() {
        #expect(CurrencyFormatter.groupingThousands("$8,960.00", locale: en) == "$8,960.00")
    }
}

@Suite("Text helpers")
struct TextHelperTests {
    @Test func onlyTheFirstLetterIsUppercased() {
        #expect("octubre de 2026".uppercasingFirstLetter == "Octubre de 2026")
        #expect("".uppercasingFirstLetter == "")
        #expect("Año".uppercasingFirstLetter == "Año")
    }
}
