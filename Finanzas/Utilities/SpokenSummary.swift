import Foundation

/// Plain-language sentence describing the month's spending room, meant to be read aloud (VoiceOver-style).
/// It only restates numbers the dashboard already shows; it is an estimate, never advice.
enum SpokenSummary {
    static func text(perDay: Double, remainingDays: Int, projectedEnd: Double, overCommitted: Bool,
                     code: String = AppPreferences.currencyCode) -> String {
        if overCommitted {
            return loc("Your known commitments for this month exceed what is left, so there is no safe daily amount.")
        }
        let daily = CurrencyFormatter.string(max(perDay, 0), code: code, fractionDigits: 0...0)
        let end = CurrencyFormatter.string(abs(projectedEnd), code: code, fractionDigits: 0...0)
        let head = loc("You can spend about %@ today, with %d days left this month.", daily, remainingDays)
        let tail = projectedEnd >= 0
            ? loc("At your current pace, you would end the month with approximately %@.", end)
            : loc("At your current pace, you could end the month approximately %@ short.", end)
        return head + " " + tail
    }
}
