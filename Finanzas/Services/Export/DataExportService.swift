import Foundation
import SwiftData

/// Plain, versioned JSON so the user always owns their data. Dates are ISO-8601.
struct ExportBundle: Codable {
    struct Txn: Codable {
        var id: UUID; var amount: Double; var date: Date; var note: String; var category: String; var type: String
        var originalDescription: String?; var merchantName: String?; var source: String
        var accountLastDigits: String?; var bankName: String?; var isInternalTransfer: Bool
        // Added in version 2 (absent in older backups).
        var importFingerprint: String? = nil
        var tags: String? = nil
        var splits: String? = nil
        var originalAmount: Double? = nil
        var originalCurrencyCode: String? = nil
        var fxRateToBase: Double? = nil
        var createdAt: Date? = nil
        var allocationMonth: Date? = nil
        var accountingDate: Date? = nil
        var categoryWasConfirmed: Bool? = nil
    }
    struct BudgetDTO: Codable { var category: String; var monthlyLimit: Double; var month: Date; var carriesOver: Bool? }
    struct LoanDTO: Codable {
        var id: UUID; var name: String; var lender: String; var originalPrincipal: Double; var currentBalance: Double
        var annualInterestRate: Double; var monthlyPayment: Double; var startDate: Date; var termMonths: Int; var nextPaymentDate: Date
        var isRevolving: Bool? = nil
        var contractualMaturity: Date? = nil
        var annualPercentageRate: Double? = nil
        var nextInterestReview: Date? = nil
        var startDateConfirmed: Bool? = nil
        var nextPaymentConfirmed: Bool? = nil
        var originalPrincipalKnown: Bool? = nil
        var notes: String? = nil
    }
    struct LoanPaymentDTO: Codable {
        var loanID: UUID; var date: Date; var amount: Double; var principalAmount: Double; var interestAmount: Double
        var isExtraPayment: Bool; var balanceAfter: Double
    }
    struct PositionDTO: Codable {
        var id: UUID; var symbol: String; var name: String; var assetType: String; var quantity: Double
        var averagePurchasePrice: Double; var currentPrice: Double; var currencyCode: String
        var averageFXRateToEUR: Double; var currentFXRateToEUR: Double; var lastPriceUpdate: Date
        var isIncompleteHistory: Bool? = nil
    }
    struct InvestmentTxnDTO: Codable {
        var positionID: UUID?; var symbol: String; var date: Date; var type: String; var quantity: Double
        var price: Double; var currencyCode: String; var fxRateToEUR: Double; var fees: Double; var notes: String
        var importFingerprint: String? = nil
        var originalType: String? = nil
        var hasKnownAmount: Bool? = nil
    }
    struct RuleDTO: Codable {
        var merchantPattern: String; var category: String
        var matchMode: String? = nil
        var minAmount: Double? = nil
        var maxAmount: Double? = nil
        var accountDigits: String? = nil
        var bankName: String? = nil
        var isEnabled: Bool? = nil
    }
    struct RecurringDTO: Codable { var id: UUID; var merchantKey: String; var name: String; var amount: Double; var category: String; var dayOfMonth: Int; var intervalMonths: Int? = nil; var monthOfYear: Int? = nil }
    struct GoalDTO: Codable {
        var id: UUID; var name: String; var targetAmount: Double; var targetDate: Date?
        var symbolName: String; var startingAmount: Double; var isArchived: Bool
    }
    struct GoalContributionDTO: Codable { var id: UUID; var goalID: UUID; var amount: Double; var date: Date; var note: String }
    struct PriceDTO: Codable { var symbol: String; var date: Date; var price: Double; var fxRateToEUR: Double }
    struct PlanningDTO: Codable { var id: UUID; var kind: String; var key: String; var payload: Data; var updatedAt: Date }
    struct PreferencesDTO: Codable {
        var currencyCode: String; var appearance: String; var language: String
        var openingBalance: Double; var monthlySavingsTarget: Double; var ownAccountHolderNames: String
    }

    /// Version 2 added tags, splits, foreign currency, goals, recurring payments, prices and preferences.
    /// Version 3 preserves the explicit budget month and exports its effective date.
    /// Version 4 includes local planning documents.
    /// Version 5 adds financial-independence scenarios to the planning document types.
    static let currentVersion = 5

    var version = ExportBundle.currentVersion
    var appVersion: String? = nil
    var exportedAt = Date()
    var transactions: [Txn] = []
    var budgets: [BudgetDTO] = []
    var loans: [LoanDTO] = []
    var loanPayments: [LoanPaymentDTO] = []
    var positions: [PositionDTO] = []
    var investmentTransactions: [InvestmentTxnDTO] = []
    var rules: [RuleDTO] = []
    var recurringPayments: [RecurringDTO] = []
    var goals: [GoalDTO] = []
    var goalContributions: [GoalContributionDTO] = []
    var priceEntries: [PriceDTO] = []
    var preferences: PreferencesDTO? = nil
    var planning: [PlanningDTO] = []

    init() {}

    /// Tolerant decoding: a section missing from an older backup is simply empty.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        appVersion = try c.decodeIfPresent(String.self, forKey: .appVersion)
        exportedAt = try c.decodeIfPresent(Date.self, forKey: .exportedAt) ?? Date()
        transactions = try c.decodeIfPresent([Txn].self, forKey: .transactions) ?? []
        budgets = try c.decodeIfPresent([BudgetDTO].self, forKey: .budgets) ?? []
        loans = try c.decodeIfPresent([LoanDTO].self, forKey: .loans) ?? []
        loanPayments = try c.decodeIfPresent([LoanPaymentDTO].self, forKey: .loanPayments) ?? []
        positions = try c.decodeIfPresent([PositionDTO].self, forKey: .positions) ?? []
        investmentTransactions = try c.decodeIfPresent([InvestmentTxnDTO].self, forKey: .investmentTransactions) ?? []
        rules = try c.decodeIfPresent([RuleDTO].self, forKey: .rules) ?? []
        recurringPayments = try c.decodeIfPresent([RecurringDTO].self, forKey: .recurringPayments) ?? []
        goals = try c.decodeIfPresent([GoalDTO].self, forKey: .goals) ?? []
        goalContributions = try c.decodeIfPresent([GoalContributionDTO].self, forKey: .goalContributions) ?? []
        priceEntries = try c.decodeIfPresent([PriceDTO].self, forKey: .priceEntries) ?? []
        preferences = try c.decodeIfPresent(PreferencesDTO.self, forKey: .preferences)
        planning = try c.decodeIfPresent([PlanningDTO].self, forKey: .planning) ?? []
    }

    private enum Keys: String, CodingKey {
        case version, appVersion, exportedAt, transactions, budgets, loans, loanPayments, positions
        case investmentTransactions, rules, recurringPayments, goals, goalContributions, priceEntries, preferences, planning
    }
}

/// Preferences and categorisation rules only (no financial records).
struct SettingsBundle: Codable {
    var version = 1
    var currencyCode: String
    var appearance: String
    var language: String
    var openingBalance: Double
    var monthlySavingsTarget: Double
    var ownAccountHolderNames: String
    var rules: [ExportBundle.RuleDTO]
}

enum DataExportService {
    static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }
    static var decoder: JSONDecoder {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d
    }

    static func exportAll(from context: ModelContext, defaults: UserDefaults = .standard) throws -> Data {
        try encoder.encode(try makeBundle(from: context, defaults: defaults))
    }

    /// Branded Excel workbook (dashboard + data sheets) with every record.
    static func exportExcel(from context: ModelContext, defaults: UserDefaults = .standard) throws -> Data {
        let currency = defaults.string(forKey: AppPreferences.currencyKey) ?? AppPreferences.defaultCurrency
        return ExcelReportBuilder.build(try makeBundle(from: context, defaults: defaults), currencyCode: currency)
    }

    static func makeBundle(from context: ModelContext, defaults: UserDefaults = .standard) throws -> ExportBundle {
        var bundle = ExportBundle()
        bundle.transactions = try context.fetch(FetchDescriptor<FinanceTransaction>(sortBy: [SortDescriptor(\.date)])).map {
            .init(id: $0.id, amount: $0.amount, date: $0.date, note: $0.note, category: $0.categoryRawValue, type: $0.typeRawValue,
                  originalDescription: $0.originalDescription, merchantName: $0.merchantName, source: $0.sourceRawValue,
                  accountLastDigits: $0.accountIdentifier, bankName: $0.bankName, isInternalTransfer: $0.isInternalTransfer,
                  importFingerprint: $0.importFingerprint, tags: $0.tagsRawValue.isEmpty ? nil : $0.tagsRawValue,
                  splits: $0.splitsJSON.isEmpty ? nil : $0.splitsJSON,
                  originalAmount: $0.hasForeignCurrency ? $0.originalAmount : nil,
                  originalCurrencyCode: $0.hasForeignCurrency ? $0.originalCurrencyCode : nil,
                  fxRateToBase: $0.hasForeignCurrency ? $0.fxRateToBase : nil, createdAt: $0.createdAt, allocationMonth: $0.allocationMonth, accountingDate: $0.accountingDate(), categoryWasConfirmed: $0.categoryWasConfirmed)
        }
        bundle.budgets = try context.fetch(FetchDescriptor<Budget>()).map { .init(category: $0.categoryRawValue, monthlyLimit: $0.monthlyLimit, month: $0.month, carriesOver: $0.carriesOver ? true : nil) }
        bundle.loans = try context.fetch(FetchDescriptor<Loan>()).map {
            .init(id: $0.id, name: $0.name, lender: $0.lender, originalPrincipal: $0.originalPrincipal, currentBalance: $0.currentBalance,
                  annualInterestRate: $0.annualInterestRate, monthlyPayment: $0.monthlyPayment, startDate: $0.startDate,
                  termMonths: $0.termMonths, nextPaymentDate: $0.nextPaymentDate,
                  isRevolving: $0.isRevolving, contractualMaturity: $0.contractualMaturity,
                  annualPercentageRate: $0.annualPercentageRate, nextInterestReview: $0.nextInterestReview,
                  startDateConfirmed: $0.startDateConfirmed, nextPaymentConfirmed: $0.nextPaymentConfirmed,
                  originalPrincipalKnown: $0.originalPrincipalKnown, notes: $0.notes)
        }
        bundle.loanPayments = try context.fetch(FetchDescriptor<LoanPayment>()).map {
            .init(loanID: $0.loanID, date: $0.date, amount: $0.amount, principalAmount: $0.principalAmount,
                  interestAmount: $0.interestAmount, isExtraPayment: $0.isExtraPayment, balanceAfter: $0.balanceAfter)
        }
        bundle.positions = try context.fetch(FetchDescriptor<InvestmentPosition>()).map {
            .init(id: $0.id, symbol: $0.symbol, name: $0.name, assetType: $0.assetTypeRawValue, quantity: $0.quantity,
                  averagePurchasePrice: $0.averagePurchasePrice, currentPrice: $0.currentPrice, currencyCode: $0.currencyCode,
                  averageFXRateToEUR: $0.averageFXRateToEUR, currentFXRateToEUR: $0.currentFXRateToEUR, lastPriceUpdate: $0.lastPriceUpdate, isIncompleteHistory: $0.isIncompleteHistory)
        }
        bundle.investmentTransactions = try context.fetch(FetchDescriptor<InvestmentTransaction>()).map {
            .init(positionID: $0.positionID, symbol: $0.symbol, date: $0.date, type: $0.transactionTypeRawValue, quantity: $0.quantity,
                  price: $0.price, currencyCode: $0.currencyCode, fxRateToEUR: $0.fxRateToEUR, fees: $0.fees, notes: $0.notes, importFingerprint: $0.importFingerprint, originalType: $0.originalTypeRawValue, hasKnownAmount: $0.hasKnownAmount)
        }
        bundle.rules = try context.fetch(FetchDescriptor<MerchantCategoryRule>()).map(ruleDTO)
        bundle.recurringPayments = try context.fetch(FetchDescriptor<RecurringPayment>()).map {
            .init(id: $0.id, merchantKey: $0.merchantKey, name: $0.name, amount: $0.amount, category: $0.categoryRawValue, dayOfMonth: $0.dayOfMonth, intervalMonths: $0.frequencyMonths, monthOfYear: $0.monthOfYear)
        }
        bundle.goals = try context.fetch(FetchDescriptor<SavingsGoal>()).map {
            .init(id: $0.id, name: $0.name, targetAmount: $0.targetAmount, targetDate: $0.targetDate, symbolName: $0.symbolName,
                  startingAmount: $0.startingAmount, isArchived: $0.isArchived)
        }
        bundle.goalContributions = try context.fetch(FetchDescriptor<GoalContribution>()).map {
            .init(id: $0.id, goalID: $0.goalID, amount: $0.amount, date: $0.date, note: $0.note)
        }
        bundle.priceEntries = try context.fetch(FetchDescriptor<PriceEntry>()).map {
            .init(symbol: $0.symbol, date: $0.date, price: $0.price, fxRateToEUR: $0.fxRateToEUR)
        }
        bundle.planning = try context.fetch(FetchDescriptor<PlanningRecord>()).map {
            .init(id: $0.id, kind: $0.kind, key: $0.key, payload: $0.payload, updatedAt: $0.updatedAt)
        }
        bundle.appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        bundle.preferences = currentPreferences(defaults: defaults)
        return bundle
    }

    static func ruleDTO(_ rule: MerchantCategoryRule) -> ExportBundle.RuleDTO {
        .init(merchantPattern: rule.merchantPattern, category: rule.categoryRawValue, matchMode: rule.matchModeRawValue,
              minAmount: rule.minAmount, maxAmount: rule.maxAmount, accountDigits: rule.accountDigits,
              bankName: rule.bankName, isEnabled: rule.isEnabled)
    }

    static func currentPreferences(defaults: UserDefaults) -> ExportBundle.PreferencesDTO {
        .init(
            currencyCode: defaults.string(forKey: AppPreferences.currencyKey) ?? AppPreferences.defaultCurrency,
            appearance: defaults.string(forKey: AppPreferences.appearanceKey) ?? AppAppearance.system.rawValue,
            language: defaults.string(forKey: AppPreferences.languageKey) ?? AppLanguage.system.rawValue,
            openingBalance: defaults.double(forKey: AppPreferences.openingBalanceKey),
            monthlySavingsTarget: defaults.double(forKey: AppPreferences.savingsTargetKey),
            ownAccountHolderNames: defaults.string(forKey: OwnAccountsConfig.ownNamesKey) ?? ""
        )
    }

    static func exportSettings(from context: ModelContext, defaults: UserDefaults = .standard) throws -> Data {
        let rules = try context.fetch(FetchDescriptor<MerchantCategoryRule>()).map(ruleDTO)
        let bundle = SettingsBundle(
            currencyCode: defaults.string(forKey: AppPreferences.currencyKey) ?? AppPreferences.defaultCurrency,
            appearance: defaults.string(forKey: AppPreferences.appearanceKey) ?? AppAppearance.system.rawValue,
            language: defaults.string(forKey: AppPreferences.languageKey) ?? AppLanguage.system.rawValue,
            openingBalance: defaults.double(forKey: AppPreferences.openingBalanceKey),
            monthlySavingsTarget: defaults.double(forKey: AppPreferences.savingsTargetKey),
            ownAccountHolderNames: defaults.string(forKey: OwnAccountsConfig.ownNamesKey) ?? "",
            rules: rules
        )
        return try encoder.encode(bundle)
    }

    /// Returns how many categorisation rules were added.
    @discardableResult
    static func importSettings(_ data: Data, into context: ModelContext, defaults: UserDefaults = .standard) throws -> Int {
        let bundle = try decoder.decode(SettingsBundle.self, from: data)
        guard AppPreferences.supportedCurrencies.contains(bundle.currencyCode) || bundle.currencyCode.count == 3 else { throw CocoaError(.fileReadCorruptFile) }
        defaults.set(bundle.currencyCode, forKey: AppPreferences.currencyKey)
        defaults.set(AppAppearance(rawValue: bundle.appearance)?.rawValue ?? "system", forKey: AppPreferences.appearanceKey)
        defaults.set(AppLanguage(rawValue: bundle.language)?.rawValue ?? "system", forKey: AppPreferences.languageKey)
        defaults.set(bundle.openingBalance, forKey: AppPreferences.openingBalanceKey)
        defaults.set(bundle.monthlySavingsTarget, forKey: AppPreferences.savingsTargetKey)
        defaults.set(bundle.ownAccountHolderNames, forKey: OwnAccountsConfig.ownNamesKey)

        var existing = Set(try context.fetch(FetchDescriptor<MerchantCategoryRule>()).map(ruleKey))
        var added = 0
        for dto in bundle.rules {
            guard let rule = makeRule(dto), existing.insert(ruleKey(rule)).inserted else { continue }
            context.insert(rule)
            added += 1
        }
        try context.save()
        return added
    }

    static func makeRule(_ dto: ExportBundle.RuleDTO) -> MerchantCategoryRule? {
        guard let category = FinanceCategory(rawValue: dto.category) else { return nil }
        let rule = MerchantCategoryRule(merchantPattern: dto.merchantPattern, category: category)
        rule.matchModeRawValue = RuleMatchMode(rawValue: dto.matchMode ?? "")?.rawValue ?? RuleMatchMode.contains.rawValue
        rule.minAmount = max(0, dto.minAmount ?? 0)
        rule.maxAmount = max(0, dto.maxAmount ?? 0)
        rule.accountDigits = dto.accountDigits ?? ""
        rule.bankName = dto.bankName ?? ""
        rule.isEnabled = dto.isEnabled ?? true
        let hasCondition = !rule.merchantPattern.isEmpty || rule.minAmount > 0 || rule.maxAmount > 0 || !rule.accountDigits.isEmpty || !rule.bankName.isEmpty
        return hasCondition ? rule : nil
    }

    static func ruleKey(_ rule: MerchantCategoryRule) -> String {
        [rule.merchantPattern, rule.matchModeRawValue, String(rule.minAmount), String(rule.maxAmount), rule.accountDigits, rule.bankName].joined(separator: "|")
    }

    /// Permanently removes every record. Preferences are kept.
    static func deleteAllData(in context: ModelContext, defaults: UserDefaults = .standard) throws {
        try context.delete(model: FinanceTransaction.self)
        try context.delete(model: Budget.self)
        try context.delete(model: Loan.self)
        try context.delete(model: LoanPayment.self)
        try context.delete(model: InvestmentPosition.self)
        try context.delete(model: InvestmentTransaction.self)
        try context.delete(model: PriceEntry.self)
        try context.delete(model: MerchantCategoryRule.self)
        try context.delete(model: RecurringPayment.self)
        try context.delete(model: SavingsGoal.self)
        try context.delete(model: GoalContribution.self)
        try context.delete(model: PlanningRecord.self)
        try context.save()
        MappingProfileStore.clear(defaults: defaults)
    }
}
