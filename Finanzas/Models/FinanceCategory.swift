import Foundation

enum TransactionType: String, Codable, CaseIterable, Identifiable {
    case expense, income
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .expense: return loc("Expense")
        case .income: return loc("Income")
        }
    }
}

enum TransactionSource: String, Codable, CaseIterable, Identifiable {
    case manual, bankImport
    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .manual: return loc("Manual")
        case .bankImport: return loc("Bank import")
        }
    }
}

/// Stored by raw value only; colours live in the Theme layer.
enum FinanceCategory: String, Codable, CaseIterable, Identifiable {
    case housing, supermarket, eatingOut, transport, health, subscriptions, clothing
    case leisure, travel, shopping, savings, salary, transfers, education, taxes
    case insurance, loans, other

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .housing: return loc("Housing")
        case .supermarket: return loc("Supermarket")
        case .eatingOut: return loc("Eating Out")
        case .transport: return loc("Transport")
        case .health: return loc("Health")
        case .subscriptions: return loc("Subscriptions")
        case .clothing: return loc("Clothing")
        case .leisure: return loc("Leisure")
        case .travel: return loc("Travel")
        case .shopping: return loc("Shopping")
        case .savings: return loc("Savings")
        case .salary: return loc("Salary")
        case .transfers: return loc("Transfers")
        case .education: return loc("Education")
        case .taxes: return loc("Taxes")
        case .insurance: return loc("Insurance")
        case .loans: return loc("Loans")
        case .other: return loc("Other")
        }
    }

    var symbolName: String {
        switch self {
        case .housing: return "house.fill"
        case .supermarket: return "cart.fill"
        case .eatingOut: return "fork.knife"
        case .transport: return "tram.fill"
        case .health: return "cross.case.fill"
        case .subscriptions: return "repeat"
        case .clothing: return "tshirt.fill"
        case .leisure: return "film.fill"
        case .travel: return "airplane"
        case .shopping: return "bag.fill"
        case .savings: return "banknote.fill"
        case .salary: return "briefcase.fill"
        case .transfers: return "arrow.left.arrow.right"
        case .education: return "graduationcap.fill"
        case .taxes: return "building.columns.fill"
        case .insurance: return "shield.fill"
        case .loans: return "creditcard.fill"
        case .other: return "ellipsis.circle.fill"
        }
    }

    /// Vivid category colours (0xRRGGBB), shared with exports; Theme adapts them for dark surfaces.
    var accentHex: UInt32 {
        switch self {
        case .housing: return 0x315BFF
        case .supermarket: return 0x86D92F
        case .eatingOut: return 0xFF704D
        case .transport: return 0x24CCEF
        case .health: return 0xFF55AA
        case .subscriptions: return 0x985BFF
        case .clothing: return 0xF05BE4
        case .leisure: return 0xFFD43B
        case .travel: return 0x00ADD8
        case .shopping: return 0xFFAC3D
        case .savings: return 0x13C985
        case .salary: return 0x32D85C
        case .transfers: return 0x7D95C9
        case .education: return 0x6558FF
        case .taxes: return 0xF3B31E
        case .insurance: return 0x3D9CFF
        case .loans: return 0xFF4564
        case .other: return 0x8594B5
        }
    }

    /// Categories a user can pick when entering an expense.
    static let expenseCategories: [FinanceCategory] = [
        .housing, .supermarket, .eatingOut, .transport, .health, .subscriptions, .clothing,
        .leisure, .travel, .shopping, .savings, .transfers, .education, .taxes, .insurance, .loans, .other
    ]

    static let incomeCategories: [FinanceCategory] = [.salary, .transfers, .savings, .other]

    /// Spending categories that money can come back to (a refund); income in them lowers spending.
    static let refundCategories: [FinanceCategory] = expenseCategories.filter { !incomeCategories.contains($0) }

    /// Default choices for a type (what a new movement starts with).
    static func categories(for type: TransactionType) -> [FinanceCategory] {
        type == .expense ? expenseCategories : incomeCategories
    }

    /// Everything a picker offers: income can also be a refund to a spending category.
    static func selectableCategories(for type: TransactionType) -> [FinanceCategory] {
        type == .expense ? expenseCategories : incomeCategories + refundCategories
    }

    /// Picker label; refund categories say so for income.
    func pickerName(for type: TransactionType) -> String {
        type == .income && Self.refundCategories.contains(self) ? loc("Refund · %@", displayName) : displayName
    }
}
