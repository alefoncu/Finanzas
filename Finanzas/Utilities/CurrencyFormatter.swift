import Foundation

/// Locale-aware money formatting. Never concatenate currency symbols by hand.
enum CurrencyFormatter {
    static func string(
        _ amount: Double,
        code: String = AppPreferences.currencyCode,
        signed: Bool = false,
        fractionDigits: ClosedRange<Int>? = nil
    ) -> String {
        var style = Decimal.FormatStyle.Currency(code: code, locale: AppPreferences.locale)
        if signed { style = style.sign(strategy: .always()) }
        if let fractionDigits { style = style.precision(.fractionLength(fractionDigits)) }
        return groupingThousands(Decimal(roundedCents(amount)).formatted(style))
    }

    static let hiddenMask = "••••"

    /// Whether the user switched on "Hide amounts" (⌥⌘H).
    static var amountsHidden: Bool { UserDefaults.standard.bool(forKey: AppPreferences.hideAmountsKey) }

    /// For text shown on screen: the amount, or a mask while amounts are hidden.
    /// Reports, exports, backups and editable fields keep using `string`, so they never lose real figures.
    static func shown(
        _ amount: Double,
        code: String = AppPreferences.currencyCode,
        signed: Bool = false,
        fractionDigits: ClosedRange<Int>? = nil,
        hidden: Bool = amountsHidden
    ) -> String {
        hidden ? hiddenMask : string(amount, code: code, signed: signed, fractionDigits: fractionDigits)
    }

    static func shownCompact(_ amount: Double, code: String = AppPreferences.currencyCode, hidden: Bool = amountsHidden) -> String {
        hidden ? hiddenMask : compact(amount, code: code)
    }

    /// Spanish (and a few other locales) skip the thousands separator for four-digit numbers ("8960,00 €")
    /// while five-digit ones get it ("30.094,10 €"). Money reads better when every amount groups the same way.
    static func groupingThousands(_ text: String, locale: Locale = AppPreferences.locale) -> String {
        guard let separator = locale.groupingSeparator, !separator.isEmpty else { return text }
        guard let start = text.firstIndex(where: { $0.isASCII && $0.isNumber }) else { return text }
        var end = start
        while end < text.endIndex, text[end].isASCII, text[end].isNumber { end = text.index(after: end) }
        let digits = text[start..<end]
        guard digits.count >= 4 else { return text }
        var grouped = ""
        for (offset, digit) in digits.enumerated() {
            if offset > 0 && (digits.count - offset) % 3 == 0 { grouped += separator }
            grouped.append(digit)
        }
        return text.replacingCharacters(in: start..<end, with: grouped)
    }

    /// Whole-unit formatting for big numbers where cents are noise.
    static func compact(_ amount: Double, code: String = AppPreferences.currencyCode) -> String {
        string(amount, code: code, fractionDigits: 0...0)
    }

    static func percent(_ fraction: Double, signed: Bool = false, digits: Int = 1) -> String {
        // Never show "-0 %" or "+0 %": a value that rounds to zero is just zero.
        let scale = pow(10.0, Double(digits + 2))
        let fraction = (fraction * scale).rounded() == 0 ? 0 : fraction
        var style = FloatingPointFormatStyle<Double>.Percent(locale: AppPreferences.locale)
            .precision(.fractionLength(0...digits))
        if signed && fraction != 0 { style = style.sign(strategy: .always()) }
        return fraction.formatted(style)
    }

    /// Plain number for text fields: locale decimal separator, no grouping or symbol, at least two decimals
    /// (`364,00`). Never ends with exactly three decimals, which `AmountParser` could read as thousands.
    static func editable(_ value: Double, maxFractionDigits: Int = 6) -> String {
        var text = value.formatted(
            FloatingPointFormatStyle<Double>(locale: AppPreferences.locale)
                .grouping(.never)
                .precision(.fractionLength(2...max(2, maxFractionDigits)))
        )
        let separator = AppPreferences.locale.decimalSeparator ?? "."
        if let range = text.range(of: separator), text.distance(from: range.upperBound, to: text.endIndex) == 3 {
            text += "0"
        }
        return text
    }

    /// Avoids binary floating point artefacts (e.g. 0.1 + 0.2) leaking into the UI.
    static func roundedCents(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}
