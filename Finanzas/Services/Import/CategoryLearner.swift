import Foundation

/// A past movement the user already categorised; the learner's training data.
struct CategoryExample: Equatable {
    let text: String
    var merchant: String? = nil
    let category: FinanceCategory
    let isIncome: Bool
    var isUserConfirmed = false
}

/// Local, deterministic "learning from your own history": a small multinomial Naive Bayes over the words
/// of the merchant / description, plus an exact-merchant lookup. Nothing leaves the Mac and nothing is stored:
/// it is rebuilt from the transactions every time it is needed.
struct CategoryLearner {
    struct Guess: Equatable {
        let category: FinanceCategory
        let confidence: Double
        let reason: String
        var isUserConfirmed = false
    }

    private struct Model {
        var tokenCounts: [String: [FinanceCategory: Int]] = [:]
        var tokensPerCategory: [FinanceCategory: Int] = [:]
        var examplesPerCategory: [FinanceCategory: Int] = [:]
        var merchantKeys: [String: [FinanceCategory: Int]] = [:]
        var confirmedMerchantKeys: [String: [FinanceCategory: Int]] = [:]
        var total = 0
    }

    private var expense = Model()
    private var income = Model()

    static let empty = CategoryLearner(examples: [])

    init(examples: [CategoryExample]) {
        for example in examples {
            let tokens = Set(Self.tokens(example.text))
            let key = Self.key(example.merchant, fallback: example.text)
            guard !tokens.isEmpty else { continue }
            if example.isUserConfirmed && !key.isEmpty {
                if example.isIncome { income.confirmedMerchantKeys[key, default: [:]][example.category, default: 0] += 1 }
                else { expense.confirmedMerchantKeys[key, default: [:]][example.category, default: 0] += 1 }
            }
            guard example.category != .other else { continue }
            if example.isIncome { Self.add(tokens, key, example.category, to: &income) }
            else { Self.add(tokens, key, example.category, to: &expense) }
        }
    }

    var isEmpty: Bool { expense.total == 0 && income.total == 0 && expense.confirmedMerchantKeys.isEmpty && income.confirmedMerchantKeys.isEmpty }

    // MARK: Prediction

    func predict(_ text: String, merchant: String? = nil, isIncome: Bool) -> Guess? {
        let model = isIncome ? income : expense
        // 1. The same merchant seen before: the strongest signal there is.
        let key = Self.key(merchant, fallback: text)
        if let confirmed = model.confirmedMerchantKeys[key], let best = Self.winner(confirmed) {
            // Conflicting choices can represent different purchases at the same merchant: ask for review.
            if confirmed.count > 1 {
                return Guess(category: best.key, confidence: 0.49,
                    reason: loc("You have used different categories for this merchant. Please review this movement."), isUserConfirmed: true)
            }
            return Guess(category: best.key, confidence: 0.98,
                reason: loc("Uses the category you confirmed for this merchant"), isUserConfirmed: true)
        }
        guard model.total > 0 else { return nil }
        if !key.isEmpty, let seen = model.merchantKeys[key] {
            let count = seen.values.reduce(0, +)
            if let best = Self.winner(seen) {
                let share = Double(best.value) / Double(count)
                if share >= 0.7 {
                    let confidence = min(0.92, 0.62 + 0.1 * Double(min(count, 3))) * (share == 1 ? 1 : 0.95)
                    return Guess(category: best.key, confidence: confidence, reason: loc("You categorised “%@” like this before", key.capitalized))
                }
            }
        }

        // 2. Word-level evidence.
        let tokens = Set(Self.tokens(text))
        let known = tokens.filter { model.tokenCounts[$0] != nil }
        guard !known.isEmpty else { return nil }

        let vocabulary = Double(model.tokenCounts.count)
        var scores: [FinanceCategory: Double] = [:]
        for (category, examples) in model.examplesPerCategory {
            var score = log(Double(examples) / Double(model.total))
            let denominator = Double(model.tokensPerCategory[category] ?? 0) + vocabulary
            for token in known {
                let count = Double(model.tokenCounts[token]?[category] ?? 0)
                score += log((count + 0.5) / denominator)
            }
            scores[category] = score
        }
        guard let top = scores.max(by: { $0.value == $1.value ? $0.key.rawValue > $1.key.rawValue : $0.value < $1.value }) else { return nil }
        let normalizer = scores.values.reduce(0) { $0 + exp($1 - top.value) }
        let posterior = 1 / normalizer

        // The winning category must actually own at least one of the words (not just win on the prior).
        let support = known.reduce(0) { $0 + (model.tokenCounts[$1]?[top.key] ?? 0) }
        guard support >= 2, posterior >= 0.6 else { return nil }
        let confidence = min(0.85, posterior * 0.85)
        return Guess(category: top.key, confidence: confidence, reason: loc("Similar to movements you categorised before"))
    }

    // MARK: Text handling

    private static let stopWords: Set<String> = [
        "PAGO", "COMPRA", "TARJETA", "TARJ", "CON", "EN", "DE", "DEL", "LA", "EL", "LOS", "LAS", "Y", "A", "POR", "PARA",
        "RECIBO", "CARD", "PAYMENT", "TO", "COM", "WWW", "ES", "ESP", "SPAIN", "SL", "SA", "SLU", "SAU", "MOVEMENT", "MOVIMIENTO",
        "TRANSFERENCIA", "TRANSFER", "BIZUM", "TRASPASO"
    ]

    static func tokens(_ text: String) -> [String] {
        MerchantCatalog.tokenized(text).split(separator: " ").map(String.init).filter { token in
            token.count >= 3 && !stopWords.contains(token) && !token.contains(where: \.isNumber)
        }
    }

    /// Merchant identity: the meaningful words of the merchant name (or, lacking one, the description).
    static func key(_ merchant: String?, fallback: String) -> String {
        let name = (merchant?.isEmpty == false ? merchant : nil) ?? fallback
        return tokens(name).prefix(4).joined(separator: " ")
    }

    private static func winner(_ counts: [FinanceCategory: Int]) -> (key: FinanceCategory, value: Int)? {
        counts.max { $0.value == $1.value ? $0.key.rawValue > $1.key.rawValue : $0.value < $1.value }
    }

    private static func add(_ tokens: Set<String>, _ key: String, _ category: FinanceCategory, to model: inout Model) {
        model.total += 1
        model.examplesPerCategory[category, default: 0] += 1
        model.merchantKeys[key, default: [:]][category, default: 0] += 1
        for token in tokens {
            model.tokenCounts[token, default: [:]][category, default: 0] += 1
            model.tokensPerCategory[category, default: 0] += 1
        }
    }
}
