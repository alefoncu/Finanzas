import Foundation

/// A movement parsed from a statement, waiting for review. Positive amount = income.
struct ImportedTransaction: Identifiable, Equatable {
    let id: UUID
    var date: Date
    var allocationMonth: Date? = nil
    var categoryWasConfirmed = false
    var valueDate: Date?
    let originalDescription: String
    var merchantName: String
    var amount: Double
    var balance: Double?
    var currencyCode: String?
    var category: FinanceCategory
    var confidence: Double
    var accountIdentifier: String?
    let fingerprint: String
    var isDuplicate: Bool
    var shouldImport: Bool
    var needsReview: Bool
    /// Why the category was chosen (shown to the user).
    var categoryReason: String?
    /// Bank the statement comes from ("BBVA", "Revolut"…).
    var bankName: String?
    /// Movement between the user's own accounts: excluded from income and expenses.
    var isInternalTransfer = false
    var transferReason: String?
    /// An already-stored movement of another bank that this one pairs with.
    var pairedExistingID: UUID?
    var transferConfidence = 0.0
    var categorySource: CategoryPrediction.Source = .fallback
    /// Set when the statement amount is in another currency than the base one: the amount as the bank shows it.
    var originalAmount: Double?
    var originalCurrencyCode: String?
    /// Base units per 1 unit of `originalCurrencyCode`; nil until the user provides one.
    var fxRate: Double?

    init(
        id: UUID = UUID(), date: Date, valueDate: Date? = nil, originalDescription: String, merchantName: String,
        amount: Double, balance: Double? = nil, currencyCode: String? = nil, category: FinanceCategory,
        confidence: Double, accountIdentifier: String? = nil, fingerprint: String, isDuplicate: Bool = false,
        shouldImport: Bool = true, needsReview: Bool = false, categoryReason: String? = nil,
        bankName: String? = nil, categorySource: CategoryPrediction.Source = .fallback
    ) {
        self.id = id; self.date = date; self.valueDate = valueDate; self.originalDescription = originalDescription
        self.merchantName = merchantName; self.amount = amount; self.balance = balance; self.currencyCode = currencyCode
        self.category = category; self.confidence = confidence; self.accountIdentifier = accountIdentifier
        self.fingerprint = fingerprint; self.isDuplicate = isDuplicate; self.shouldImport = shouldImport
        self.needsReview = needsReview; self.categoryReason = categoryReason
        self.bankName = bankName; self.categorySource = categorySource
    }

    var type: TransactionType { amount >= 0 ? .income : .expense }

    func accountingDate(calendar: Calendar = .current) -> Date {
        IncomeAllocation.date(booked: date, type: type, category: category, isTransfer: isInternalTransfer,
                              description: originalDescription + " " + merchantName, override: allocationMonth, calendar: calendar)
    }

    var isForeignCurrency: Bool { originalCurrencyCode != nil }
    /// A foreign-currency movement still counted at face value because no exchange rate is known yet.
    var needsFXRate: Bool { isForeignCurrency && fxRate == nil }
}
