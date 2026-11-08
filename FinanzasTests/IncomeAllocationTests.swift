import Testing
import Foundation
import SwiftData
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Payroll budget month")
struct IncomeAllocationTests {
    @Test func payrollFundsNextMonthAndKeepsBankDate() {
        let salary = TestSupport.tx(2500, .income, .salary, 2026, 9, 28)
        let expense = TestSupport.tx(500, .expense, .housing, 2026, 10, 2)
        let october = TestSupport.date(2026, 10, 1)
        #expect(salary.date == TestSupport.date(2026, 9, 28))
        #expect(FinanceAnalytics.monthlyIncome([salary], month: salary.date) == 0)
        #expect(FinanceAnalytics.availableBalance([salary, expense], month: october) == 2000)
        #expect(FinanceAnalytics.cashBalance([salary, expense]) == 2000)
        #expect(ReportBuilder.make(period: .month(october), transactions: [salary, expense]).income == 2500)
        #expect(TransactionFilter(month: october, kind: .income).apply(to: [salary]).count == 1)
        #expect(FinanceAnalytics.incomeByCategory([salary], month: october).first?.amount == 2500)
        #expect(FinanceAnalytics.monthlyHistory([salary], months: 2, endingAt: october).last?.income == 2500)
        #expect(SafeToSpendAnalytics.input(transactions: [salary, expense], loans: [], recurring: [], savingsTarget: 0, today: october).availableThisMonth == 2000)
    }

    @Test func boundaryYearAndExceptions() {
        let salary = TestSupport.tx(2500, .income, .salary, 2026, 12, 25)
        #expect(Calendar.current.isDate(salary.accountingDate(), inSameMonthAs: TestSupport.date(2027, 1, 1)))
        let early = TestSupport.tx(2500, .income, .salary, 2026, 9, 24)
        #expect(early.accountingDate() == early.date)
        let pension = TestSupport.tx(2500, .income, .salary, 2026, 9, 28, merchant: "Pensión")
        #expect(pension.accountingDate() == pension.date)
        let transfer = TestSupport.tx(2500, .income, .salary, 2026, 9, 28, transfer: true)
        #expect(transfer.accountingDate() == transfer.date)
        let other = TestSupport.tx(25, .income, .other, 2026, 9, 28)
        #expect(other.accountingDate() == other.date)
    }

    @Test @MainActor func importedPayrollUsesNextMonth() throws {
        let store = try StoreTestSupport.memory()
        let item = ImportedTransaction(date: TestSupport.date(2026, 9, 28), originalDescription: "NOMINA SEPTIEMBRE", merchantName: "Empresa", amount: 2500, category: .salary, confidence: 1, fingerprint: "automatic-payroll")
        #expect(Calendar.current.isDate(item.accountingDate(), inSameMonthAs: TestSupport.date(2026, 10, 1)))
        _ = try ImportCommitService.commit([item], learnedRules: [], in: store.context)
        let tx = try #require(store.context.fetch(FetchDescriptor<FinanceTransaction>()).first)
        #expect(tx.date == item.date)
        #expect(tx.accountingDate() == item.accountingDate())
        #expect(tx.importFingerprint == item.fingerprint)
    }

    @Test @MainActor func overrideSurvivesEditingImportAndBackup() throws {
        let source = try StoreTestSupport.memory()
        var item = ImportedTransaction(date: TestSupport.date(2026, 9, 28), originalDescription: "NOMINA", merchantName: "Empresa", amount: 2500, category: .salary, confidence: 1, fingerprint: "payroll-test")
        item.allocationMonth = TestSupport.date(2026, 9, 1)
        _ = try ImportCommitService.commit([item], learnedRules: [], in: source.context)
        let tx = try #require(source.context.fetch(FetchDescriptor<FinanceTransaction>()).first)
        #expect(tx.allocationMonth == item.allocationMonth)
        #expect(tx.importFingerprint == item.fingerprint)
        var draft = TransactionDraft(tx)
        draft.note = "Edited"
        draft.apply(to: tx)
        #expect(tx.allocationMonth == item.allocationMonth)
        let data = try DataExportService.exportAll(from: source.context, defaults: StoreTestSupport.defaults())
        let target = try StoreTestSupport.memory()
        _ = try BackupRestoreService.restore(data, into: target.context, mode: .replace, defaults: StoreTestSupport.defaults())
        let restored = try #require(target.context.fetch(FetchDescriptor<FinanceTransaction>()).first)
        #expect(restored.allocationMonth == item.allocationMonth)
        let assignedMonth = try #require(item.allocationMonth)
        #expect(restored.accountingDate() == Calendar.current.startOfMonth(for: assignedMonth))
    }
}
