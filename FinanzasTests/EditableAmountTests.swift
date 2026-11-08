import Testing
import Foundation
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Editable amounts")
struct EditableAmountTests {
    @Test("Field text has no raw Double artefacts and parses back", arguments: [364.0, 0.86, 1234.5, 235.123, 0.857, 18.61])
    func roundTrip(value: Double) {
        let text = CurrencyFormatter.editable(value)
        #expect(!text.hasSuffix(".0"))
        #expect(!text.contains("e"))
        let parsed = AmountParser.parse(text)
        #expect(parsed != nil)
        #expect(abs((parsed ?? 0) - value) < 0.000_001)
    }

    @Test func alwaysTwoDecimalsMinimum() {
        let text = CurrencyFormatter.editable(364)
        let separator = AppPreferences.locale.decimalSeparator ?? "."
        #expect(text == "364\(separator)00")
    }
}
