import Testing
import Foundation
import SwiftData
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

/// Helpers shared by the storage-related suites.
enum StoreTestSupport {
    static func memory() throws -> (container: ModelContainer, context: ModelContext) {
        let container = try SchemaRegistry.makeContainer(inMemory: true)
        return (container, ModelContext(container))
    }

    /// Every suite handed out, so the preference files they create are removed when the test process ends
    /// (otherwise each run leaves hundreds of `finanzas-tests-*.plist` files in ~/Library/Preferences).
    private static let createdSuites = SuiteRegistry()

    static func defaults() -> UserDefaults {
        let name = "finanzas-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        createdSuites.add(name)
        return defaults
    }

    private final class SuiteRegistry: @unchecked Sendable {
        private let lock = NSLock()
        private var names: [String] = []
        private var registered = false

        func add(_ name: String) {
            lock.lock(); defer { lock.unlock() }
            names.append(name)
            guard !registered else { return }
            registered = true
            Self.removeStaleFiles()
            atexit { StoreTestSupport.createdSuites.removeAll() }
        }

        /// The preferences daemon may write a suite's file after this process exits, so also sweep what earlier runs left.
        private static func removeStaleFiles() {
            let folder = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Preferences", directoryHint: .isDirectory)
            let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            for file in files where file.lastPathComponent.hasPrefix("finanzas-tests-") && file.pathExtension == "plist" {
                try? FileManager.default.removeItem(at: file)
            }
        }

        func removeAll() {
            lock.lock(); defer { lock.unlock() }
            let folder = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Preferences", directoryHint: .isDirectory)
            for name in names {
                UserDefaults.standard.removePersistentDomain(forName: name)
                CFPreferencesAppSynchronize(name as CFString)
                try? FileManager.default.removeItem(at: folder.appending(path: "\(name).plist"))
            }
        }
    }

    static func tempDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "finanzas-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// One of everything, including the version-2 features.
    @discardableResult
    static func populate(_ context: ModelContext) throws -> (loan: Loan, goal: SavingsGoal) {
        let split = TestSupport.tx(80, .expense, .supermarket, 2026, 9, 3, merchant: "Carrefour")
        split.splits = [TransactionSplit(category: .housing, amount: 30)]
        split.tags = ["Casa Nueva", "casa nueva", "  Vacaciones "]
        let foreign = TestSupport.tx(54, .expense, .shopping, 2026, 9, 4, merchant: "Amazon US")
        foreign.originalAmount = 60; foreign.originalCurrencyCode = "USD"; foreign.fxRateToBase = 0.9
        let imported = FinanceTransaction(
            amount: 52.4, date: TestSupport.date(2026, 9, 2), category: .supermarket, type: .expense,
            originalDescription: "PAGO TARJ. 4598 MERCADONA", merchantName: "Mercadona",
            importFingerprint: "fp-1", source: .bankImport, accountIdentifier: "1332", bankName: "BBVA"
        )
        [split, foreign, imported, TestSupport.tx(2850, .income, .salary, 2026, 9, 1, merchant: "Empresa")].forEach(context.insert)

        context.insert(Budget(category: .supermarket, monthlyLimit: 300, month: TestSupport.date(2026, 9, 1)))
        let loan = TestSupport.loan()
        context.insert(loan)
        context.insert(LoanPayment(loanID: loan.id, date: TestSupport.date(2026, 9, 3), amount: 364, principalAmount: 340, interestAmount: 24, isExtraPayment: false, balanceAfter: 8_960))
        let position = InvestmentPosition(symbol: "VWCE", name: "Vanguard", assetType: .etf, quantity: 10, averagePurchasePrice: 100, currentPrice: 110)
        context.insert(position)
        context.insert(InvestmentTransaction(positionID: position.id, symbol: "VWCE", date: TestSupport.date(2026, 5, 1), type: .buy, quantity: 10, price: 100, currencyCode: "EUR", fxRateToEUR: 1))
        context.insert(PriceEntry(symbol: "VWCE", date: TestSupport.date(2026, 9, 1), price: 110, fxRateToEUR: 1))
        let rule = MerchantCategoryRule(merchantPattern: "Amazon", category: .shopping)
        rule.matchMode = .startsWith; rule.minAmount = 10; rule.maxAmount = 500; rule.accountDigits = "1332"; rule.bankName = "BBVA"; rule.isEnabled = false
        context.insert(rule)
        context.insert(RecurringPayment(merchantKey: "NETFLIX", name: "Netflix", amount: 17.99, category: .subscriptions, dayOfMonth: 12))
        let goal = SavingsGoal(name: "Japan", targetAmount: 3000, targetDate: TestSupport.date(2027, 3, 1), symbolName: "airplane", startingAmount: 200)
        context.insert(goal)
        context.insert(GoalContribution(goalID: goal.id, amount: 150, date: TestSupport.date(2026, 9, 5), note: "September"))
        try context.save()
        return (loan, goal)
    }
}

@Suite("Backup & restore")
struct BackupRestoreTests {
    @Test(arguments: ["transactions", "loans", "positions", "recurringPayments", "goals", "goalContributions"])
    func rejectsRepeatedRecordIDsBeforeChangingStore(section: String) throws {
        let source = try StoreTestSupport.memory()
        try StoreTestSupport.populate(source.context)
        let exported = try DataExportService.exportAll(from: source.context, defaults: StoreTestSupport.defaults())
        var json = try #require(JSONSerialization.jsonObject(with: exported) as? [String: Any])
        var rows = try #require(json[section] as? [[String: Any]])
        rows.append(try #require(rows.first))
        json[section] = rows
        let malformed = try JSONSerialization.data(withJSONObject: json)
        #expect(throws: BackupError.unreadable) { try BackupRestoreService.inspect(malformed) }

        for mode in [RestoreMode.merge, .replace] {
            let target = try StoreTestSupport.memory()
            let saved = TestSupport.tx(73, .expense, .leisure, 2026, 1, 1, merchant: "Keep")
            target.context.insert(saved)
            try target.context.save()
            #expect(throws: BackupError.unreadable) {
                try BackupRestoreService.restore(malformed, into: target.context, mode: mode, defaults: StoreTestSupport.defaults())
            }
            let remaining = try target.context.fetch(FetchDescriptor<FinanceTransaction>())
            #expect(remaining.count == 1 && remaining.first?.id == saved.id)
            #expect(try target.context.fetchCount(FetchDescriptor<Loan>()) == 0)
        }
    }

    @Test func fixedExpenseFrequencySurvivesBackup() throws {
        let source = try StoreTestSupport.memory()
        let payment = RecurringPayment(merchantKey: "INSURANCE", name: "Car insurance", amount: 600, category: .insurance, dayOfMonth: 15)
        payment.intervalMonths = 12
        payment.monthOfYear = 10
        source.context.insert(payment)
        try source.context.save()
        let data = try DataExportService.exportAll(from: source.context, defaults: StoreTestSupport.defaults())
        let target = try StoreTestSupport.memory()
        _ = try BackupRestoreService.restore(data, into: target.context, mode: .replace, defaults: StoreTestSupport.defaults())
        let restored = try #require(target.context.fetch(FetchDescriptor<RecurringPayment>()).first)
        #expect(restored.intervalMonths == 12 && restored.monthOfYear == 10 && restored.amount == 600)
    }

    @Test func fullRoundTripKeepsEverything() throws {
        let source = try StoreTestSupport.memory()
        let (loan, goal) = try StoreTestSupport.populate(source.context)
        let data = try DataExportService.exportAll(from: source.context, defaults: StoreTestSupport.defaults())

        let target = try StoreTestSupport.memory()
        let result = try BackupRestoreService.restore(data, into: target.context, mode: .replace, defaults: StoreTestSupport.defaults())
        #expect(result.transactions == 4 && result.loans == 1 && result.loanPayments == 1 && result.positions == 1)
        #expect(result.goals == 1 && result.goalContributions == 1 && result.recurring == 1 && result.rules == 1 && result.priceEntries == 1)

        let transactions = try target.context.fetch(FetchDescriptor<FinanceTransaction>())
        let split = try #require(transactions.first { $0.merchantName == "Carrefour" })
        #expect(split.tags == ["casa nueva", "vacaciones"])
        #expect(split.categoryParts == [CategoryPart(category: .supermarket, amount: 50), CategoryPart(category: .housing, amount: 30)])
        let foreign = try #require(transactions.first { $0.merchantName == "Amazon US" })
        #expect(foreign.originalCurrencyCode == "USD" && foreign.originalAmount == 60 && foreign.fxRateToBase == 0.9 && foreign.amount == 54)
        let imported = try #require(transactions.first { $0.merchantName == "Mercadona" })
        #expect(imported.importFingerprint == "fp-1" && imported.accountIdentifier == "1332" && imported.source == .bankImport)

        // Relationships survive: payments still point at the restored loan, contributions at the goal.
        #expect(try target.context.fetch(FetchDescriptor<Loan>()).first?.id == loan.id)
        #expect(try target.context.fetch(FetchDescriptor<LoanPayment>()).first?.loanID == loan.id)
        #expect(try target.context.fetch(FetchDescriptor<GoalContribution>()).first?.goalID == goal.id)

        let rule = try #require(try target.context.fetch(FetchDescriptor<MerchantCategoryRule>()).first)
        #expect(rule.matchMode == .startsWith && rule.minAmount == 10 && rule.maxAmount == 500 && rule.accountDigits == "1332" && rule.bankName == "BBVA" && !rule.isEnabled)
    }

    @Test func replaceDiscardsWhatWasThereBefore() throws {
        let source = try StoreTestSupport.memory()
        try StoreTestSupport.populate(source.context)
        let data = try DataExportService.exportAll(from: source.context, defaults: StoreTestSupport.defaults())

        let target = try StoreTestSupport.memory()
        target.context.insert(TestSupport.tx(999, .expense, .leisure, 2026, 1, 1, merchant: "Leftover"))
        target.context.insert(Budget(category: .leisure, monthlyLimit: 1, month: TestSupport.date(2026, 1, 1)))
        try target.context.save()

        try BackupRestoreService.restore(data, into: target.context, mode: .replace, defaults: StoreTestSupport.defaults())
        let merchants = try target.context.fetch(FetchDescriptor<FinanceTransaction>()).compactMap(\.merchantName)
        #expect(!merchants.contains("Leftover"))
        #expect(try target.context.fetchCount(FetchDescriptor<Budget>()) == 1)
    }

    @Test func mergeOnlyAddsAndIsIdempotent() throws {
        let source = try StoreTestSupport.memory()
        try StoreTestSupport.populate(source.context)
        let data = try DataExportService.exportAll(from: source.context, defaults: StoreTestSupport.defaults())

        let target = try StoreTestSupport.memory()
        target.context.insert(TestSupport.tx(10, .expense, .leisure, 2026, 1, 1, merchant: "Mine"))
        try target.context.save()

        let first = try BackupRestoreService.restore(data, into: target.context, mode: .merge, defaults: StoreTestSupport.defaults())
        #expect(first.transactions == 4)
        #expect(try target.context.fetchCount(FetchDescriptor<FinanceTransaction>()) == 5)   // "Mine" is untouched

        let second = try BackupRestoreService.restore(data, into: target.context, mode: .merge, defaults: StoreTestSupport.defaults())
        #expect(second.totalAdded == 0 && second.skippedExisting > 0)
        #expect(try target.context.fetchCount(FetchDescriptor<FinanceTransaction>()) == 5)
        #expect(try target.context.fetchCount(FetchDescriptor<LoanPayment>()) == 1)
    }

    @Test func mergeNeverReimportsAStatementMovementAlreadyStored() throws {
        let target = try StoreTestSupport.memory()
        target.context.insert(FinanceTransaction(amount: 52.4, date: TestSupport.date(2026, 9, 2), category: .supermarket, type: .expense,
                                                 importFingerprint: "fp-1", source: .bankImport))
        try target.context.save()
        var bundle = ExportBundle()
        bundle.transactions = [.init(id: UUID(), amount: 52.4, date: TestSupport.date(2026, 9, 2), note: "", category: "supermarket", type: "expense",
                                     originalDescription: "X", merchantName: nil, source: "bankImport", accountLastDigits: nil, bankName: nil,
                                     isInternalTransfer: false, importFingerprint: "fp-1")]
        let result = try BackupRestoreService.restore(try DataExportService.encoder.encode(bundle), into: target.context, mode: .merge, defaults: StoreTestSupport.defaults())
        #expect(result.transactions == 0 && result.skippedExisting == 1)
    }

    @Test func versionOneBackupsStillRestore() throws {
        let json = """
        {"version":1,"exportedAt":"2026-09-10T10:00:00Z",
         "transactions":[{"id":"\(UUID().uuidString)","amount":52.4,"date":"2026-09-02T10:00:00Z","note":"","category":"supermarket","type":"expense",
                          "originalDescription":"PAGO TARJ. MERCADONA","merchantName":"Mercadona","source":"bankImport","accountLastDigits":"1332","bankName":"BBVA","isInternalTransfer":false}],
         "budgets":[],"loans":[],"loanPayments":[],"positions":[],"investmentTransactions":[],"rules":[{"merchantPattern":"MERCADONA","category":"supermarket"}]}
        """
        let info = try BackupRestoreService.inspect(Data(json.utf8))
        #expect(info.version == 1 && info.transactions == 1 && info.rules == 1 && !info.hasPreferences)

        let target = try StoreTestSupport.memory()
        let result = try BackupRestoreService.restore(Data(json.utf8), into: target.context, mode: .replace, defaults: StoreTestSupport.defaults())
        #expect(result.transactions == 1 && result.rules == 1)
        let tx = try #require(try target.context.fetch(FetchDescriptor<FinanceTransaction>()).first)
        // The fingerprint missing from old backups is rebuilt so statements are still never imported twice.
        let expected = TransactionFingerprint.make(date: tx.date, amount: -52.4, description: "PAGO TARJ. MERCADONA", account: "1332")
        #expect(tx.importFingerprint == expected)
        let rule = try #require(try target.context.fetch(FetchDescriptor<MerchantCategoryRule>()).first)
        #expect(rule.matchMode == .contains && rule.isEnabled)
    }

    @Test func rejectsFilesThatAreNotUsableBackups() throws {
        #expect(throws: BackupError.unreadable) { try BackupRestoreService.inspect(Data("not json".utf8)) }
        #expect(throws: BackupError.empty) { try BackupRestoreService.inspect(try DataExportService.encoder.encode(ExportBundle())) }
        var future = ExportBundle()
        future.version = ExportBundle.currentVersion + 1
        future.budgets = [.init(category: "other", monthlyLimit: 1, month: Date())]
        #expect(throws: BackupError.newerVersion(ExportBundle.currentVersion + 1)) { try BackupRestoreService.inspect(try DataExportService.encoder.encode(future)) }

        // A failed restore must not touch the store.
        let target = try StoreTestSupport.memory()
        target.context.insert(TestSupport.tx(10, .expense, .leisure, 2026, 1, 1, merchant: "Keep"))
        try target.context.save()
        #expect(throws: BackupError.self) { try BackupRestoreService.restore(Data("garbage".utf8), into: target.context, mode: .replace) }
        #expect(try target.context.fetchCount(FetchDescriptor<FinanceTransaction>()) == 1)
    }

    @Test func preferencesComeBackWithAFullRestore() throws {
        let source = try StoreTestSupport.memory()
        try StoreTestSupport.populate(source.context)
        let sourceDefaults = StoreTestSupport.defaults()
        sourceDefaults.set("USD", forKey: AppPreferences.currencyKey)
        sourceDefaults.set(1234.5, forKey: AppPreferences.openingBalanceKey)
        sourceDefaults.set("Ana Perez", forKey: OwnAccountsConfig.ownNamesKey)
        let data = try DataExportService.exportAll(from: source.context, defaults: sourceDefaults)

        let targetDefaults = StoreTestSupport.defaults()
        try BackupRestoreService.restore(data, into: try StoreTestSupport.memory().context, mode: .replace, defaults: targetDefaults)
        #expect(targetDefaults.string(forKey: AppPreferences.currencyKey) == "USD")
        #expect(targetDefaults.double(forKey: AppPreferences.openingBalanceKey) == 1234.5)
        #expect(targetDefaults.string(forKey: OwnAccountsConfig.ownNamesKey) == "Ana Perez")

        // A merge keeps the numbers the user already has.
        let mergeDefaults = StoreTestSupport.defaults()
        mergeDefaults.set(50.0, forKey: AppPreferences.openingBalanceKey)
        try BackupRestoreService.restore(data, into: try StoreTestSupport.memory().context, mode: .merge, defaults: mergeDefaults)
        #expect(mergeDefaults.double(forKey: AppPreferences.openingBalanceKey) == 50)
    }

    @Test func settingsExportKeepsAdvancedRules() throws {
        let source = try StoreTestSupport.memory()
        try StoreTestSupport.populate(source.context)
        let data = try DataExportService.exportSettings(from: source.context, defaults: StoreTestSupport.defaults())
        let target = try StoreTestSupport.memory()
        let added = try DataExportService.importSettings(data, into: target.context, defaults: StoreTestSupport.defaults())
        #expect(added == 1)
        #expect(try target.context.fetch(FetchDescriptor<MerchantCategoryRule>()).first?.maxAmount == 500)
        #expect(try DataExportService.importSettings(data, into: target.context, defaults: StoreTestSupport.defaults()) == 0)
    }
}

@Suite("Automatic backups")
struct AutoBackupTests {
    private func service(_ folder: URL = StoreTestSupport.tempDirectory(), keep: Int = 3, interval: Int = 7, warn: Int = 14) -> (AutoBackupService, UserDefaults) {
        let defaults = StoreTestSupport.defaults()
        defaults.set(keep, forKey: BackupPreferences.keepCountKey)
        defaults.set(interval, forKey: BackupPreferences.intervalDaysKey)
        defaults.set(warn, forKey: BackupPreferences.warnAfterDaysKey)
        return (AutoBackupService(folder: folder, defaults: defaults), defaults)
    }

    @Test func writesADecodableFileAndRotatesPerKind() throws {
        let (service, _) = service(keep: 3)
        let context = try StoreTestSupport.memory().context
        try StoreTestSupport.populate(context)
        let start = TestSupport.date(2026, 9, 1)
        for day in 0..<6 { try service.createBackup(from: context, kind: .automatic, now: start.addingTimeInterval(Double(day) * 86_400)) }
        try service.createBackup(from: context, kind: .safety, now: start)

        let files = service.files()
        #expect(files.filter { $0.kind == .automatic }.count == 3)         // only the newest three
        #expect(files.filter { $0.kind == .safety }.count == 1)            // safety copies are not rotated away by automatic ones
        #expect(files.first { $0.kind == .automatic }?.date == start.addingTimeInterval(5 * 86_400).truncatedToSeconds)
        let newest = try #require(files.first { $0.kind == .automatic })
        #expect(try BackupRestoreService.inspect(Data(contentsOf: newest.url)).transactions == 4)
    }

    @Test func dueOnlyWhenEnabledWithDataAndOldEnough() throws {
        let (service, defaults) = service(interval: 7)
        let context = try StoreTestSupport.memory().context
        try StoreTestSupport.populate(context)
        let day0 = TestSupport.date(2026, 9, 1)

        #expect(service.isDue(hasData: false, now: day0) == false)          // nothing to protect
        #expect(service.isDue(hasData: true, now: day0))                    // never backed up
        try service.createBackup(from: context, now: day0)
        #expect(service.isDue(hasData: true, now: day0.addingTimeInterval(6 * 86_400)) == false)
        #expect(service.isDue(hasData: true, now: day0.addingTimeInterval(7 * 86_400)))
        defaults.set(false, forKey: BackupPreferences.enabledKey)
        #expect(service.isDue(hasData: true, now: day0.addingTimeInterval(30 * 86_400)) == false)
    }

    @Test func backupIfDueDoesNothingOnAnEmptyStore() throws {
        let (service, _) = service()
        #expect(try service.backupIfDue(from: try StoreTestSupport.memory().context) == nil)
        #expect(service.files().isEmpty)
    }

    @Test func statusWarnsWhenTheNewestCopyIsStale() throws {
        let (service, _) = service(warn: 14)
        let context = try StoreTestSupport.memory().context
        try StoreTestSupport.populate(context)
        let day0 = TestSupport.date(2026, 9, 1)

        #expect(service.status(hasData: false, now: day0) == .notNeeded)
        #expect(service.status(hasData: true, now: day0) == .never)
        try service.createBackup(from: context, now: day0)
        #expect(service.status(hasData: true, now: day0.addingTimeInterval(13 * 86_400)) == .recent(day0.truncatedToSeconds))
        guard case .stale(_, let days) = service.status(hasData: true, now: day0.addingTimeInterval(20 * 86_400)) else { Issue.record("expected stale"); return }
        #expect(days == 20)
    }

    @Test func unrelatedFilesInTheFolderAreIgnoredAndNeverDeleted() throws {
        let folder = StoreTestSupport.tempDirectory()
        let (service, _) = service(folder, keep: 1)
        try Data("keep me".utf8).write(to: folder.appending(path: "notes.json"))
        let context = try StoreTestSupport.memory().context
        try StoreTestSupport.populate(context)
        for day in 0..<3 { try service.createBackup(from: context, now: TestSupport.date(2026, 9, 1 + day)) }
        #expect(FileManager.default.fileExists(atPath: folder.appending(path: "notes.json").path))
        #expect(service.files().count == 1)
    }
}

private extension Date {
    /// File names carry whole seconds only.
    var truncatedToSeconds: Date { Date(timeIntervalSince1970: timeIntervalSince1970.rounded(.down)) }
}
