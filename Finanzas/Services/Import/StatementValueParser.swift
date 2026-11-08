import Foundation

/// Parses money amounts written in any common European / US notation.
enum AmountParser {
    enum DecimalHint { case auto, comma, dot }

    /// `1.234,56`, `1,234.56`, `-123,45`, `123,45-`, `(52.40)`, `€123,45`, `123.45 EUR` …
    static func parse(_ raw: String, hint: DecimalHint = .auto) -> Double? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .replacingOccurrences(of: "\u{2212}", with: "-")
            .replacingOccurrences(of: " ", with: "")
        guard !text.isEmpty else { return nil }

        var negative = false
        if text.hasPrefix("(") && text.hasSuffix(")") {
            negative = true
            text = String(text.dropFirst().dropLast())
        }

        // Keep only digits and separators; remember where signs were.
        let kept = text.filter { $0.isNumber || $0 == "," || $0 == "." || $0 == "-" || $0 == "+" }
        guard kept.contains(where: \.isNumber) else { return nil }
        let signs = kept.filter { $0 == "-" || $0 == "+" }
        guard signs.count <= 1 else { return nil }
        if let sign = signs.first {
            // A sign is only valid at one end of the number, never in the middle (that is a date).
            guard kept.hasPrefix(String(sign)) || kept.hasSuffix(String(sign)) else { return nil }
            if sign == "-" { negative = true }
        }
        // Letters glued inside the digits (e.g. "12A34") mean this is not an amount.
        let letters = text.filter(\.isLetter)
        if !letters.isEmpty {
            let core = text.drop(while: { !$0.isNumber }).reversed().drop(while: { !$0.isNumber }).reversed()
            if core.contains(where: \.isLetter) { return nil }
            let allowedWords = ["EUR", "USD", "GBP", "CHF", "EUROS", "EURO", "DEBITO", "CREDITO", "CR", "DB"]
            let compact = String(letters).uppercased()
            guard allowedWords.contains(compact) || compact.count <= 3 else { return nil }
        }

        var digits = kept.filter { $0.isNumber || $0 == "," || $0 == "." }
        guard let value = normalize(&digits, hint: hint), value.isFinite else { return nil }
        return negative ? -value : value
    }

    private static func normalize(_ s: inout String, hint: DecimalHint) -> Double? {
        let commaCount = s.filter { $0 == "," }.count
        let dotCount = s.filter { $0 == "." }.count
        var decimal: Character?

        if commaCount > 0 && dotCount > 0 {
            guard let lastComma = s.lastIndex(of: ","), let lastDot = s.lastIndex(of: ".") else { return nil }
            decimal = lastComma > lastDot ? "," : "."
        } else if commaCount > 0 || dotCount > 0 {
            let sep: Character = commaCount > 0 ? "," : "."
            let count = max(commaCount, dotCount)
            if count > 1 {
                decimal = nil // 1,234,567 → thousands only
            } else if let idx = s.firstIndex(of: sep) {
                let after = s[s.index(after: idx)...].count
                let before = String(s[..<idx])
                switch hint {
                case .comma: decimal = sep == "," ? sep : nil
                case .dot: decimal = sep == "." ? sep : nil
                case .auto:
                    let looksLikeThousands = after == 3 && !before.isEmpty && before.count <= 3 && before != "0"
                    decimal = looksLikeThousands ? nil : sep
                }
            }
        }

        var cleaned = ""
        for ch in s {
            if ch.isNumber { cleaned.append(ch) } else if ch == decimal { cleaned.append(".") }
        }
        guard !cleaned.isEmpty, cleaned != "." else { return nil }
        return Double(cleaned)
    }

    /// Looks at a whole column to decide which separator is the decimal one.
    static func detectHint(samples: [String]) -> DecimalHint {
        var comma = 0, dot = 0
        for sample in samples.prefix(200) {
            let s = sample.filter { $0.isNumber || $0 == "," || $0 == "." }
            let hasComma = s.contains(","), hasDot = s.contains(".")
            if hasComma && hasDot, let c = s.lastIndex(of: ","), let d = s.lastIndex(of: ".") {
                if c > d { comma += 3 } else { dot += 3 }
            } else if hasComma || hasDot {
                let sep: Character = hasComma ? "," : "."
                if s.filter({ $0 == sep }).count > 1 { continue }
                if let idx = s.firstIndex(of: sep) {
                    let after = s[s.index(after: idx)...].count
                    let before = s[..<idx].count
                    // 1–2 decimals, or 3 digits after a long / zero integer part ("12345.678", "0.125"), can only be decimals.
                    let isDecimal = after == 1 || after == 2 || (after == 3 && (before > 3 || s[..<idx] == "0"))
                    if isDecimal { if sep == "," { comma += 1 } else { dot += 1 } }
                }
            }
        }
        if comma > dot { return .comma }
        if dot > comma { return .dot }
        return .auto
    }
}

enum DateOrder { case dayFirst, monthFirst }

enum DateParser {
    /// Locale-aware default for ambiguous numeric dates (`03/04/2026`).
    static var localeDefaultOrder: DateOrder {
        let template = DateFormatter.dateFormat(fromTemplate: "yMd", options: 0, locale: AppPreferences.locale) ?? "dd/MM/y"
        let monthIndex = template.firstIndex(of: "M")
        let dayIndex = template.firstIndex(of: "d")
        if let monthIndex, let dayIndex, monthIndex < dayIndex { return .monthFirst }
        return .dayFirst
    }

    private static let monthNames: [String: Int] = [
        "jan": 1, "ene": 1, "feb": 2, "mar": 3, "apr": 4, "abr": 4, "may": 5, "jun": 6, "jul": 7,
        "aug": 8, "ago": 8, "sep": 9, "set": 9, "oct": 10, "nov": 11, "dec": 12, "dic": 12
    ]

    /// Returns `nil` for anything that is not a real calendar date (never silently "fixes" 31/02).
    static func parse(_ raw: String, order: DateOrder = localeDefaultOrder, calendar: Calendar = .current) -> Date? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if let cut = text.firstIndex(where: { $0 == "T" }) , text[text.startIndex..<cut].contains(where: \.isNumber) { text = String(text[..<cut]) }
        // Crypto exports append a time to a textual date: "2 ene 2026, 13:15:53".
        if let time = text.range(of: #"\s+\d{1,2}:\d{2}(?::\d{2})?.*$"#, options: .regularExpression) {
            text = String(text[..<time.lowerBound]).trimmingCharacters(in: CharacterSet(charactersIn: ", "))
        }

        // Compact yyyyMMdd
        if text.count == 8, text.allSatisfy(\.isNumber) {
            let y = Int(text.prefix(4)), m = Int(text.dropFirst(4).prefix(2)), d = Int(text.suffix(2))
            if let y, let m, let d { return make(y, m, d, calendar) }
        }

        // Tokens: numbers and month names; drop time part and filler words.
        let datePart = text.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        var tokens: [String]
        if let first = datePart.first, first.contains(where: { "/-.".contains($0) }) {
            tokens = first.split(whereSeparator: { "/-.".contains($0) }).map(String.init)
        } else {
            tokens = text.lowercased().split(whereSeparator: { " ,-/.".contains($0) }).map(String.init)
                .filter { $0 != "de" && $0 != "del" }
        }
        guard tokens.count == 3 else { return nil }

        // Textual month: "1 sep 2026", "September 1 2026".
        if let monthIdx = tokens.firstIndex(where: { $0.contains(where: \.isLetter) }) {
            let name = tokens[monthIdx].lowercased().folding(options: .diacriticInsensitive, locale: nil).prefix(3)
            guard let month = monthNames[String(name)] else { return nil }
            let rest = tokens.enumerated().filter { $0.offset != monthIdx }.compactMap { Int($0.element) }
            guard rest.count == 2 else { return nil }
            let (day, year) = rest[0] > 31 ? (rest[1], rest[0]) : (rest[0], rest[1])
            return make(expandYear(year, tokens.first(where: { Int($0) == year })?.count ?? 4), month, day, calendar)
        }

        let numbers = tokens.compactMap { Int($0) }
        guard numbers.count == 3 else { return nil }
        let lengths = tokens.map(\.count)

        if lengths[0] == 4 { return make(numbers[0], numbers[1], numbers[2], calendar) }
        guard lengths[2] == 4 || lengths[2] == 2 else { return nil }
        let year = expandYear(numbers[2], lengths[2])
        switch order {
        case .dayFirst: return make(year, numbers[1], numbers[0], calendar)
        case .monthFirst: return make(year, numbers[0], numbers[1], calendar)
        }
    }

    /// Decides day-first vs month-first by looking for an unambiguous value in a column.
    /// Returns `nil` when every sample is ambiguous.
    static func detectOrder(samples: [String]) -> DateOrder? {
        var dayFirstVotes = 0, monthFirstVotes = 0
        for sample in samples.prefix(300) {
            let part = sample.trimmingCharacters(in: .whitespaces).split(separator: " ").first.map(String.init) ?? ""
            let comps = part.split(whereSeparator: { "/-.".contains($0) }).compactMap { Int($0) }
            guard comps.count == 3, part.split(whereSeparator: { "/-.".contains($0) })[0].count != 4 else { continue }
            if comps[0] > 12 { dayFirstVotes += 1 } else if comps[1] > 12 { monthFirstVotes += 1 }
        }
        if dayFirstVotes > 0 && monthFirstVotes == 0 { return .dayFirst }
        if monthFirstVotes > 0 && dayFirstVotes == 0 { return .monthFirst }
        return nil
    }

    private static func expandYear(_ value: Int, _ digits: Int) -> Int {
        digits <= 2 ? 2000 + value : value
    }

    private static func make(_ year: Int, _ month: Int, _ day: Int, _ calendar: Calendar) -> Date? {
        guard (1900...2200).contains(year), (1...12).contains(month), (1...31).contains(day) else { return nil }
        var comps = DateComponents()
        comps.year = year; comps.month = month; comps.day = day
        guard let date = calendar.date(from: comps) else { return nil }
        let check = calendar.dateComponents([.year, .month, .day], from: date)
        return check.year == year && check.month == month && check.day == day ? date : nil
    }
}
