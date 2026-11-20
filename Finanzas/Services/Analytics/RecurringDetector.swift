import Foundation

struct RecurringCandidate: Identifiable, Equatable {
    let key: String
    let name: String
    let typicalAmount: Double
    let category: FinanceCategory
    let occurrences: Int
    let lastDate: Date
    let dayOfMonth: Int
    var intervalMonths: Int = 1
    var id: String { key }
}

/// Small thread-safe memo for values that depend only on a movement's text. Repeated descriptions
/// (the usual case for recurring charges) are evaluated once instead of once per movement.
private final class TextMemo<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: Value] = [:]
    private let limit: Int
    init(limit: Int = 20_000) { self.limit = limit }

    func value(for key: String, compute: () -> Value) -> Value {
        lock.lock()
        if let hit = storage[key] { lock.unlock(); return hit }
        lock.unlock()
        let computed = compute()
        lock.lock()
        if storage.count >= limit { storage.removeAll(keepingCapacity: true) }
        storage[key] = computed
        lock.unlock()
        return computed
    }
}

/// Finds monthly repeating expenses. It only *suggests*; nothing is created without user consent.
enum RecurringDetector {

    private static let usageMemo = TextMemo<Bool>()
    private static let repaymentMemo = TextMemo<Bool>()
    private static let stemMemo = TextMemo<(base: String, perAmount: Bool)>()

    private static func textKey(_ tx: FinanceTransaction, _ parts: [String?]) -> String {
        parts.map { $0 ?? "\u{0}" }.joined(separator: "\u{1}")
    }

    static func isUsageCharge(_ tx: FinanceTransaction) -> Bool {
        let key = textKey(tx, [tx.originalDescription, tx.merchantName, tx.note])
        return usageMemo.value(for: key) { computeIsUsageCharge(tx) }
    }

    private static func computeIsUsageCharge(_ tx: FinanceTransaction) -> Bool {
        let text = MerchantCatalog.tokenized([tx.originalDescription, tx.merchantName, tx.note].compactMap { $0 }.joined(separator: " "))
        let isAI = ["OPENAI", "CHATGPT", "ANTHROPIC", "CLAUDE"].contains { MerchantCatalog.matches(text, pattern: $0) }
        return isAI && ["CREDIT", "API", "TOP UP", "TOPUP"].contains { MerchantCatalog.matches(text, pattern: $0) }
    }

    /// Re-evaluate descriptions too, so previously imported movements benefit from catalog updates.
    static func knownSubscription(for tx: FinanceTransaction) -> MerchantCatalog.Merchant? {
        // Import audit notes include labels such as "Consumo". Those are not
        // merchant identities (the catalogue otherwise matches "Consum").
        let identity = [tx.originalDescription, tx.merchantName].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        let text = MerchantCatalog.tokenized(identity.isEmpty ? tx.note : identity)
        // Usage credits and API top-ups are not a fixed subscription.
        guard !isUsageCharge(tx) else { return nil }
        if isAppleBilling(tx) {
            return MerchantCatalog.Merchant(patterns: ["APPLE.COM/BILL"], name: "Apple", category: .subscriptions)
        }
        guard let merchant = MerchantCatalog.merchant(in: text), merchant.category == .subscriptions else { return nil }
        return merchant
    }

    /// App Store bills may represent different subscriptions. Keep amounts separate;
    /// Apple Pay top-ups are funding movements, not App Store bills.
    static func isAppleBilling(_ tx: FinanceTransaction) -> Bool {
        let source = MerchantCatalog.tokenized(tx.merchantName ?? tx.originalDescription ?? "")
        return source == "APPLE" || source == "APPLE COM BILL"
    }

    static func isRent(_ text: String) -> Bool {
        let text = MerchantCatalog.tokenized(text)
        return ["ALQUILER", "ARRENDAMIENTO", "RENT"].contains { MerchantCatalog.matches(text, pattern: $0) }
            && !["COCHE", "CAR", "VEHICULO", "RENT A CAR"].contains { MerchantCatalog.matches(text, pattern: $0) }
    }

    static func utilityProvider(for tx: FinanceTransaction) -> MerchantCatalog.Merchant? {
        let text = MerchantCatalog.tokenized([tx.originalDescription, tx.merchantName].compactMap { $0 }.joined(separator: " "))
        guard let merchant = MerchantCatalog.merchant(in: text), merchant.category == .housing else { return nil }
        return merchant
    }

    static func category(for tx: FinanceTransaction) -> FinanceCategory {
        if tx.categoryWasConfirmed { return tx.category }
        if knownSubscription(for: tx) != nil { return .subscriptions }
        if utilityProvider(for: tx) != nil { return .housing }
        let text = [tx.originalDescription, tx.merchantName, tx.note].compactMap { $0 }.joined(separator: " ")
        if isRent(text) { return .housing }
        let prediction = TransactionCategorizer.categorize(description: text, amount: -tx.amount)
        return prediction.category == .insurance ? .insurance : tx.category
    }

    static func merchantKey(for tx: FinanceTransaction) -> String {
        // The stem depends only on the movement's text and category; only Apple/OpenAI keys add the amount.
        let key = textKey(tx, [tx.originalDescription, tx.merchantName, tx.note, tx.category.rawValue, tx.categoryWasConfirmed ? "1" : "0"])
        let stem = stemMemo.value(for: key) { computeKeyStem(for: tx) }
        return stem.perAmount ? "\(stem.base)|AMOUNT:\(Int((tx.amount * 100).rounded()))" : stem.base
    }

    private static func computeKeyStem(for tx: FinanceTransaction) -> (base: String, perAmount: Bool) {
        if isAppleBilling(tx) { return ("APPLE", true) }
        if let merchant = knownSubscription(for: tx), merchant.name != "Apple" {
            let key = TransactionFingerprint.normalize(merchant.name)
            return (key, key == "OPENAI")
        }
        if let merchant = utilityProvider(for: tx) { return (TransactionFingerprint.normalize(merchant.name), false) }
        let source = tx.merchantName.flatMap { $0.isEmpty ? nil : $0 } ?? tx.originalDescription ?? tx.note
        let rent = isRent([tx.originalDescription, tx.note, source].compactMap { $0 }.joined(separator: " "))
        // Known subscriptions and utilities were ruled out above, so only rent and the categorizer are left.
        guard rent || isInsurance(tx) else { return (TransactionFingerprint.normalize(source), false) }
        // Keep the payee and policy/account digits. Only billing dates and month names vary.
        var stable = MerchantCatalog.tokenized(rent ? (tx.originalDescription ?? source) : source)
        stable = stable.replacingOccurrences(of: #"\b\d{1,2} \d{1,2} (?:20)?\d{2}\b|\b20\d{2}\b"#, with: " ", options: .regularExpression)
        let months = Set(["ENERO", "FEBRERO", "MARZO", "ABRIL", "MAYO", "JUNIO", "JULIO", "AGOSTO", "SEPTIEMBRE", "OCTUBRE", "NOVIEMBRE", "DICIEMBRE", "JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE", "JULY", "AUGUST", "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER"])
        stable = stable.split(separator: " ").filter { !months.contains(String($0)) }.joined(separator: " ")
        return (TransactionFingerprint.normalize(stable), false)
    }

    /// `category(for:) == .insurance` for a movement already known not to be a subscription or utility.
    private static func isInsurance(_ tx: FinanceTransaction) -> Bool {
        if tx.categoryWasConfirmed { return tx.category == .insurance }
        let text = [tx.originalDescription, tx.merchantName, tx.note].compactMap { $0 }.joined(separator: " ")
        if isRent(text) { return false }
        let prediction = TransactionCategorizer.categorize(description: text, amount: -tx.amount)
        return prediction.category == .insurance || tx.category == .insurance
    }

    static func legacyKey(for tx: FinanceTransaction) -> String {
        let source = tx.merchantName.flatMap { $0.isEmpty ? nil : $0 } ?? tx.originalDescription ?? tx.note
        return TransactionFingerprint.normalize(source)
    }

    static func matches(_ tx: FinanceTransaction, key: String) -> Bool {
        let source = tx.merchantName.flatMap { $0.isEmpty ? nil : $0 } ?? tx.originalDescription ?? tx.note
        return merchantKey(for: tx) == key || TransactionFingerprint.normalize(source) == key
    }

    private static func isRepayment(_ tx: FinanceTransaction) -> Bool {
        let key = textKey(tx, [tx.originalDescription, tx.merchantName, tx.note])
        return repaymentMemo.value(for: key) { CreditCardAnalytics.isRepayment(tx) }
    }

    static func isEligibleExpense(_ tx: FinanceTransaction) -> Bool {
        guard tx.type == .expense, !isUsageCharge(tx), !isRepayment(tx) else { return false }
        // Older imports could misclassify rent bearing the holder's name as an own-account transfer.
        return tx.countsInFlow || (tx.source == .bankImport && !tx.categoryWasConfirmed
            && isRent(tx.originalDescription ?? tx.note)
            && InternalTransferDetector.textVerdict(description: tx.originalDescription ?? tx.note, bankName: tx.bankName, config: .current()) == nil)
    }

    static func detect(
        _ all: [FinanceTransaction],
        excluding confirmedKeys: Set<String> = [],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [RecurringCandidate] {
        let groups = Dictionary(grouping: all.filter(isEligibleExpense), by: merchantKey(for:))
        var result: [RecurringCandidate] = []
        for (key, group) in groups where !key.isEmpty && !confirmedKeys.contains(key) {
            // The canonical key was already computed by grouping. Only the legacy
            // source-name alias remains to check, once per movement rather than per key.
            if !confirmedKeys.isEmpty && group.contains(where: { confirmedKeys.contains(legacyKey(for: $0)) }) { continue }
            let sorted = group.sorted { $0.date < $1.date }
            guard let last = sorted.last else { continue }
            let category = category(for: last)
            let known = knownSubscription(for: last)
            let amounts = sorted.map(\.amount).sorted()
            let median = amounts[amounts.count / 2]
            guard median > 0 else { continue }
            let gaps = zip(sorted, sorted.dropFirst()).map { pair -> Int in
                // A monthly charge can fall twice in March and skip April
                // (March 2, March 31, May 4). Measure elapsed time first.
                let days = calendar.dateComponents([.day], from: pair.0.date, to: pair.1.date).day ?? 0
                let months = max(0, Int((Double(days) / 30.4375).rounded()))
                let expected = calendar.date(byAdding: .month, value: months, to: pair.0.date) ?? pair.0.date
                let drift = abs(calendar.dateComponents([.day], from: expected, to: pair.1.date).day ?? 99)
                return drift <= 7 ? months : 0
            }
            let rhythm = [1, 3, 6, 12].first { interval in
                !gaps.isEmpty && Double(gaps.filter { $0 == interval }.count) / Double(gaps.count) >= 0.7
            }
            let text = MerchantCatalog.tokenized(last.originalDescription ?? last.note)
            let explicitAnnual = category == .insurance && ["ANUAL", "YEARLY", "ANNUAL"].contains { MerchantCatalog.matches(text, pattern: $0) }
            let identifiable = known != nil && known?.name != "Apple"
            let utility = utilityProvider(for: last)
            let fixed = category == .insurance || isRent(text) || utility != nil
            let interval = rhythm ?? (explicitAnnual ? 12 : 1)
            let daysSinceLast = calendar.dateComponents([.day], from: last.date, to: now).day ?? -1
            // Explicit fixed expenses remain reviewable even when the imported
            // statement is old. They do not enter forecasts until confirmed.
            guard daysSinceLast >= 0,
                  daysSinceLast <= interval * 31 + 14 || (fixed && sorted.count >= 2) else { continue }
            if !identifiable && !explicitAnnual {
                let enough = sorted.count >= 3 || (sorted.count >= 2 && (fixed || category == .subscriptions))
                guard (enough && rhythm != nil) || (sorted.count == 1 && isRent(text)),
                      utility != nil || amounts.allSatisfy({ abs($0 - median) / median <= (fixed ? 0.25 : 0.10) }) else { continue }
            }
            result.append(RecurringCandidate(key: key, name: isRent(text) ? loc("Rent") : utility?.name ?? known?.name ?? last.displayTitle,
                typicalAmount: identifiable ? last.amount : median, category: category, occurrences: sorted.count,
                lastDate: last.date, dayOfMonth: calendar.component(.day, from: last.date), intervalMonths: interval))
        }
        return result.sorted { $0.typicalAmount / Double($0.intervalMonths) > $1.typicalAmount / Double($1.intervalMonths) }
    }

    /// Confirmed recurring payments that have not shown up yet this month.
    static func upcomingAmount(
        confirmed: [RecurringPayment],
        transactions: [FinanceTransaction],
        month: Date,
        calendar: Calendar = .current
    ) -> Double {
        let end = calendar.monthInterval(for: month).end
        return RecurringAnalytics.schedule(confirmed: confirmed, transactions: transactions, now: month, calendar: calendar)
            .filter { $0.date < end }.reduce(0) { $0 + $1.payment.amount }
    }
}
