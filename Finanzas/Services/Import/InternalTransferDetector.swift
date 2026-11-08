import Foundation

/// A stored movement of another account, used to pair transfers across imports.
struct StoredMovement: Equatable {
    let id: UUID
    let date: Date
    /// Positive = money in, negative = money out.
    let signedAmount: Double
    let bankName: String?
    let isInternalTransfer: Bool
    var accountIdentifier: String? = nil
    var originalDescription: String = ""
}

/// Recognises money moved between the user's own accounts (e.g. BBVA ↔ Revolut) so it is never
/// counted as income or expense. Three independent signals:
///  1. the description names the *other* own bank, or the account holder, in a transfer context;
///  2. Revolut-style internal operations (top-ups, currency exchange, pockets / vaults);
///  3. a movement of the opposite sign and same amount, a few days apart, in a different bank.
enum InternalTransferDetector {

    static let pairingWindowDays = 4

    // MARK: Signal 1 & 2 — text

    struct TextVerdict: Equatable {
        let confidence: Double
        let reason: String
    }

    static func textVerdict(
        description: String,
        bankName: String?,
        config: OwnAccountsConfig
    ) -> TextVerdict? {
        let text = MerchantCatalog.tokenized(description)
        guard !text.isEmpty else { return nil }
        // "Recargas" is Revolut's type for money received via Bizum too.
        if MerchantCatalog.matches(text, pattern: "BIZUM") { return nil }
        if CreditCardAnalytics.isRepayment(description: description) {
            return TextVerdict(confidence: 0.9, reason: loc("Card repayment: purchases are counted separately"))
        }

        let transferContext = ["TRANSFERENCIA", "TRANSFER", "TRASPASO", "TOP UP", "TOPUP", "RECARGA", "ENVIO", "TO", "FROM"]
            .contains { MerchantCatalog.matches(text, pattern: $0) }

        // Another own bank mentioned (BBVA statement saying "Revolut").
        for bank in config.banks where bank.name.caseInsensitiveCompare(bankName ?? "") != .orderedSame {
            if bank.keywords.contains(where: { MerchantCatalog.matches(text, pattern: $0) }) {
                return TextVerdict(confidence: 0.88, reason: loc("Mentions your %@ account", bank.name))
            }
        }

        // Rent is a payment to a landlord, even when the concept includes the account holder.
        if RecurringDetector.isRent(description) { return nil }

        // The holder's own name in a transfer.
        if transferContext, config.ownNames.contains(where: { text.contains(MerchantCatalog.tokenized($0)) }) {
            return TextVerdict(confidence: 0.82, reason: loc("Transfer to or from your own name"))
        }

        // Generic "between my accounts" wording.
        let ownWording = ["TRANSFERENCIA PROPIA", "ENTRE CUENTAS", "CUENTA PROPIA", "MIS CUENTAS", "OWN ACCOUNT", "TRASPASO"]
        if ownWording.contains(where: { MerchantCatalog.matches(text, pattern: $0) }) {
            return TextVerdict(confidence: 0.85, reason: loc("Described as a transfer between your own accounts"))
        }

        // Revolut-specific internal operations.
        if (bankName ?? "").caseInsensitiveCompare("Revolut") == .orderedSame || MerchantCatalog.matches(text, pattern: "REVOLUT") {
            let internalOps = ["EXCHANGED TO", "EXCHANGED FROM", "CAMBIO A", "CONVERSION A", "CAMBIO DE DIVISA", "POCKET", "VAULT", "BOVEDA", "SAVINGS", "AHORROS", "BOLSILLO", "CUENTA DE INVERSION", "INVESTMENT ACCOUNT", "MARGIN TRADING ACCOUNT", "REVX TRANSFER", "REVOLUT X", "REVOLUT DIGITAL ASSETS"]
            if internalOps.contains(where: { MerchantCatalog.matches(text, pattern: $0) }) {
                return TextVerdict(confidence: 0.85, reason: loc("Internal Revolut operation"))
            }
            if ["TOP UP", "TOPUP", "TOP UP BY", "RECARGA"].contains(where: { MerchantCatalog.matches(text, pattern: $0) }) {
                return TextVerdict(confidence: 0.75, reason: loc("Top-up of your Revolut account"))
            }
        }
        return nil
    }

    // MARK: Signal 3 — pairing

    /// Marks transfers in `incoming` and links them to stored movements when a pair is found.
    /// - Parameters:
    ///   - stored: movements already in the database, from any bank.
    static func apply(
        to incoming: [ImportedTransaction],
        bankName: String?,
        stored: [StoredMovement],
        config: OwnAccountsConfig = .current(),
        calendar: Calendar = .current
    ) -> [ImportedTransaction] {
        var result = incoming
        var usedStored = Set<UUID>()

        for index in result.indices {
            // Text signals first.
            if let verdict = textVerdict(description: result[index].originalDescription, bankName: bankName, config: config) {
                markTransfer(&result[index], confidence: verdict.confidence, reason: verdict.reason)
            }
        }

        // Pairing: prefer the closest date, one-to-one.
        guard let bank = bankName else { return result }
        for index in result.indices {
            let tx = result[index]
            guard tx.amount != 0, tx.pairedExistingID == nil, !tx.isDuplicate,
                  !MerchantCatalog.matches(MerchantCatalog.tokenized(tx.originalDescription), pattern: "BIZUM") else { continue }
            let cents = Int((tx.amount * 100).rounded())
            let candidates = stored.filter { movement in
                guard !usedStored.contains(movement.id),
                      let other = movement.bankName,
                      (other.caseInsensitiveCompare(bank) != .orderedSame || (tx.accountIdentifier != nil && movement.accountIdentifier != nil && tx.accountIdentifier != movement.accountIdentifier)),
                      Int((movement.signedAmount * 100).rounded()) == -cents else { return false }
                // Equal amounts alone do not turn an unrelated purchase/refund into a transfer.
                guard tx.isInternalTransfer || movement.isInternalTransfer || Self.hasTransferContext(tx.originalDescription) && Self.hasTransferContext(movement.originalDescription) else { return false }
                if MerchantCatalog.matches(MerchantCatalog.tokenized(movement.originalDescription), pattern: "BIZUM") { return false }
                let days = abs(calendar.dateComponents([.day], from: calendar.startOfDay(for: tx.date), to: calendar.startOfDay(for: movement.date)).day ?? 99)
                return days <= pairingWindowDays
            }
            guard let nearest = candidates.map({ dayDistance($0.date, tx.date, calendar: calendar) }).min() else { continue }
            let nearestCandidates = candidates.filter { dayDistance($0.date, tx.date, calendar: calendar) == nearest }
            guard nearestCandidates.count == 1, let match = nearestCandidates.first else {
                if !result[index].isInternalTransfer { flagAmbiguous(&result[index]) }
                continue
            }
            usedStored.insert(match.id)
            result[index].pairedExistingID = match.id
            markTransfer(&result[index], confidence: 0.96, reason: loc("Matches a movement of %@ with the opposite amount", match.bankName ?? ""))
        }
        return result
    }

    private static func distance(_ a: Date, _ b: Date) -> TimeInterval { abs(a.timeIntervalSince(b)) }

    private static func dayDistance(_ a: Date, _ b: Date, calendar: Calendar) -> Int {
        abs(calendar.dateComponents([.day], from: calendar.startOfDay(for: a), to: calendar.startOfDay(for: b)).day ?? 99)
    }

    private static func flagAmbiguous(_ tx: inout ImportedTransaction) {
        tx.needsReview = true
        tx.categoryReason = loc("Several movements could match this transfer. Please confirm which account it belongs to.")
    }

    private static func hasTransferContext(_ text: String) -> Bool {
        let normalized = MerchantCatalog.tokenized(text)
        return ["TRANSFER", "TRANSFERENCIA", "TRASPASO", "RECARGA", "TOP UP", "TOPUP", "RECIBO MES ANTERIOR", "MONTHLY CARD DEBIT"].contains { MerchantCatalog.matches(normalized, pattern: $0) }
    }

    private static func markTransfer(_ tx: inout ImportedTransaction, confidence: Double, reason: String) {
        guard confidence >= tx.transferConfidence else { return }
        tx.isInternalTransfer = true
        tx.transferReason = reason
        tx.transferConfidence = confidence
        // A user-created rule keeps its category; otherwise it is simply a transfer.
        if tx.categorySource != .userRule { tx.category = .transfers }
        tx.needsReview = confidence < 0.8
        tx.confidence = max(tx.confidence, confidence)
    }

    /// Pairs transfers across two statements imported together (e.g. BBVA and Revolut files in one go).
    static func pairWithin(_ transactions: [ImportedTransaction], calendar: Calendar = .current) -> [ImportedTransaction] {
        var result = transactions
        var used = Set<UUID>()
        for i in result.indices {
            guard !used.contains(result[i].id), !result[i].isDuplicate, let bankA = result[i].bankName, result[i].amount != 0,
                  !MerchantCatalog.matches(MerchantCatalog.tokenized(result[i].originalDescription), pattern: "BIZUM") else { continue }
            let cents = Int((result[i].amount * 100).rounded())
            let match = result.indices.filter { j in
                guard j != i, !used.contains(result[j].id), let bankB = result[j].bankName,
                      !result[j].isDuplicate,
                      (bankB.caseInsensitiveCompare(bankA) != .orderedSame || (result[i].accountIdentifier != nil && result[j].accountIdentifier != nil && result[i].accountIdentifier != result[j].accountIdentifier)),
                      Int((result[j].amount * 100).rounded()) == -cents else { return false }
                guard result[i].isInternalTransfer || result[j].isInternalTransfer || Self.hasTransferContext(result[i].originalDescription) && Self.hasTransferContext(result[j].originalDescription) else { return false }
                if MerchantCatalog.matches(MerchantCatalog.tokenized(result[j].originalDescription), pattern: "BIZUM") { return false }
                let days = abs(calendar.dateComponents([.day], from: calendar.startOfDay(for: result[i].date), to: calendar.startOfDay(for: result[j].date)).day ?? 99)
                return days <= pairingWindowDays
            }.min { distance(result[$0].date, result[i].date) < distance(result[$1].date, result[i].date) }
            if let j = match {
                used.insert(result[i].id); used.insert(result[j].id)
                markTransfer(&result[i], confidence: 0.96, reason: loc("Matches a movement of %@ with the opposite amount", result[j].bankName ?? ""))
                markTransfer(&result[j], confidence: 0.96, reason: loc("Matches a movement of %@ with the opposite amount", bankA))
            }
        }
        return result
    }
}
