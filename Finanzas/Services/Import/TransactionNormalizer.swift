import Foundation

/// Turns a noisy bank description into a readable merchant name. The original is never altered:
/// callers keep it separately in `originalDescription`.
enum TransactionNormalizer {

    private static let prefixPatterns = [
        "^(PAGO|COMPRA)\\s+(CON\\s+)?TARJ(ETA)?\\.?(\\s+DE\\s+(CREDITO|DEBITO))?(\\s+EN)?\\s*",
        "^COMPRA\\s+(EN\\s+)?",
        "^PAGO\\s+(EN\\s+)?",
        "^TARJ(ETA)?\\.?\\s*",
        "^RECIBO\\s+",
        "^CARD PAYMENT( TO)?\\s+",
        "^PAYMENT TO\\s+"
    ]

    private static let noisePatterns = [
        "\\b\\d{4}\\s?\\*+\\s?\\d*\\b",          // masked card 4598****1234
        "\\*{2,}\\d*",                            // ****1234
        "\\bTARJ\\.?\\s*\\d{4}\\b",              // TARJ. 4598
        "\\b(CARD|TARJETA)\\s+\\d{4}\\b",
        "\\b\\d{3,}\\b",                          // terminal numbers, ids, references
        "\\b(ES|ESP|SPAIN|ESPANA)\\s*$",         // trailing country
        "\\bHELP\\.[A-Z]+\\.COM\\b",
        "\\bWWW\\.[A-Z0-9.-]+\\b"
    ]

    /// Some card feeds mangle characters inside upper-case names: `Ñ` arrives as `ã` and the
    /// apostrophe as `û` ("SANLUQUEãA", "MCDONALDûS"). Inside a word whose other letters are all
    /// capitals, a lower-case `ã` or `û` can only be that corruption, so it is repaired. Words with
    /// normal lower-case text ("través", "Muñoz") are never touched.
    static func repairBankEncoding(_ text: String) -> String {
        guard text.contains("ã") || text.contains("û") else { return text }
        return text.split(separator: " ", omittingEmptySubsequences: false).map { word -> String in
            let letters = word.filter { $0.isLetter && $0 != "ã" && $0 != "û" }
            guard letters.count >= 2, letters.allSatisfy(\.isUppercase) else { return String(word) }
            return String(word).replacingOccurrences(of: "ã", with: "Ñ").replacingOccurrences(of: "û", with: "'")
        }.joined(separator: " ")
    }

    /// - Parameter context: extra bank text (type, observations) searched for known merchants only.
    static func merchantName(from original: String, context: String? = nil) -> String {
        let collapsed = repairBankEncoding(original)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !collapsed.isEmpty else { return original }

        let tokens = MerchantCatalog.tokenized([collapsed, context ?? ""].joined(separator: " "))
        if let known = MerchantCatalog.merchant(in: tokens) { return known.name }

        var text = TransactionFingerprint.normalize(collapsed)
        for pattern in prefixPatterns {
            text = text.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        for pattern in noisePatterns {
            text = text.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        text = text
            .replacingOccurrences(of: "[*#]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: " -/.,:;"))
        guard text.count >= 2 else { return collapsed }
        return text.capitalized
    }
}
