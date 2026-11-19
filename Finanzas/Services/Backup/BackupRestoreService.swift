import Foundation
import SwiftData

enum BackupError: LocalizedError, Equatable {
    case unreadable
    case newerVersion(Int)
    case empty

    var errorDescription: String? {
        switch self {
        case .unreadable: return loc("That file is not a valid Finanzas backup.")
        case .newerVersion(let version): return loc("This backup was made by a newer version of Finanzas (format %d). Update the app to restore it.", version)
        case .empty: return loc("The backup contains no data.")
        }
    }
}

/// What a backup file contains, shown to the user before anything is changed.
struct BackupInfo: Equatable {
    var version: Int
    var appVersion: String?
    var exportedAt: Date
    var transactions: Int
    var budgets: Int
    var loans: Int
    var positions: Int
    var goals: Int
    var recurring: Int
    var rules: Int
    var hasPreferences: Bool
    var planning: Int

    var totalRecords: Int { transactions + budgets + loans + positions + goals + recurring + rules + planning }

    init(_ bundle: ExportBundle) {
        version = bundle.version
        appVersion = bundle.appVersion
        exportedAt = bundle.exportedAt
        transactions = bundle.transactions.count
        budgets = bundle.budgets.count
        loans = bundle.loans.count
        positions = bundle.positions.count
        goals = bundle.goals.count
        recurring = bundle.recurringPayments.count
        rules = bundle.rules.count
        hasPreferences = bundle.preferences != nil
        planning = bundle.planning.count
    }
}

enum RestoreMode: Equatable {
    /// Wipes the current records and loads the backup (a safety copy is expected to exist already).
    case replace
    /// Keeps everything that exists and only adds what the backup has and the app lacks.
    case merge
}

struct RestoreResult: Equatable {
    var transactions = 0
    var budgets = 0
    var loans = 0
    var loanPayments = 0
    var positions = 0
    var investmentTransactions = 0
    var rules = 0
    var recurring = 0
    var goals = 0
    var goalContributions = 0
    var priceEntries = 0
    var planning = 0
    var skippedExisting = 0

    var totalAdded: Int {
        transactions + budgets + loans + loanPayments + positions + investmentTransactions + rules + recurring + goals + goalContributions + priceEntries + planning
    }
}

/// Reads a full-data JSON export back into the store, all or nothing.
enum BackupRestoreService {

    // MARK: Reading

    static func decode(_ data: Data) throws -> ExportBundle {
        let bundle: ExportBundle
        do { bundle = try DataExportService.decoder.decode(ExportBundle.self, from: data) } catch { throw BackupError.unreadable }
        guard bundle.version >= 1 else { throw BackupError.unreadable }
        guard bundle.version <= ExportBundle.currentVersion else { throw BackupError.newerVersion(bundle.version) }
        // Repeated identities make relationships ambiguous and can double balances.
        // Validate during decoding, before either inspection or restore can proceed.
        try requireUniqueIDs(bundle.transactions.map(\.id))
        try requireUniqueIDs(bundle.loans.map(\.id))
        try requireUniqueIDs(bundle.positions.map(\.id))
        try requireUniqueIDs(bundle.recurringPayments.map(\.id))
        try requireUniqueIDs(bundle.goals.map(\.id))
        try requireUniqueIDs(bundle.goalContributions.map(\.id))
        try requireUniqueIDs(bundle.planning.map(\.id))
        return bundle
    }

    private static func requireUniqueIDs(_ ids: [UUID]) throws {
        guard Set(ids).count == ids.count else { throw BackupError.unreadable }
    }

    static func inspect(_ data: Data) throws -> BackupInfo {
        let info = BackupInfo(try decode(data))
        guard info.totalRecords > 0 else { throw BackupError.empty }
        return info
    }

    // MARK: Restoring

    @discardableResult
    static func restore(
        _ data: Data,
        into context: ModelContext,
        mode: RestoreMode,
        restorePreferences: Bool = true,
        defaults: UserDefaults = .standard
    ) throws -> RestoreResult {
        let bundle = try decode(data)
        guard BackupInfo(bundle).totalRecords > 0 else { throw BackupError.empty }

        // Everything is rebuilt in memory first, so a malformed backup fails before the store is touched.
        let objects = try build(bundle)

        switch mode {
        case .merge:
            do {
                let result = try merge(objects, into: context)
                try context.save()
                applyPreferences(bundle, restorePreferences, mergeOnly: true, defaults: defaults)
                return result
            } catch { context.rollback(); throw error }

        case .replace:
            // Last line of defence: if anything goes wrong after the wipe, put the previous state back.
            let previous = try DataExportService.exportAll(from: context, defaults: defaults)
            do {
                try wipe(context)
                let result = insertAll(objects, into: context)
                try context.save()
                applyPreferences(bundle, restorePreferences, mergeOnly: false, defaults: defaults)
                return result
            } catch {
                context.rollback()
                do {
                    let rebuilt = try build(try decode(previous))
                    try wipe(context)
                    _ = insertAll(rebuilt, into: context)
                    try context.save()
                } catch let recoveryError {
                    // The restore failed and so did putting the previous data back: leave a trace for diagnosis
                    // (the safety copy made before restoring is still on disk).
                    context.rollback()
                    ErrorLog.shared.record(.error, "backup", "Could not put the previous data back after a failed restore.", error: recoveryError)
                }
                throw error
            }
        }
    }

    // MARK: Building models

    struct Objects {
        var transactions: [FinanceTransaction] = []
        var budgets: [Budget] = []
        var loans: [Loan] = []
        var loanPayments: [LoanPayment] = []
        var positions: [InvestmentPosition] = []
        var investmentTransactions: [InvestmentTransaction] = []
        var rules: [MerchantCategoryRule] = []
        var recurring: [RecurringPayment] = []
        var goals: [SavingsGoal] = []
        var contributions: [GoalContribution] = []
        var prices: [PriceEntry] = []
        var planning: [PlanningRecord] = []
    }

    static func build(_ bundle: ExportBundle) throws -> Objects {
        var o = Objects()
        for dto in bundle.transactions {
            guard dto.amount.isFinite else { throw BackupError.unreadable }
            let tx = FinanceTransaction(
                amount: dto.amount, date: dto.date, note: dto.note,
                category: FinanceCategory(rawValue: dto.category) ?? .other,
                type: TransactionType(rawValue: dto.type) ?? .expense,
                originalDescription: dto.originalDescription, merchantName: dto.merchantName,
                importFingerprint: dto.importFingerprint ?? legacyFingerprint(dto),
                source: TransactionSource(rawValue: dto.source) ?? .manual,
                accountIdentifier: dto.accountLastDigits, bankName: dto.bankName, isInternalTransfer: dto.isInternalTransfer
            )
            tx.id = dto.id
            tx.categoryWasConfirmed = dto.categoryWasConfirmed ?? false
            tx.allocationMonth = dto.allocationMonth
            tx.tagsRawValue = TagList.join(TagList.parse(dto.tags ?? ""))
            tx.splitsJSON = dto.splits ?? ""
            if let foreign = dto.originalCurrencyCode, !foreign.isEmpty, let original = dto.originalAmount, let rate = dto.fxRateToBase {
                tx.originalCurrencyCode = foreign; tx.originalAmount = original; tx.fxRateToBase = rate
            }
            if let created = dto.createdAt { tx.createdAt = created }
            o.transactions.append(tx)
        }
        for dto in bundle.budgets {
            o.budgets.append(Budget(category: FinanceCategory(rawValue: dto.category) ?? .other, monthlyLimit: dto.monthlyLimit, month: dto.month, carriesOver: dto.carriesOver ?? false))
        }
        for dto in bundle.loans {
            let loan = Loan(name: dto.name, lender: dto.lender, originalPrincipal: dto.originalPrincipal, currentBalance: dto.currentBalance,
                            annualInterestRate: dto.annualInterestRate, monthlyPayment: dto.monthlyPayment, startDate: dto.startDate,
                            termMonths: dto.termMonths, nextPaymentDate: dto.nextPaymentDate)
            loan.id = dto.id
            loan.isRevolving = dto.isRevolving ?? false
            loan.contractualMaturity = dto.contractualMaturity
            loan.annualPercentageRate = dto.annualPercentageRate
            loan.nextInterestReview = dto.nextInterestReview
            loan.startDateConfirmed = dto.startDateConfirmed ?? true
            loan.nextPaymentConfirmed = dto.nextPaymentConfirmed ?? true
            loan.originalPrincipalKnown = dto.originalPrincipalKnown ?? true
            loan.notes = dto.notes ?? ""
            o.loans.append(loan)
        }
        for dto in bundle.loanPayments {
            o.loanPayments.append(LoanPayment(loanID: dto.loanID, date: dto.date, amount: dto.amount, principalAmount: dto.principalAmount,
                                              interestAmount: dto.interestAmount, isExtraPayment: dto.isExtraPayment, balanceAfter: dto.balanceAfter))
        }
        for dto in bundle.positions {
            let position = InvestmentPosition(
                symbol: dto.symbol, name: dto.name, assetType: InvestmentAssetType(rawValue: dto.assetType) ?? .other, quantity: dto.quantity,
                averagePurchasePrice: dto.averagePurchasePrice, currentPrice: dto.currentPrice, currencyCode: dto.currencyCode,
                averageFXRateToEUR: dto.averageFXRateToEUR, currentFXRateToEUR: dto.currentFXRateToEUR, lastPriceUpdate: dto.lastPriceUpdate
            )
            position.id = dto.id
            position.isIncompleteHistory = dto.isIncompleteHistory ?? false
            o.positions.append(position)
        }
        for dto in bundle.investmentTransactions {
            let activity = InvestmentTransaction(
                positionID: dto.positionID, symbol: dto.symbol, date: dto.date,
                type: InvestmentTransactionType(rawValue: dto.type) ?? .buy, quantity: dto.quantity, price: dto.price,
                currencyCode: dto.currencyCode, fxRateToEUR: dto.fxRateToEUR, fees: dto.fees, notes: dto.notes
            )
            activity.importFingerprint = dto.importFingerprint
            activity.originalTypeRawValue = dto.originalType ?? ""
            activity.hasKnownAmount = dto.hasKnownAmount ?? true
            o.investmentTransactions.append(activity)
        }
        for dto in bundle.rules { if let rule = DataExportService.makeRule(dto) { o.rules.append(rule) } }
        for dto in bundle.recurringPayments {
            let payment = RecurringPayment(merchantKey: dto.merchantKey, name: dto.name, amount: dto.amount,
                                           category: FinanceCategory(rawValue: dto.category) ?? .subscriptions, dayOfMonth: dto.dayOfMonth)
            payment.intervalMonths = dto.intervalMonths ?? 1
            payment.monthOfYear = dto.monthOfYear ?? 1
            payment.id = dto.id
            o.recurring.append(payment)
        }
        for dto in bundle.goals {
            let goal = SavingsGoal(name: dto.name, targetAmount: dto.targetAmount, targetDate: dto.targetDate, symbolName: dto.symbolName, startingAmount: dto.startingAmount)
            goal.id = dto.id
            goal.isArchived = dto.isArchived
            o.goals.append(goal)
        }
        for dto in bundle.goalContributions {
            let contribution = GoalContribution(goalID: dto.goalID, amount: dto.amount, date: dto.date, note: dto.note)
            contribution.id = dto.id
            o.contributions.append(contribution)
        }
        for dto in bundle.priceEntries {
            o.prices.append(PriceEntry(symbol: dto.symbol, date: dto.date, price: dto.price, fxRateToEUR: dto.fxRateToEUR))
        }
        var keys = Set<String>()
        var ids = Set<UUID>()
        for dto in bundle.planning {
            let record = PlanningRecord(kind: dto.kind, key: dto.key, payload: dto.payload, updatedAt: dto.updatedAt)
            record.id = dto.id
            guard keys.insert(record.kind + "|" + record.key).inserted, ids.insert(record.id).inserted else { throw BackupError.unreadable }
            do { try PlanningStore.validate(record) } catch { throw BackupError.unreadable }
            o.planning.append(record)
        }
        return o
    }

    /// Version 1 backups did not keep the import fingerprint. Rebuilding it for bank-imported movements keeps
    /// the "never import the same statement twice" guarantee working after a restore.
    static func legacyFingerprint(_ dto: ExportBundle.Txn) -> String? {
        guard dto.source == TransactionSource.bankImport.rawValue, let description = dto.originalDescription, !description.isEmpty else { return nil }
        let signed = dto.type == TransactionType.income.rawValue ? dto.amount : -dto.amount
        return TransactionFingerprint.make(date: dto.date, amount: signed, description: description, account: dto.accountLastDigits)
    }

    // MARK: Writing

    private static func wipe(_ context: ModelContext) throws {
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
    }

    private static func insertAll(_ o: Objects, into context: ModelContext) -> RestoreResult {
        o.transactions.forEach(context.insert)
        o.budgets.forEach(context.insert)
        o.loans.forEach(context.insert)
        o.loanPayments.forEach(context.insert)
        o.positions.forEach(context.insert)
        o.investmentTransactions.forEach(context.insert)
        o.rules.forEach(context.insert)
        o.recurring.forEach(context.insert)
        o.goals.forEach(context.insert)
        o.contributions.forEach(context.insert)
        o.prices.forEach(context.insert)
        o.planning.forEach(context.insert)
        return RestoreResult(
            transactions: o.transactions.count, budgets: o.budgets.count, loans: o.loans.count, loanPayments: o.loanPayments.count,
            positions: o.positions.count, investmentTransactions: o.investmentTransactions.count, rules: o.rules.count,
            recurring: o.recurring.count, goals: o.goals.count, goalContributions: o.contributions.count, priceEntries: o.prices.count,
            planning: o.planning.count
        )
    }

    private static func merge(_ o: Objects, into context: ModelContext) throws -> RestoreResult {
        var result = RestoreResult()

        let existingTransactions = try context.fetch(FetchDescriptor<FinanceTransaction>())
        let txIDs = Set(existingTransactions.map(\.id))
        var fingerprints = Set(existingTransactions.compactMap(\.importFingerprint))
        for tx in o.transactions {
            if txIDs.contains(tx.id) { result.skippedExisting += 1; continue }
            if let fingerprint = tx.importFingerprint {
                guard fingerprints.insert(fingerprint).inserted else { result.skippedExisting += 1; continue }
            }
            context.insert(tx); result.transactions += 1
        }

        var budgetKeys = Set(try context.fetch(FetchDescriptor<Budget>()).map { "\($0.categoryRawValue)|\($0.month.timeIntervalSince1970)" })
        for budget in o.budgets {
            guard budgetKeys.insert("\(budget.categoryRawValue)|\(budget.month.timeIntervalSince1970)").inserted else { result.skippedExisting += 1; continue }
            context.insert(budget); result.budgets += 1
        }

        let existingLoans = Set(try context.fetch(FetchDescriptor<Loan>()).map(\.id))
        for loan in o.loans {
            if existingLoans.contains(loan.id) { result.skippedExisting += 1; continue }
            context.insert(loan); result.loans += 1
        }
        var paymentKeys = Set(try context.fetch(FetchDescriptor<LoanPayment>()).map { "\($0.loanID)|\($0.date.timeIntervalSince1970)|\($0.amount)" })
        for payment in o.loanPayments {
            guard paymentKeys.insert("\(payment.loanID)|\(payment.date.timeIntervalSince1970)|\(payment.amount)").inserted else { result.skippedExisting += 1; continue }
            context.insert(payment); result.loanPayments += 1
        }

        let existingPositions = Set(try context.fetch(FetchDescriptor<InvestmentPosition>()).map(\.id))
        for position in o.positions {
            if existingPositions.contains(position.id) { result.skippedExisting += 1; continue }
            context.insert(position); result.positions += 1
        }
        var investmentKeys = Set(try context.fetch(FetchDescriptor<InvestmentTransaction>()).map(investmentKey))
        for tx in o.investmentTransactions {
            guard investmentKeys.insert(investmentKey(tx)).inserted else { result.skippedExisting += 1; continue }
            context.insert(tx); result.investmentTransactions += 1
        }

        var ruleKeys = Set(try context.fetch(FetchDescriptor<MerchantCategoryRule>()).map(DataExportService.ruleKey))
        for rule in o.rules {
            guard ruleKeys.insert(DataExportService.ruleKey(rule)).inserted else { result.skippedExisting += 1; continue }
            context.insert(rule); result.rules += 1
        }

        var recurringKeys = Set(try context.fetch(FetchDescriptor<RecurringPayment>()).map(\.merchantKey))
        for payment in o.recurring {
            guard recurringKeys.insert(payment.merchantKey).inserted else { result.skippedExisting += 1; continue }
            context.insert(payment); result.recurring += 1
        }

        let existingGoals = Set(try context.fetch(FetchDescriptor<SavingsGoal>()).map(\.id))
        for goal in o.goals {
            if existingGoals.contains(goal.id) { result.skippedExisting += 1; continue }
            context.insert(goal); result.goals += 1
        }
        let existingContributions = Set(try context.fetch(FetchDescriptor<GoalContribution>()).map(\.id))
        for contribution in o.contributions {
            if existingContributions.contains(contribution.id) { result.skippedExisting += 1; continue }
            context.insert(contribution); result.goalContributions += 1
        }

        var priceKeys = Set(try context.fetch(FetchDescriptor<PriceEntry>()).map { "\($0.symbol)|\($0.date.timeIntervalSince1970)" })
        for price in o.prices {
            guard priceKeys.insert("\(price.symbol)|\(price.date.timeIntervalSince1970)").inserted else { result.skippedExisting += 1; continue }
            context.insert(price); result.priceEntries += 1
        }
        var planningKeys = Set(try context.fetch(FetchDescriptor<PlanningRecord>()).map { $0.kind + "|" + $0.key })
        for record in o.planning {
            guard planningKeys.insert(record.kind + "|" + record.key).inserted else { result.skippedExisting += 1; continue }
            context.insert(record); result.planning += 1
        }
        return result
    }

    private static func investmentKey(_ tx: InvestmentTransaction) -> String {
        "\(tx.symbol)|\(tx.date.timeIntervalSince1970)|\(tx.transactionTypeRawValue)|\(tx.quantity)|\(tx.price)"
    }

    private static func applyPreferences(_ bundle: ExportBundle, _ restore: Bool, mergeOnly: Bool, defaults: UserDefaults) {
        guard restore, let p = bundle.preferences else { return }
        if p.currencyCode.count == 3 { defaults.set(p.currencyCode, forKey: AppPreferences.currencyKey) }
        defaults.set(AppAppearance(rawValue: p.appearance)?.rawValue ?? AppAppearance.system.rawValue, forKey: AppPreferences.appearanceKey)
        defaults.set(AppLanguage(rawValue: p.language)?.rawValue ?? AppLanguage.system.rawValue, forKey: AppPreferences.languageKey)
        // A merge never overwrites the numbers the user already set.
        if !mergeOnly || defaults.double(forKey: AppPreferences.openingBalanceKey) == 0 { defaults.set(p.openingBalance, forKey: AppPreferences.openingBalanceKey) }
        if !mergeOnly || defaults.double(forKey: AppPreferences.savingsTargetKey) == 0 { defaults.set(p.monthlySavingsTarget, forKey: AppPreferences.savingsTargetKey) }
        if !mergeOnly || (defaults.string(forKey: OwnAccountsConfig.ownNamesKey) ?? "").isEmpty { defaults.set(p.ownAccountHolderNames, forKey: OwnAccountsConfig.ownNamesKey) }
    }
}
