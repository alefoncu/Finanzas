import Foundation

/// One extra category part of a split movement. The main category keeps the rest of the amount.
struct TransactionSplit: Codable, Equatable, Hashable {
    var categoryRawValue: String
    var amount: Double

    var category: FinanceCategory { FinanceCategory(rawValue: categoryRawValue) ?? .other }

    init(category: FinanceCategory, amount: Double) {
        categoryRawValue = category.rawValue
        self.amount = amount
    }

    static func decode(_ json: String) -> [TransactionSplit] {
        guard !json.isEmpty, let data = json.data(using: .utf8) else { return [] }
        return (try? JSONDecoder().decode([TransactionSplit].self, from: data)) ?? []
    }

    static func encode(_ splits: [TransactionSplit]) -> String {
        guard !splits.isEmpty, let data = try? JSONEncoder().encode(splits) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    /// Keeps only positive parts, and none at all if they would leave nothing for the main category.
    static func validated(_ splits: [TransactionSplit], total: Double) -> [TransactionSplit] {
        let positive = splits.filter { $0.amount > 0.004 }
        let sum = positive.reduce(0) { $0 + $1.amount }
        guard !positive.isEmpty, sum < total - 0.004 else { return [] }
        return positive
    }

    /// Category parts adding up to `total`; parts of the same category are merged.
    static func parts(main: FinanceCategory, total: Double, splits: [TransactionSplit]) -> [CategoryPart] {
        let valid = validated(splits, total: total)
        guard !valid.isEmpty else { return [CategoryPart(category: main, amount: total)] }
        var order: [FinanceCategory] = [main]
        var sums: [FinanceCategory: Double] = [main: total - valid.reduce(0) { $0 + $1.amount }]
        for split in valid {
            if sums[split.category] == nil { order.append(split.category) }
            sums[split.category, default: 0] += split.amount
        }
        return order.map { CategoryPart(category: $0, amount: sums[$0] ?? 0) }
    }
}

struct CategoryPart: Equatable {
    let category: FinanceCategory
    let amount: Double
}

/// Tags are lowercase words (spaces allowed) separated by commas in storage.
enum TagList {
    static func normalize(_ tag: String) -> String {
        tag.trimmingCharacters(in: CharacterSet(charactersIn: "#, \n\t"))
            .folding(options: [.caseInsensitive], locale: Locale(identifier: "en_US"))
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    static func parse(_ raw: String) -> [String] {
        var seen = Set<String>()
        return raw.split(separator: ",").map { normalize(String($0)) }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    static func join(_ tags: [String]) -> String {
        var seen = Set<String>()
        return tags.map(normalize).filter { !$0.isEmpty && seen.insert($0).inserted }.joined(separator: ",")
    }
}
