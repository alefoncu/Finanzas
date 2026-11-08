import Foundation

/// Compares incoming fingerprints with what is already stored so overlapping statements are safe.
struct DuplicateDetector {
    private let known: Set<String>

    init(existingFingerprints: some Sequence<String?>) {
        known = Set(existingFingerprints.compactMap { $0 })
    }

    func isDuplicate(_ fingerprint: String) -> Bool { known.contains(fingerprint) }

    /// Flags duplicates and unselects them by default; the user may re-select them on purpose.
    func mark(_ transactions: [ImportedTransaction]) -> [ImportedTransaction] {
        transactions.map { tx in
            var copy = tx
            copy.isDuplicate = tx.isDuplicate || isDuplicate(tx.fingerprint)
            copy.shouldImport = !copy.isDuplicate
            return copy
        }
    }
}
