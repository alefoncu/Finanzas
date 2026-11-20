import Testing
import Foundation
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Singular variants")
struct LocalizationPluralTests {
    @Test func firstArgumentOfOneSelectsTheOneVariant() {
        #expect(Localizer.singularKeys(for: "%d movements", arguments: [1]) == ["%d movements [one]"])
    }

    @Test func countsAboveOneOrZeroSelectNothing() {
        #expect(Localizer.singularKeys(for: "%d movements", arguments: [0]).isEmpty)
        #expect(Localizer.singularKeys(for: "%d movements", arguments: [2]).isEmpty)
    }

    @Test func aCountThatIsNotTheFirstArgumentUsesItsPosition() {
        let keys = Localizer.singularKeys(for: "You can spend about %@ today, with %d days left.", arguments: ["40 €", 1])
        #expect(keys == ["You can spend about %@ today, with %d days left. [one:2]"])
    }

    @Test func eachArgumentOfOneContributesItsOwnVariantInOrder() {
        #expect(Localizer.singularKeys(for: "%d a, %d b", arguments: [1, 1]) == ["%d a, %d b [one:1,2]", "%d a, %d b [one]", "%d a, %d b [one:2]"])
        // Only the argument that is 1 matters: the first being 5 must not trigger the first-position variant.
        #expect(Localizer.singularKeys(for: "%d a, %d b", arguments: [5, 1]) == ["%d a, %d b [one:2]"])
    }

    @Test func yearsAndMonthsPickTheRightCombination() {
        let key = "Target first reached in the scenario after %d years and %d months."
        #expect(Localizer.singularKeys(for: key, arguments: [1, 5]) == [key + " [one]"])
        #expect(Localizer.singularKeys(for: key, arguments: [2, 1]) == [key + " [one:2]"])
        #expect(Localizer.singularKeys(for: key, arguments: [1, 1]).first == key + " [one:1,2]")
    }

    @Test func nonIntegerArgumentsNeverSelectAVariant() {
        #expect(Localizer.singularKeys(for: "%@ x", arguments: ["1"]).isEmpty)
        #expect(Localizer.singularKeys(for: "%@ x", arguments: [1.0]).isEmpty)
    }

    @Test func everySingularEntryHasAMatchingPluralKeyInSpanish() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Finanzas/Resources/es.lproj/Localizable.strings")
        let text = try String(contentsOf: url, encoding: .utf8)
        let keys = text.split(separator: "\n").compactMap { line -> String? in
            guard line.hasPrefix("\""), let end = line.dropFirst().firstIndex(of: "\"") else { return nil }
            return String(line[line.index(after: line.startIndex)..<end])
        }
        let all = Set(keys)
        for key in keys where key.hasSuffix(" [one]") || key.range(of: #" \[one:[\d,]+\]$"#, options: .regularExpression) != nil {
            let base = key.replacingOccurrences(of: #" \[one(:[\d,]+)?\]$"#, with: "", options: .regularExpression)
            #expect(all.contains(base), "Singular variant without its plural key: \(key)")
        }
    }
}
