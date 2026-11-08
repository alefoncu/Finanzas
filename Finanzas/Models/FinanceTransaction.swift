import Foundation
import SwiftData

@Model
final class FinanceTransaction {
    var id: UUID = UUID()
    /// Always the positive magnitude; the direction lives in `typeRawValue`.
    var amount: Double = 0
    var date: Date = Date()
    /// Explicit budget month; nil uses the payroll allocation rule.
    var allocationMonth: Date? = nil
    var note: String = ""
    var categoryRawValue: String = FinanceCategory.other.rawValue
    /// Explicit user confirmation, kept locally so personal corrections beat generic guesses.
    var categoryWasConfirmed: Bool = false
    var typeRawValue: String = TransactionType.expense.rawValue
    var originalDescription: String?
    var merchantName: String?
    var importFingerprint: String?
    var sourceRawValue: String = TransactionSource.manual.rawValue
    /// Only the last digits of an account are kept (see `AccountMask`).
    var accountIdentifier: String?
    /// Bank the movement comes from (e.g. "BBVA", "Revolut"); used to pair transfers between own accounts.
    var bankName: String?
    /// Money moved between the user's own accounts: neither income nor expense.
    var isInternalTransfer: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    /// Free labels ("vacaciones 2026"), stored comma-separated and normalised (see `TagList`).
    var tagsRawValue: String = ""
    /// Extra category parts of a split movement, JSON (see `TransactionSplit`). Empty when not split.
    var splitsJSON: String = ""
    /// Amount in the foreign currency the movement was made in; 0 when it was made in the base currency.
    var originalAmount: Double = 0
    var originalCurrencyCode: String = ""
    /// Base-currency units per 1 unit of `originalCurrencyCode` used to compute `amount`; 0 when not applicable.
    var fxRateToBase: Double = 0

    init(
        amount: Double,
        date: Date = Date(),
        note: String = "",
        category: FinanceCategory,
        type: TransactionType,
        originalDescription: String? = nil,
        merchantName: String? = nil,
        importFingerprint: String? = nil,
        source: TransactionSource = .manual,
        accountIdentifier: String? = nil,
        bankName: String? = nil,
        isInternalTransfer: Bool = false
    ) {
        self.id = UUID()
        self.amount = abs(amount)
        self.date = date
        self.note = note
        self.categoryRawValue = category.rawValue
        self.typeRawValue = type.rawValue
        self.originalDescription = originalDescription
        self.merchantName = merchantName
        self.importFingerprint = importFingerprint
        self.sourceRawValue = source.rawValue
        self.accountIdentifier = accountIdentifier
        self.bankName = bankName
        self.isInternalTransfer = isInternalTransfer
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    var category: FinanceCategory {
        get { FinanceCategory(rawValue: categoryRawValue) ?? .other }
        set { categoryRawValue = newValue.rawValue }
    }

    var type: TransactionType {
        get { TransactionType(rawValue: typeRawValue) ?? .expense }
        set { typeRawValue = newValue.rawValue }
    }

    var source: TransactionSource {
        get { TransactionSource(rawValue: sourceRawValue) ?? .manual }
        set { sourceRawValue = newValue.rawValue }
    }

    /// Whether it counts as real income / expense. Transfers between own accounts do not.
    var countsInFlow: Bool { !isInternalTransfer }

    func accountingDate(calendar: Calendar = .current) -> Date {
        // Most movements use their booking date. Do not load and concatenate their
        // descriptions on every analytics pass just to discard them in IncomeAllocation.
        guard type == .income, !isInternalTransfer else { return date }
        if let allocationMonth { return calendar.startOfMonth(for: allocationMonth) }
        guard category == .salary, calendar.component(.day, from: date) >= 25 else { return date }
        return IncomeAllocation.date(booked: date, type: type, category: category, isTransfer: isInternalTransfer,
                              description: [originalDescription, merchantName, note].compactMap { $0 }.joined(separator: " "),
                              override: allocationMonth, calendar: calendar)
    }

    var hasAllocatedMonth: Bool { !Calendar.current.isDate(date, inSameMonthAs: accountingDate()) }


    /// Positive for income, negative for expenses.
    var signedAmount: Double { type == .income ? amount : -amount }

    /// Money back from a purchase: income filed under a spending category (e.g. a Zara return as Clothing).
    /// It lowers that category's spending instead of counting as income.
    var isRefund: Bool { type == .income && countsInFlow && FinanceCategory.refundCategories.contains(category) }

    /// What the movement adds to the period's income (refunds and own transfers add nothing).
    var incomeAmount: Double { type == .income && countsInFlow && !isRefund ? amount : 0 }

    /// What the movement adds to the period's spending: purchases add, refunds subtract.
    var expenseAmount: Double {
        guard countsInFlow else { return 0 }
        if type == .expense { return amount }
        return isRefund ? -amount : 0
    }

    /// Spending per category with the same sign convention as `expenseAmount` (refund parts are negative).
    var expenseParts: [CategoryPart] {
        guard countsInFlow else { return [] }
        if type == .expense { return categoryParts }
        guard isRefund else { return [] }
        return categoryParts.map { CategoryPart(category: $0.category, amount: -$0.amount) }
    }

    var tags: [String] {
        get { TagList.parse(tagsRawValue) }
        set { tagsRawValue = TagList.join(newValue) }
    }

    /// Additional category parts (the main `category` keeps whatever the splits do not cover).
    var splits: [TransactionSplit] {
        get { TransactionSplit.decode(splitsJSON) }
        set { splitsJSON = TransactionSplit.encode(newValue) }
    }

    var isSplit: Bool { !effectiveSplits.isEmpty }

    var hasForeignCurrency: Bool { !originalCurrencyCode.isEmpty && originalAmount != 0 }

    /// The splits that really apply: they must be positive and leave something for the main category.
    var effectiveSplits: [TransactionSplit] {
        TransactionSplit.validated(splits, total: amount)
    }

    /// How the amount is distributed over categories (one part unless the movement is split).
    var categoryParts: [CategoryPart] {
        TransactionSplit.parts(main: category, total: amount, splits: splits)
    }

    var displayTitle: String {
        if let merchantName, !merchantName.isEmpty { return merchantName }
        if !note.isEmpty { return note }
        return category.displayName
    }

    func touch() { updatedAt = Date() }
}

enum AccountMask {
    /// Reduces an IBAN / account number to its last four characters.
    static func lastDigits(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let cleaned = raw.filter { $0.isLetter || $0.isNumber }
        guard cleaned.count >= 4 else { return nil }
        return String(cleaned.suffix(4))
    }

    static func display(_ lastDigits: String?) -> String? {
        lastDigits.map { "•••• \($0)" }
    }
}
