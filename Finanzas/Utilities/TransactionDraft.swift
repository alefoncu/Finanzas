import Foundation

/// Editable state of the add / edit transaction form, with validation kept out of the view.
struct TransactionDraft: Equatable {
    var type: TransactionType = .expense
    var amountText = ""
    var category: FinanceCategory = .supermarket
    var date = Date()
    var allocationMonth: Date? = nil
    var merchant = ""
    var note = ""
    var isInternalTransfer = false
    /// Currency the amount is typed in. Anything other than the base currency needs an exchange rate.
    var currencyCode = AppPreferences.currencyCode
    var fxRateText = ""
    /// Comma separated labels as typed by the user.
    var tagsText = ""
    /// Extra category parts; the main category keeps the remainder (amounts in the base currency).
    var splits: [SplitDraft] = []
    /// True once the user picked a category themselves (or is editing an existing one): never overridden by suggestions.
    var categoryIsManual = false
    /// Why the current category was suggested, shown under the picker.
    var suggestionReason: String?

    struct SplitDraft: Equatable, Identifiable {
        var id = UUID()
        var category: FinanceCategory = .other
        var amountText = ""
        var amount: Double? { AmountParser.parse(amountText).map(abs) }
    }

    init() {}

    init(_ transaction: FinanceTransaction) {
        type = transaction.type
        if transaction.hasForeignCurrency {
            amountText = CurrencyFormatter.editable(transaction.originalAmount, maxFractionDigits: 2)
            currencyCode = transaction.originalCurrencyCode
            fxRateText = CurrencyFormatter.editable(transaction.fxRateToBase, maxFractionDigits: 6)
        } else {
            amountText = transaction.amount.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(AppPreferences.locale))
        }
        tagsText = transaction.tags.joined(separator: ", ")
        splits = transaction.effectiveSplits.map { SplitDraft(category: $0.category, amountText: CurrencyFormatter.editable($0.amount, maxFractionDigits: 2)) }
        category = transaction.category
        date = transaction.date
        allocationMonth = transaction.allocationMonth
        merchant = transaction.merchantName ?? ""
        note = transaction.note
        isInternalTransfer = transaction.isInternalTransfer
        categoryIsManual = true
    }

    var accountingDate: Date {
        IncomeAllocation.date(booked: date, type: type, category: category, isTransfer: isInternalTransfer,
                              description: merchant + " " + note, override: allocationMonth)
    }

    var baseCurrency: String { AppPreferences.currencyCode }
    var isForeign: Bool { currencyCode.uppercased() != baseCurrency.uppercased() }

    /// What was typed, in the chosen currency.
    var enteredAmount: Double? {
        guard let value = AmountParser.parse(amountText), value != 0 else { return nil }
        return abs(value)
    }

    var parsedRate: Double? {
        guard isForeign else { return 1 }
        guard let value = AmountParser.parse(fxRateText), value > 0 else { return nil }
        return value
    }

    /// The amount in the base currency (converted with the rate for foreign movements).
    var parsedAmount: Double? {
        guard let entered = enteredAmount, let rate = parsedRate else { return nil }
        let converted = isForeign ? ExchangeRates.convert(entered, rate: rate) : entered
        return converted.isFinite && converted > 0 ? converted : nil
    }

    var parsedTags: [String] { TagList.parse(tagsText) }

    var parsedSplits: [TransactionSplit] {
        splits.compactMap { draft in draft.amount.map { TransactionSplit(category: draft.category, amount: $0) } }
    }

    /// Message when the splits cannot be applied (they must leave something for the main category).
    var splitProblem: String? {
        guard !splits.isEmpty, let total = parsedAmount else { return nil }
        let typed = parsedSplits
        if typed.count != splits.count { return loc("Enter an amount for every part.") }
        if TransactionSplit.validated(typed, total: total).isEmpty { return loc("The parts must add up to less than the total.") }
        return nil
    }

    var splitRemainder: Double? {
        guard let total = parsedAmount else { return nil }
        return total - parsedSplits.reduce(0) { $0 + $1.amount }
    }

    var isValid: Bool { parsedAmount != nil && splitProblem == nil }

    /// The user's explicit choice always wins over any suggestion.
    mutating func choose(_ newCategory: FinanceCategory) {
        category = newCategory
        categoryIsManual = true
        suggestionReason = nil
    }

    /// Fills the category from what was typed, unless the user already chose one.
    mutating func applySuggestion(from advisor: CategoryAdvisor) {
        guard !categoryIsManual else { return }
        if let prediction = advisor.suggest(merchant: merchant, note: note, type: type) {
            category = prediction.category
            suggestionReason = prediction.reason
        } else {
            suggestionReason = nil
        }
    }

    /// Keeps the category valid when switching between expense and income.
    mutating func setType(_ newType: TransactionType) {
        if newType != type { splits = [] }
        type = newType
        if !FinanceCategory.categories(for: newType).contains(category) {
            category = FinanceCategory.categories(for: newType).first ?? .other
            categoryIsManual = false
            suggestionReason = nil
        }
    }

    func makeTransaction() -> FinanceTransaction? {
        guard let amount = parsedAmount else { return nil }
        let trimmedMerchant = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        let transaction = FinanceTransaction(
            amount: amount, date: date, note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            category: category, type: type,
            merchantName: trimmedMerchant.isEmpty ? nil : trimmedMerchant,
            isInternalTransfer: isInternalTransfer
        )
        applyExtras(to: transaction, amount: amount)
        return transaction
    }

    private func applyExtras(to transaction: FinanceTransaction, amount: Double) {
        transaction.allocationMonth = allocationMonth
        transaction.tags = parsedTags
        transaction.splits = TransactionSplit.validated(parsedSplits, total: amount)
        if isForeign, let entered = enteredAmount, let rate = parsedRate {
            transaction.originalAmount = entered
            transaction.originalCurrencyCode = currencyCode.uppercased()
            transaction.fxRateToBase = rate
            ExchangeRates.remember(rate, for: currencyCode)
        } else {
            transaction.originalAmount = 0
            transaction.originalCurrencyCode = ""
            transaction.fxRateToBase = 0
        }
    }

    func apply(to transaction: FinanceTransaction) {
        guard let amount = parsedAmount else { return }
        let trimmedMerchant = merchant.trimmingCharacters(in: .whitespacesAndNewlines)
        transaction.amount = amount
        transaction.type = type
        if transaction.category != category { transaction.categoryWasConfirmed = true }
        transaction.category = category
        transaction.date = date
        transaction.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        transaction.isInternalTransfer = isInternalTransfer
        transaction.merchantName = trimmedMerchant.isEmpty ? nil : trimmedMerchant
        applyExtras(to: transaction, amount: amount)
        transaction.touch()
    }
}
