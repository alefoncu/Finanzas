import Testing
import Foundation
import SwiftData
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Store snapshots & migration")
struct StorageSafetyTests {
    @Test func snapshotIsTakenOnlyWhenTheLayoutChanges() throws {
        let dir = StoreTestSupport.tempDirectory()
        let store = dir.appending(path: "default.store")
        try Data("main".utf8).write(to: store)
        try Data("wal".utf8).write(to: URL(fileURLWithPath: store.path + "-wal"))
        let snapshots = dir.appending(path: "snapshots", directoryHint: .isDirectory)
        let defaults = StoreTestSupport.defaults()

        let first = StoreSnapshot.takeIfLayoutChanged(storeURL: store, directory: snapshots, fingerprint: "A", defaults: defaults)
        let folder = try #require(first)
        #expect(try String(contentsOf: folder.appending(path: "default.store"), encoding: .utf8) == "main")
        #expect(try String(contentsOf: folder.appending(path: "default.store-wal"), encoding: .utf8) == "wal")

        StoreSnapshot.markOpened(fingerprint: "A", defaults: defaults)
        #expect(StoreSnapshot.takeIfLayoutChanged(storeURL: store, directory: snapshots, fingerprint: "A", defaults: defaults) == nil)
        #expect(StoreSnapshot.takeIfLayoutChanged(storeURL: store, directory: snapshots, fingerprint: "B", defaults: defaults, now: Date().addingTimeInterval(5)) != nil)
    }

    @Test func noSnapshotWithoutAStoreAndOldOnesArePruned() throws {
        let dir = StoreTestSupport.tempDirectory()
        let snapshots = dir.appending(path: "snapshots", directoryHint: .isDirectory)
        let defaults = StoreTestSupport.defaults()
        #expect(StoreSnapshot.takeIfLayoutChanged(storeURL: dir.appending(path: "missing.store"), directory: snapshots, fingerprint: "A", defaults: defaults) == nil)

        let store = dir.appending(path: "default.store")
        try Data("x".utf8).write(to: store)
        for index in 0..<5 {
            _ = StoreSnapshot.takeIfLayoutChanged(storeURL: store, directory: snapshots, fingerprint: "fp\(index)", keep: 3, defaults: defaults, now: Date().addingTimeInterval(Double(index) * 10))
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: snapshots.path).count == 3)
    }

    @Test func layoutFingerprintIsStableAndSensitive() {
        #expect(SchemaRegistry.layoutFingerprint() == SchemaRegistry.layoutFingerprint())
        #expect(SchemaRegistry.layoutFingerprint() != SchemaRegistry.layoutFingerprint(of: Schema([FinanceTransaction.self])))
    }

    /// Opening an older store with the current schema must keep its data (new models arrive empty).
    @Test func olderStoreOpensWithTheCurrentSchemaAndKeepsItsData() throws {
        let url = StoreTestSupport.tempDirectory().appending(path: "old.store")
        do {
            let oldSchema = Schema([FinanceTransaction.self, Budget.self, Loan.self, LoanPayment.self, InvestmentPosition.self, InvestmentTransaction.self, PriceEntry.self, MerchantCategoryRule.self])
            let container = try ModelContainer(for: oldSchema, configurations: [ModelConfiguration(schema: oldSchema, url: url, cloudKitDatabase: .none)])
            let context = ModelContext(container)
            context.insert(TestSupport.tx(52.4, .expense, .supermarket, 2026, 9, 2, merchant: "Mercadona"))
            context.insert(TestSupport.loan())
            try context.save()
        }
        let container = try SchemaRegistry.makeContainer(url: url)
        let context = ModelContext(container)
        #expect(try context.fetch(FetchDescriptor<FinanceTransaction>()).first?.merchantName == "Mercadona")
        #expect(try context.fetchCount(FetchDescriptor<Loan>()) == 1)
        #expect(try context.fetchCount(FetchDescriptor<SavingsGoal>()) == 0)

        context.insert(SavingsGoal(name: "New", targetAmount: 100))
        try context.save()
        #expect(try context.fetchCount(FetchDescriptor<SavingsGoal>()) == 1)
    }

    /// Point `FINANZAS_OLD_STORE` at a copy of a real `default.store` to prove the installed database migrates.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["FINANZAS_OLD_STORE"] != nil))
    func realInstalledStoreMigrates() throws {
        let source = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["FINANZAS_OLD_STORE"]))
        let dir = StoreTestSupport.tempDirectory()
        for suffix in ["", "-wal", "-shm"] {
            let from = URL(fileURLWithPath: source.path + suffix)
            if FileManager.default.fileExists(atPath: from.path) { try FileManager.default.copyItem(at: from, to: dir.appending(path: "default.store" + suffix)) }
        }
        let container = try SchemaRegistry.makeContainer(url: dir.appending(path: "default.store"))
        let context = ModelContext(container)
        let count = try context.fetchCount(FetchDescriptor<FinanceTransaction>())
        print("MIGRATION-CHECK transactions=\(count) loans=\(try context.fetchCount(FetchDescriptor<Loan>())) budgets=\(try context.fetchCount(FetchDescriptor<Budget>()))")
        // Real databases can already have tags, splits and FX; preserve them rather than assuming empty defaults.
        let before = try context.fetch(FetchDescriptor<FinanceTransaction>()).map { ($0.id, $0.tagsRawValue, $0.splitsJSON, $0.originalCurrencyCode) }
        try context.save()
        let reloaded = try context.fetch(FetchDescriptor<FinanceTransaction>())
        #expect(reloaded.count == before.count)
        for row in reloaded {
            let previous = try #require(before.first { $0.0 == row.id })
            #expect(row.tagsRawValue == previous.1 && row.splitsJSON == previous.2 && row.originalCurrencyCode == previous.3)
        }
        let data = try DataExportService.exportAll(from: context, defaults: StoreTestSupport.defaults())
        #expect(try BackupRestoreService.inspect(data).transactions == count)
    }
}

@Suite("Error log")
struct ErrorLogTests {
    @Test func redactsFinancialDetails() {
        let text = ErrorLog.redact("Failed for ES9121000418450200051332 card 4598 1234 5678 9012 amount 1.234,56 € to ana.perez@example.com ref 99887766")
        #expect(!text.contains("ES9121"))
        #expect(!text.contains("4598"))
        #expect(!text.contains("1.234,56"))
        #expect(!text.contains("example.com"))
        #expect(!text.contains("99887766"))
        #expect(text.contains("Failed for"))
    }

    @Test func describesAnErrorWithoutItsMessage() {
        let error = NSError(domain: "Test", code: 7, userInfo: [NSLocalizedDescriptionKey: "secret ES9121000418450200051332"])
        let description = ErrorLog.describe(error)
        #expect(description.contains("Test") && description.contains("7") && !description.contains("secret"))
    }

    @Test func writesRotatesAndClears() {
        let log = ErrorLog(directory: StoreTestSupport.tempDirectory(), maxBytes: 400, keepFiles: 2)
        #expect(log.isEmpty)
        for index in 0..<30 { log.record(.error, "import", "Row \(index) could not be parsed") }
        let text = log.readAll()
        #expect(text.contains("[ERROR] [import] Row 29"))
        #expect(!text.contains("Row 0 "))                                  // oldest rotated away
        let files = (try? FileManager.default.contentsOfDirectory(atPath: log.directory.path)) ?? []
        #expect(files.count <= 3)
        log.clear()
        #expect(log.isEmpty)
    }
}
