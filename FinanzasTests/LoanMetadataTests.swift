import Testing
import Foundation
import SwiftData
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

struct LoanMetadataTests {
    @Test func revolvingMetadataSurvivesBackup() throws {
        let source = try StoreTestSupport.memory()
        let loan = TestSupport.loan()
        loan.isRevolving = true
        loan.contractualMaturity = TestSupport.date(2028, 3, 31)
        loan.annualPercentageRate = 21.53
        loan.nextInterestReview = TestSupport.date(2027, 1, 31)
        loan.startDateConfirmed = false
        loan.nextPaymentConfirmed = false
        loan.originalPrincipalKnown = false
        loan.notes = "Bank simulation"
        source.context.insert(loan)
        try source.context.save()
        let data = try DataExportService.exportAll(from: source.context, defaults: StoreTestSupport.defaults())
        let target = try StoreTestSupport.memory()
        _ = try BackupRestoreService.restore(data, into: target.context, mode: .replace, defaults: StoreTestSupport.defaults())
        let result = try #require(target.context.fetch(FetchDescriptor<Loan>()).first)
        #expect(result.isRevolving && result.annualPercentageRate == 21.53)
        #expect(result.contractualMaturity == loan.contractualMaturity && result.nextInterestReview == loan.nextInterestReview)
        #expect(!result.startDateConfirmed && !result.nextPaymentConfirmed && !result.originalPrincipalKnown)
        #expect(result.notes == loan.notes)
        #expect(LoanAnalytics.balanceHistory(result, payments: []).isEmpty)
    }
    @Test func oldLoanBackupRemainsCompatible() throws {
        let loan = TestSupport.loan()
        let source = try StoreTestSupport.memory()
        source.context.insert(loan)
        let data = try DataExportService.exportAll(from: source.context, defaults: StoreTestSupport.defaults())
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var rows = try #require(object["loans"] as? [[String: Any]])
        for key in ["isRevolving", "contractualMaturity", "annualPercentageRate", "nextInterestReview", "startDateConfirmed", "nextPaymentConfirmed", "originalPrincipalKnown", "notes"] { rows[0].removeValue(forKey: key) }
        object["loans"] = rows
        let target = try StoreTestSupport.memory()
        _ = try BackupRestoreService.restore(JSONSerialization.data(withJSONObject: object), into: target.context, mode: .replace, defaults: StoreTestSupport.defaults())
        let result = try #require(target.context.fetch(FetchDescriptor<Loan>()).first)
        #expect(!result.isRevolving && result.startDateConfirmed && result.nextPaymentConfirmed && result.originalPrincipalKnown)
    }
}
