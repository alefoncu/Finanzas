import Foundation

/// What a bulk edit did, so the screen can say it plainly ("12 updated · 2 skipped").
struct BulkEditResult: Equatable {
    var changed = 0
    var skipped = 0
}

/// Changes applied to several movements at once. Pure: it only edits the models it is given
/// (the caller saves), so every rule here is testable.
enum TransactionBulkEdit {
    /// Expenses take spending categories; income takes income categories or a refund of a spending one.
    static func accepts(_ category: FinanceCategory, _ tx: FinanceTransaction) -> Bool {
        FinanceCategory.selectableCategories(for: tx.type).contains(category)
    }

    /// Sets the category of every movement that can take it. Split movements are skipped (their parts are
    /// edited one by one) and so are movements of the wrong kind, such as a salary category on an expense.
    static func setCategory(_ category: FinanceCategory, on transactions: [FinanceTransaction]) -> BulkEditResult {
        var result = BulkEditResult()
        for tx in transactions {
            guard !tx.isSplit, accepts(category, tx) else { result.skipped += 1; continue }
            if tx.category != category {
                tx.category = category
                tx.categoryWasConfirmed = true
                tx.touch()
                result.changed += 1
            } else {
                result.skipped += 1
            }
        }
        return result
    }

    /// Adds a tag to every movement that does not have it yet.
    @discardableResult
    static func addTag(_ tag: String, to transactions: [FinanceTransaction]) -> BulkEditResult {
        let normalized = TagList.normalize(tag)
        var result = BulkEditResult()
        guard !normalized.isEmpty else { result.skipped = transactions.count; return result }
        for tx in transactions {
            guard !tx.tags.contains(normalized) else { result.skipped += 1; continue }
            tx.tags = tx.tags + [normalized]
            tx.touch()
            result.changed += 1
        }
        return result
    }

    /// Removes a tag from every movement that has it.
    @discardableResult
    static func removeTag(_ tag: String, from transactions: [FinanceTransaction]) -> BulkEditResult {
        let normalized = TagList.normalize(tag)
        var result = BulkEditResult()
        for tx in transactions {
            guard tx.tags.contains(normalized) else { result.skipped += 1; continue }
            tx.tags = tx.tags.filter { $0 != normalized }
            tx.touch()
            result.changed += 1
        }
        return result
    }

    /// Tags present on at least one of the movements, most used first.
    static func tags(in transactions: [FinanceTransaction]) -> [String] {
        var counts: [String: Int] = [:]
        for tx in transactions { for tag in tx.tags { counts[tag, default: 0] += 1 } }
        return counts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.map(\.key)
    }
}
