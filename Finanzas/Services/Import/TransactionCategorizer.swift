import Foundation

/// How a rule's text is compared with the (tokenised) description.
enum RuleMatchMode: String, Codable, CaseIterable, Identifiable {
    /// The words appear anywhere ("AMAZON" matches "AMAZON PRIME ES").
    case contains
    /// The text starts with the words.
    case startsWith
    /// The whole text is exactly the words.
    case exact
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .contains: return loc("Contains")
        case .startsWith: return loc("Starts with")
        case .exact: return loc("Is exactly")
        }
    }
}

struct CategoryRule: Equatable {
    /// Normalized merchant text the rule looks for. May be empty when the rule only has other conditions.
    let pattern: String
    let category: FinanceCategory
    var matchMode: RuleMatchMode = .contains
    /// Bounds of the absolute amount (inclusive).
    var minAmount: Double?
    var maxAmount: Double?
    /// Restricts the rule to one account (last digits) or bank.
    var accountDigits: String?
    var bankName: String?

    init(
        pattern: String, category: FinanceCategory, matchMode: RuleMatchMode = .contains,
        minAmount: Double? = nil, maxAmount: Double? = nil, accountDigits: String? = nil, bankName: String? = nil
    ) {
        self.pattern = pattern; self.category = category; self.matchMode = matchMode
        self.minAmount = minAmount; self.maxAmount = maxAmount
        self.accountDigits = accountDigits; self.bankName = bankName
    }

    /// A rule with no condition at all would match everything, so it never matches.
    var hasConditions: Bool {
        !MerchantCatalog.tokenized(pattern).isEmpty || minAmount != nil || maxAmount != nil || accountDigits != nil || bankName != nil
    }

    /// More conditions, then a longer pattern, means more specific (and therefore first).
    var specificity: Int {
        var score = MerchantCatalog.tokenized(pattern).count > 0 ? 10 + pattern.count : 0
        if matchMode == .exact { score += 5 }
        if minAmount != nil || maxAmount != nil { score += 8 }
        if accountDigits != nil { score += 8 }
        if bankName != nil { score += 4 }
        return score
    }

    func matches(tokenizedText text: String, amount: Double, account: String? = nil, bank: String? = nil) -> Bool {
        guard hasConditions else { return false }
        let magnitude = abs(amount)
        if let minAmount, magnitude < minAmount - 0.0001 { return false }
        if let maxAmount, magnitude > maxAmount + 0.0001 { return false }
        if let accountDigits, TransactionFingerprint.normalize(accountDigits) != TransactionFingerprint.normalize(account ?? "") { return false }
        if let bankName, TransactionFingerprint.normalize(bankName) != TransactionFingerprint.normalize(bank ?? "") { return false }
        let wanted = MerchantCatalog.tokenized(pattern)
        if wanted.isEmpty { return true }
        switch matchMode {
        case .contains: return MerchantCatalog.matches(text, pattern: pattern)
        case .startsWith: return text == wanted || text.hasPrefix(wanted + " ") || (wanted.count > 4 && text.hasPrefix(wanted))
        case .exact: return text == wanted
        }
    }
}

/// What a rule would touch, so the user can see the impact before saving it.
enum RuleImpact {
    struct Result: Equatable {
        var matching = 0
        /// Matching movements whose category would change.
        var wouldChange = 0
        var examples: [String] = []
    }

    static func evaluate(_ rule: CategoryRule, in transactions: [FinanceTransaction], exampleLimit: Int = 3) -> Result {
        var result = Result()
        guard rule.hasConditions else { return result }
        for tx in transactions where !tx.isInternalTransfer {
            let text = MerchantCatalog.tokenized([tx.merchantName, tx.originalDescription, tx.note.isEmpty ? nil : tx.note].compactMap { $0 }.joined(separator: " "))
            guard rule.matches(tokenizedText: text, amount: tx.amount, account: tx.accountIdentifier, bank: tx.bankName) else { continue }
            result.matching += 1
            if tx.category != rule.category { result.wouldChange += 1 }
            if result.examples.count < exampleLimit { result.examples.append(tx.displayTitle) }
        }
        return result
    }

    /// Applies the rule to the movements it matches. Returns how many changed category.
    @discardableResult
    static func apply(_ rule: CategoryRule, to transactions: [FinanceTransaction]) -> Int {
        guard rule.hasConditions else { return 0 }
        var changed = 0
        for tx in transactions where !tx.isInternalTransfer && tx.category != rule.category {
            let text = MerchantCatalog.tokenized([tx.merchantName, tx.originalDescription, tx.note.isEmpty ? nil : tx.note].compactMap { $0 }.joined(separator: " "))
            guard rule.matches(tokenizedText: text, amount: tx.amount, account: tx.accountIdentifier, bank: tx.bankName) else { continue }
            tx.category = rule.category
            tx.touch()
            changed += 1
        }
        return changed
    }
}

struct CategoryPrediction: Equatable {
    enum Source: Equatable { case userRule, knownMerchant, learned, keyword, fallback }

    let category: FinanceCategory
    let confidence: Double
    let reason: String?
    let source: Source

    static let reviewThreshold = 0.6
    var needsReview: Bool { confidence < Self.reviewThreshold }
}

/// Deterministic, local, rule-based categorisation (not AI).
/// Priority: explicit rules, confirmed personal categories, catalog defaults, historical/keyword evidence, then review.
enum TransactionCategorizer {

    static func categorize(
        description: String,
        merchant: String? = nil,
        amount: Double,
        userRules: [CategoryRule] = [],
        learner: CategoryLearner = .empty,
        account: String? = nil,
        bank: String? = nil
    ) -> CategoryPrediction {
        let text = MerchantCatalog.tokenized([description, merchant ?? ""].joined(separator: " "))
        let isIncome = amount > 0

        // 1. User-created rules always win; the longest (most specific) pattern first.
        if let rule = userRules.sorted(by: { $0.specificity > $1.specificity })
            .first(where: { $0.matches(tokenizedText: text, amount: amount, account: account, bank: bank) }) {
            let label = rule.pattern.isEmpty ? loc("amount or account") : rule.pattern.capitalized
            return CategoryPrediction(category: rule.category, confidence: 1, reason: loc("Your rule for “%@”", label), source: .userRule)
        }

        // Explicit personal corrections outrank catalog defaults; conflicts stay visible for review.
        let learned = learner.predict([description, merchant ?? ""].joined(separator: " "), merchant: merchant, isIncome: isIncome)
        if let learned, learned.isUserConfirmed {
            return CategoryPrediction(category: learned.category, confidence: learned.confidence, reason: learned.reason, source: .learned)
        }

        // Income has its own vocabulary.
        if isIncome {
            for keyword in MerchantCatalog.incomeKeywords where keyword.words.contains(where: { MerchantCatalog.matches(text, pattern: $0) }) {
                return CategoryPrediction(category: keyword.category, confidence: keyword.confidence, reason: keyword.category == .salary ? loc("Looks like a payroll payment") : loc("Looks like interest or dividends"), source: .keyword)
            }
        }

        // 2. Known merchants.
        if let merchant = MerchantCatalog.merchant(in: text) {
            if isIncome {
                // Money back from a shop is most likely a refund: filing it under the shop's category nets it
                // against that spending. Still reviewed, since it can also be a sale or a payout.
                let refundable = FinanceCategory.refundCategories.contains(merchant.category)
                return CategoryPrediction(category: refundable ? merchant.category : .other, confidence: 0.45,
                                          reason: loc("Money received from %@ (refund?)", merchant.name), source: .knownMerchant)
            }
            return CategoryPrediction(category: merchant.category, confidence: 0.95, reason: loc("Known merchant: %@", merchant.name), source: .knownMerchant)
        }

        // 3. Own history vs. generic keywords: the more confident one wins (history on ties).
        var keywordPrediction: CategoryPrediction?
        if !isIncome {
            for keyword in MerchantCatalog.keywords where keyword.words.contains(where: { MerchantCatalog.matches(text, pattern: $0) }) {
                keywordPrediction = CategoryPrediction(category: keyword.category, confidence: keyword.confidence, reason: loc("Matches a common keyword"), source: .keyword)
                break
            }
        }
        if let learned, learned.confidence >= (keywordPrediction?.confidence ?? 0) {
            return CategoryPrediction(category: learned.category, confidence: learned.confidence, reason: learned.reason, source: .learned)
        }
        if let keywordPrediction { return keywordPrediction }
        if let learned, learned.confidence >= CategoryPrediction.reviewThreshold {
            return CategoryPrediction(category: learned.category, confidence: learned.confidence, reason: learned.reason, source: .learned)
        }
        if MerchantCatalog.transferKeywords.contains(where: { MerchantCatalog.matches(text, pattern: $0) }) {
            return CategoryPrediction(category: .transfers, confidence: 0.5, reason: loc("Generic transfer: please confirm"), source: .keyword)
        }

        // 4. Fallback.
        return CategoryPrediction(category: .other, confidence: 0.2, reason: nil, source: .fallback)
    }
}
