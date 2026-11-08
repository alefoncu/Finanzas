import Testing
import Foundation
import SwiftData
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Budget carry-over and warnings")
struct BudgetRolloverTests {
    private func budget(_ limit: Double, from month: Int, carries: Bool, category: FinanceCategory = .leisure) -> Budget {
        Budget(category: category, monthlyLimit: limit, month: TestSupport.date(2026, month, 1), carriesOver: carries)
    }

    @Test func unspentMoneyIsAddedToTheNextMonth() throws {
        // 100 a month, carrying over. July: spent 40 → 60 left. August: limit 160, spent 100 → 60 left. September: limit 160.
        let budgets = [budget(100, from: 7, carries: true)]
        let txs = [TestSupport.tx(40, .expense, .leisure, 2026, 7, 5), TestSupport.tx(100, .expense, .leisure, 2026, 8, 5), TestSupport.tx(30, .expense, .leisure, 2026, 9, 5)]
        let august = try #require(FinanceAnalytics.budgetProgress(budgets: budgets, transactions: txs, month: TestSupport.date(2026, 8, 15)).first)
        #expect(august.carriedOver == 60 && august.limit == 160 && august.baseLimit == 100)
        let september = try #require(FinanceAnalytics.budgetProgress(budgets: budgets, transactions: txs, month: TestSupport.date(2026, 9, 15)).first)
        #expect(september.carriedOver == 60 && september.limit == 160)
        #expect(september.remaining == 130)
    }

    @Test func overspendingDoesNotCarryDebtForward() throws {
        let budgets = [budget(100, from: 7, carries: true)]
        let txs = [TestSupport.tx(250, .expense, .leisure, 2026, 7, 5)]
        let august = try #require(FinanceAnalytics.budgetProgress(budgets: budgets, transactions: txs, month: TestSupport.date(2026, 8, 15)).first)
        #expect(august.carriedOver == 0 && august.limit == 100)
    }

    @Test func withoutTheOptionNothingCarries() throws {
        let budgets = [budget(100, from: 7, carries: false)]
        let august = try #require(FinanceAnalytics.budgetProgress(budgets: budgets, transactions: [], month: TestSupport.date(2026, 8, 15)).first)
        #expect(august.carriedOver == 0 && august.limit == 100)
    }

    @Test func theChainRestartsWhenTheBudgetStopsCarrying() throws {
        // July carries over; August switches the option off, so September starts clean.
        let budgets = [budget(100, from: 7, carries: true), budget(100, from: 8, carries: false)]
        let september = try #require(FinanceAnalytics.budgetProgress(budgets: budgets, transactions: [], month: TestSupport.date(2026, 9, 15)).first)
        #expect(september.carriedOver == 0)
        // Switching it back on starts from that month, not from July's unspent money.
        let again = budgets + [budget(100, from: 9, carries: true)]
        let october = try #require(FinanceAnalytics.budgetProgress(budgets: again, transactions: [], month: TestSupport.date(2026, 10, 15)).first)
        #expect(october.carriedOver == 100)
    }

    @Test func aBudgetThatOnlyStartsNowHasNothingToCarry() throws {
        let budgets = [budget(100, from: 10, carries: true)]
        let october = try #require(FinanceAnalytics.budgetProgress(budgets: budgets, transactions: [], month: TestSupport.date(2026, 10, 15)).first)
        #expect(october.carriedOver == 0)
    }

    @Test func nearLimitIsFlaggedBeforeTheBudgetIsOverrun() {
        #expect(BudgetProgress(category: .leisure, spent: 85, limit: 100).isNearLimit)
        #expect(!BudgetProgress(category: .leisure, spent: 60, limit: 100).isNearLimit)
        #expect(!BudgetProgress(category: .leisure, spent: 120, limit: 100).isNearLimit)   // over is a different state
        #expect(!BudgetProgress(category: .leisure, spent: 5, limit: 0).isNearLimit)
    }

    @Test func insightSaysHowMuchIsLeftWhenCloseToTheLimit() {
        let budgets = [budget(100, from: 1, carries: false)]
        let txs = [TestSupport.tx(85, .expense, .leisure, 2026, 10, 5)]
        let insights = InsightsEngine.generate(transactions: txs, budgets: budgets, loanPayments: [], netWorth: NetWorthAnalytics.summary(cash: 0, positions: [], loans: []),
                                               safeToSpend: nil, recurringCandidates: [], now: TestSupport.date(2026, 10, 12))
        let item = insights.first { $0.id.hasPrefix("budget-") }
        #expect(item != nil && item?.tone == .attention)
        #expect(item?.text.contains("15") == true)
    }

    @Test @MainActor func settingALimitKeepsTheCarryChoiceAndBackupsKeepIt() throws {
        let source = try StoreTestSupport.memory()
        let existing = [budget(100, from: 7, carries: true)]
        existing.forEach(source.context.insert)
        // Editing only the number keeps what the budget does with unspent money.
        BudgetEditing.setLimit(category: .leisure, limit: 120, month: TestSupport.date(2026, 9, 10), existing: existing, context: source.context)
        let all = try source.context.fetch(FetchDescriptor<Budget>())
        #expect(all.count == 2 && all.allSatisfy(\.carriesOver))
        try source.context.save()

        let exported = try DataExportService.exportAll(from: source.context, defaults: StoreTestSupport.defaults())
        let target = try StoreTestSupport.memory()
        _ = try BackupRestoreService.restore(exported, into: target.context, mode: .replace, defaults: StoreTestSupport.defaults())
        let restored = try target.context.fetch(FetchDescriptor<Budget>())
        #expect(restored.count == 2 && restored.allSatisfy(\.carriesOver))
    }

    @Test func oldBackupsWithoutTheFieldStillLoad() throws {
        let json = #"{"category":"leisure","monthlyLimit":50,"month":0}"#
        let dto = try JSONDecoder().decode(ExportBundle.BudgetDTO.self, from: Data(json.utf8))
        #expect(dto.carriesOver == nil)
    }
}
