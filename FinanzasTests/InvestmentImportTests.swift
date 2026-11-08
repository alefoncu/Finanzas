import Foundation
import Testing
import SwiftData
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Investment statement import")
struct InvestmentImportTests {
    func parse(_ csv: String) throws -> InvestmentStatementPreview {
        let sheets = try BankStatementImportService.loadSheets(data: Data(csv.utf8), fileExtension: "csv")
        let table = try #require(ColumnDetector.buildTable(from: sheets[0]))
        return try InvestmentStatementImportService.parse(table: table, fileName: "example.csv")
    }

    @Test func stockCashAndInverseFX() throws {
        let preview = try parse("""
        Date,Ticker,Type,Quantity,Price per share,Total Amount,Currency,FX Rate
        2026-01-02T23:58:12.123Z,ABC,BUY,2,10,21,USD,1.25
        2026-01-02T23:59:12.123Z,,CASH TOP-UP,,,30,USD,1.25
        """)
        #expect(preview.kind == .securities)
        #expect(preview.activities.count == 2)
        #expect(preview.activities[0].price == 10.5)
        #expect(preview.activities[0].fxRate == 0.8)
        #expect(preview.activities[1].type == .deposit)
        #expect(preview.activities[0].date != preview.activities[1].date)
    }

    @Test func cryptoRewardsHaveUnknownValueAndPreciseUnits() throws {
        let preview = try parse("""
        Symbol,Type,Quantity,Price,Value,Fees,Date
        BTC,Compra,"0,00000013","77.216,07€","0,01€","0,00€","2 ene 2026, 13:15:53"
        SOL,Recompensa de staking,"0,00001234",,,,"30 sept 2026, 14:43:02"
        """)
        #expect(preview.activities.count == 2)
        #expect(preview.activities[0].quantity == 0.00000013)
        #expect(preview.activities[0].price == 77216.07)
        #expect(preview.activities[1].type == .deposit)
        #expect(!preview.activities[1].hasKnownAmount)
        #expect(preview.activities[1].amount == nil)
    }

    @Test func metalsAreUnitsAndCFDFeesAreSeparate() throws {
        let metals = try parse("""
        Tipo,Producto,Fecha de inicio,Fecha de finalización,Descripción,Importe,Comisión,Divisa,State,Saldo
        Cambio,Current,2026-01-02 10:00:00,2026-01-02 10:00:00,Silver,2.123456,0.001,XAG,COMPLETADO,2.123456
        """)
        #expect(metals.kind == .metals)
        #expect(metals.activities[0].symbol == "XAG")
        #expect(metals.activities[0].quantity == 2.123456)
        #expect(metals.activities[0].amount == nil)
        let cfd = try parse("""
        Date,Symbol,Type,Quantity,Price,Total Amount,Margin,Fees,Currency,FX Rate
        2026-01-02T10:00:00Z,ABC:CFD,BUY,1,10,10.5,2,0.5,USD,1.25
        2026-01-02T10:00:01Z,ABC:CFD,COMMISSION CHARGE,,,-0.5,,,USD,1.25
        """)
        #expect(cfd.activities[0].price == 10)
        #expect(cfd.activities[0].fees == 0)
        #expect(cfd.activities[1].type == .fee)
        #expect(cfd.activities[1].price == 0.5)
    }

    @Test @MainActor func replayDoesNotDuplicateOrCreateBankIncome() throws {
        let container = try ModelContainer(for: InvestmentPosition.self, InvestmentTransaction.self, FinanceTransaction.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let preview = try parse("""
        Date,Ticker,Type,Quantity,Price per share,Total Amount,Currency,FX Rate
        2026-01-02T10:00:00Z,ABC,BUY,2,10,20,EUR,1
        """)
        let first = try InvestmentStatementImportService.commit(preview, fileName: "example.csv", in: context)
        let second = try InvestmentStatementImportService.commit(preview, fileName: "example.csv", in: context)
        #expect(first.imported == 1)
        #expect(second.imported == 0)
        #expect(second.duplicatesIgnored == 1)
        #expect(try context.fetchCount(FetchDescriptor<FinanceTransaction>()) == 0)
        let position = try #require(context.fetch(FetchDescriptor<InvestmentPosition>()).first)
        #expect(position.isIncompleteHistory)
        #expect(!position.hasCompleteValuation)
    }

    @Test func bbvaEnglishReasonAndReturnedBizum() throws {
        let bbva = try Fixtures.parse("""
        Date,Reason,Movement,Amount,Currency
        02/01/2026,Shop Example,Card payment,-10,EUR
        """)
        #expect(bbva.result.transactions.first?.originalDescription.contains("Shop Example") == true)
        let revolut = try Fixtures.parse("""
        Tipo,Producto,Fecha de inicio,Fecha de finalización,Descripción,Importe,Comisión,Divisa,State,Saldo
        Recargas,Current,2026-01-02 10:00:00,2026-01-02 10:00:00,Bizum,10,0,EUR,COMPLETADO,10
        Pago con tarjeta,Current,2026-01-02 10:00:00,2026-01-02 10:00:00,Shop,-10,0,EUR,DEVUELTO,10
        """)
        #expect(revolut.result.transactions.count == 1)
        #expect(revolut.result.transactions[0].isInternalTransfer == false)
    }
}

@Suite("Local extract verification")
struct LocalExtractVerification {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["FINANZAS_STATEMENTS_DIR"] != nil))
    @MainActor func realFormatsAndPreviousImports() throws {
        let root = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["FINANZAS_STATEMENTS_DIR"]))
        let container = try SchemaRegistry.makeContainer(inMemory: true)
        let context = ModelContext(container)
        if let backup = ProcessInfo.processInfo.environment["FINANZAS_VERIFY_BACKUP"] {
            try BackupRestoreService.restore(Data(contentsOf: URL(fileURLWithPath: backup)), into: context, mode: .merge, restorePreferences: false)
        }
        let investments = try context.fetch(FetchDescriptor<InvestmentTransaction>())
        for (name, count) in [("Movimientos bolsa.csv", 33), ("CFD Revolut.csv", 40), ("Cripto Revolut.csv", 613), ("Comodities revolut.csv", 5)] {
            let sheets = try BankStatementImportService.loadSheets(from: root.appending(path: name))
            let table = try #require(ColumnDetector.buildTable(from: sheets[0]))
            let preview = try InvestmentStatementImportService.parse(table: table, fileName: name)
            #expect(preview.activities.count == count)
            #expect(preview.skipped == 0)
            if !investments.isEmpty {
                let checked = InvestmentStatementImportService.markDuplicates(preview, fileName: name, existing: investments)
                let newActivities = checked.activities.filter { !$0.isDuplicate }.count
                #expect(newActivities == 0)
            }
        }
        let stored = try ImportCommitService.loadContext(context)
        for (name, count) in [("Cuenta 1 bbva.xlsx", 165), ("Cuenta 2 bbva.xlsx", 47), ("Tarjeta bbva.xlsx", 61), ("Revolut.csv", 1083)] {
            let sheets = try BankStatementImportService.loadSheets(from: root.appending(path: name))
            let table = try #require(ColumnDetector.buildTable(from: sheets[0]))
            var options = ParseOptions()
            options.bankName = StatementBankDetector.detect(table: table, fileName: name)
            options.existingFingerprints = stored.fingerprints; options.storedMovements = stored.stored
            let result = try BankStatementImportService.parse(table: table, mapping: ColumnDetector.detectMapping(for: table), options: options)
            #expect(result.transactions.filter { !$0.fingerprint.hasSuffix(":fee") }.count == count)
            if !stored.stored.isEmpty {
                // Aggregate checks only: never print financial rows in the test output.
                let newRows = result.transactions.filter { !$0.isDuplicate }
                let newMovements = newRows.count
                #expect(newMovements == 0)
            }
        }
    }
}

@Suite("Imported history integrity")
struct ImportedHistoryIntegrity {
    @Test func transferFeeIsExpenseAndPrincipalIsNeutral() throws {
        let parsed = try Fixtures.parse("""
        Type,Product,Started Date,Completed Date,Description,Amount,Fee,Currency,State,Balance
        TRANSFER,Current,2026-09-05 10:00:00,2026-09-05 10:00:01,To investment account,-100,1,EUR,COMPLETED,0
        """, bank: "Revolut")
        let summary = ImportSummary.make(fileName: "example.csv", parsed.result.transactions)
        #expect(summary.expenses == 1)
        #expect(summary.income == 0)
        #expect(summary.transferVolume == 100)
    }
    @Test @MainActor func backupPreservesHistoryMetadata() throws {
        let store = try StoreTestSupport.memory()
        let position = InvestmentPosition(symbol: "ABC", name: "ABC", assetType: .other, quantity: 0, averagePurchasePrice: 0, currentPrice: 0)
        position.isIncompleteHistory = true
        store.context.insert(position)
        let tx = InvestmentTransaction(positionID: position.id, symbol: "ABC", date: Date(), type: .deposit, quantity: 0.00001234, price: 0, currencyCode: "EUR", fxRateToEUR: 1)
        tx.importFingerprint = "example-ledger-row"; tx.hasKnownAmount = false; tx.originalTypeRawValue = "Recompensa de staking"
        store.context.insert(tx); try store.context.save()
        let backup = try DataExportService.exportAll(from: store.context, defaults: StoreTestSupport.defaults())
        let second = try StoreTestSupport.memory()
        try BackupRestoreService.restore(backup, into: second.context, mode: .merge, restorePreferences: false)
        let restored = try #require(second.context.fetch(FetchDescriptor<InvestmentTransaction>()).first)
        let holding = try #require(second.context.fetch(FetchDescriptor<InvestmentPosition>()).first)
        #expect(holding.isIncompleteHistory)
        #expect(restored.importFingerprint == tx.importFingerprint)
        #expect(restored.originalTypeRawValue == tx.originalTypeRawValue)
        #expect(!restored.hasKnownAmount)
    }
}

@Suite("Crypto holdings")
struct CryptoHoldingsTests {
    @Test func rewardsAndStakingAreNotDoubleCounted() {
        let buy = InvestmentTransaction(positionID: nil, symbol: "SOL", date: Date(), type: .buy, quantity: 1, price: 70, currencyCode: "EUR", fxRateToEUR: 1, notes: "Cripto")
        let staking = InvestmentTransaction(positionID: nil, symbol: "SOL", date: Date(), type: .deposit, quantity: 1, price: 70, currencyCode: "EUR", fxRateToEUR: 1, notes: "Cripto")
        staking.originalTypeRawValue = "Staking"
        let reward = InvestmentTransaction(positionID: nil, symbol: "SOL", date: Date(), type: .deposit, quantity: 0, price: 0, currencyCode: "EUR", fxRateToEUR: 1, notes: "Cripto\nTipo original: Recompensa de staking. Unidades: 0.000314.")
        let result = CryptoHoldings.derive(positions: [], transactions: [buy, staking, reward])
        #expect(result.count == 1)
        #expect(abs(result[0].quantity - 1.000314) < 1e-12)
        #expect(result[0].currency == "EUR")
    }

    @Test func dollarQuoteIsNotRelabelledAsEuros() {
        let position = InvestmentPosition(symbol: "XRP", name: "XRP · historial importado", assetType: .other, quantity: 0, averagePurchasePrice: 0, currentPrice: 1.43)
        let buy = InvestmentTransaction(positionID: position.id, symbol: "XRP", date: Date(), type: .buy, quantity: 21, price: 1.43, currencyCode: "USD", fxRateToEUR: 0, notes: "Cripto")
        let result = CryptoHoldings.derive(positions: [position], transactions: [buy])
        #expect(result[0].currency == "USD")
        #expect(result[0].value == 21 * 1.43)
    }
}
