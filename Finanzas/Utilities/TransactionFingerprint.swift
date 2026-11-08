import Foundation
import CryptoKit

/// Deterministic identity of a bank movement, used to detect overlapping statements.
enum TransactionFingerprint {
    /// - Parameter occurrence: 1-based index of identical movements (same day / amount / text)
    ///   inside one statement, so two real identical coffees are not collapsed into one,
    ///   while the same two coffees in an overlapping file still match one-to-one.
    static func make(
        date: Date,
        amount: Double,
        description: String,
        account: String?,
        occurrence: Int = 1,
        calendar: Calendar = .current
    ) -> String {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let day = String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
        let cents = Int((amount * 100).rounded())
        let raw = [day, String(cents), normalize(description), account ?? "", String(occurrence)]
            .joined(separator: "|")
        let digest = SHA256.hash(data: Data(raw.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// Uppercased, accent-free, whitespace-collapsed text.
    static func normalize(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .uppercased()
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }
}
