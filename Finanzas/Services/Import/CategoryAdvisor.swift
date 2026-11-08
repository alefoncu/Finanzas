import Foundation
import SwiftData

/// Suggests and fixes categories using everything the app knows: user rules, the merchant catalog and
/// the user's own categorised history. Used by the manual entry forms and the "re-categorise Other" action.
struct CategoryAdvisor {
    var rules: [CategoryRule] = []
    var learner: CategoryLearner = .empty

    static func learner(from transactions: [FinanceTransaction]) -> CategoryLearner {
        CategoryLearner(examples: transactions.compactMap { tx in
            guard !tx.isInternalTransfer, !tx.isSplit, (tx.category != .other || tx.categoryWasConfirmed), tx.category != .transfers else { return nil }
            return CategoryExample(
                text: [tx.merchantName, tx.originalDescription, tx.note.isEmpty ? nil : tx.note].compactMap { $0 }.joined(separator: " "),
                merchant: tx.merchantName, category: tx.category, isIncome: tx.type == .income,
                isUserConfirmed: tx.categoryWasConfirmed || tx.source == .manual
            )
        })
    }

    static func load(from context: ModelContext) -> CategoryAdvisor {
        let transactions = (try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? []
        let rules = ((try? context.fetch(FetchDescriptor<MerchantCategoryRule>())) ?? []).compactMap(\.asCategoryRule)
        return CategoryAdvisor(rules: rules, learner: learner(from: transactions))
    }

    /// A category for what the user typed, or nil when nothing trustworthy matches.
    func suggest(merchant: String, note: String = "", type: TransactionType) -> CategoryPrediction? {
        let text = [merchant, note].filter { !$0.isEmpty }.joined(separator: " ")
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        let prediction = TransactionCategorizer.categorize(
            description: text, merchant: merchant.isEmpty ? nil : merchant,
            amount: type == .income ? 1 : -1, userRules: rules, learner: learner
        )
        guard prediction.source != .fallback, !prediction.needsReview else { return nil }
        if type == .expense, !FinanceCategory.expenseCategories.contains(prediction.category) { return nil }
        if type == .income, !FinanceCategory.selectableCategories(for: .income).contains(prediction.category) { return nil }
        return prediction
    }

    /// Re-categorises movements left in "Other" when a confident answer exists. Returns how many changed.
    @discardableResult
    static func recategorizeOther(in context: ModelContext) throws -> Int {
        let advisor = load(from: context)
        let all = try context.fetch(FetchDescriptor<FinanceTransaction>())
        var changed = 0
        for tx in all where tx.category == .other && !tx.isInternalTransfer {
            let text = [tx.merchantName, tx.originalDescription].compactMap { $0 }.joined(separator: " ")
            guard let prediction = advisor.suggest(merchant: tx.merchantName ?? "", note: tx.originalDescription ?? tx.note, type: tx.type),
                  !text.isEmpty, prediction.category != .other else { continue }
            tx.category = prediction.category
            tx.touch()
            changed += 1
        }
        if changed > 0 { try context.save() }
        return changed
    }
}
