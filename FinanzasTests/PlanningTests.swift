import Foundation
import SwiftData
import Testing
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Planning calculations and persistence")
struct PlanningTests {
    let now = TestSupport.date(2026, 10, 19)
    var calendar: Calendar { Calendar.current }

    private func loan(_ balance: Double, rate: Double, payment: Double) -> Loan {
        Loan(name: "Loan", lender: "Bank", originalPrincipal: balance, currentBalance: balance,
             annualInterestRate: rate, monthlyPayment: payment, startDate: now, termMonths: 60, nextPaymentDate: now)
    }
    private var confirmed: DebtPlanSettings {
        var settings = DebtPlanSettings(); settings.assumptionsConfirmed = true; return settings
    }

    @Test func freedPaymentsAndSameMonthRemainderAreReused() throws {
        let small = loan(50, rate: 0, payment: 100)
        let large = loan(500, rate: 0, payment: 100)
        var settings = confirmed; settings.extraMonthly = 0
        let result = DebtPayoffPlanner.simulate([small, large], settings: settings, strategy: .snowball, now: now)
        #expect(result.isComplete && result.rows.count == 3)
        #expect(result.rows[0].payments[large.id] == 150)
        #expect(result.rows[1].paid == 200 && result.rows[2].paid == 150)
        #expect(result.rows.reduce(0) { $0 + $1.paid } == 550)
        #expect(result.payoffOrder == [small.id, large.id])
    }

    @Test func avalancheAndHybridHaveExplicitDifferentOrders() {
        let small = loan(200, rate: 2, payment: 20)
        let expensive = loan(2000, rate: 25, payment: 60)
        var settings = confirmed; settings.extraMonthly = 150; settings.hybridThreshold = 300
        let avalanche = DebtPayoffPlanner.simulate([small, expensive], settings: settings, strategy: .avalanche, now: now)
        let snowball = DebtPayoffPlanner.simulate([small, expensive], settings: settings, strategy: .snowball, now: now)
        let hybrid = DebtPayoffPlanner.simulate([small, expensive], settings: settings, strategy: .hybrid, now: now)
        #expect(avalanche.isComplete && snowball.isComplete && hybrid.isComplete)
        #expect(avalanche.totalCost <= snowball.totalCost)
        #expect(snowball.payoffOrder.first == small.id && hybrid.payoffOrder.first == small.id)
        #expect(avalanche.rows.allSatisfy { $0.paid <= 230.001 })
    }

    @Test func feesStayInsideTheCommonBudget() {
        var settings = confirmed; settings.extraMonthly = 100; settings.extraFeePercent = 10
        let result = DebtPayoffPlanner.simulate([loan(1000, rate: 0, payment: 100)], settings: settings, strategy: .avalanche, now: now)
        #expect(result.isComplete && result.fees > 0)
        #expect(result.rows.allSatisfy { $0.paid <= 200.001 })
        #expect(abs(result.rows.reduce(0) { $0 + $1.paid } - 1000 - result.fees) < 0.001)
    }

    @Test func invalidNonAmortizingAndLimitedScenariosDoNotClaimCompletion() {
        let debt = loan(1000, rate: 24, payment: 10)
        var settings = confirmed; settings.extraMonthly = 0
        #expect(!DebtPayoffPlanner.simulate([debt], settings: settings, strategy: .avalanche).isComplete)
        settings.assumptionsConfirmed = false
        #expect(DebtPayoffPlanner.simulate([debt], settings: settings, strategy: .avalanche).rows.isEmpty)
        settings = confirmed
        #expect(!DebtPayoffPlanner.simulate([loan(1000, rate: 1, payment: 50)], settings: settings, strategy: .snowball, maxMonths: 1).isComplete)
        settings.extraMonthly = .infinity
        #expect(DebtPayoffPlanner.simulate([debt], settings: settings, strategy: .snowball).error != nil)
    }

    @Test func finalCentAndExcludedDebtsDoNotProducePhantomPayments() {
        let excluded = loan(900, rate: 90, payment: 1)
        let included = loan(100.01, rate: 0, payment: 100)
        var settings = confirmed; settings.extraMonthly = 0; settings.excludedIDs = [excluded.id]
        let result = DebtPayoffPlanner.simulate([included, excluded], settings: settings, strategy: .hybrid, now: now)
        #expect(result.rows.count == 2 && result.rows.last?.paid == 0.01)
        #expect(result.isComplete && result.payoffOrder == [included.id])
    }

    @Test func spendingSignalsAreNetOfRefundsAndIgnoreOwnTransfers() throws {
        let txs = [
            TestSupport.tx(20, .expense, .subscriptions, 2026, 10, 1, merchant: "Netflix"),
            TestSupport.tx(5, .income, .subscriptions, 2026, 10, 5, merchant: "Netflix"),
            TestSupport.tx(999, .expense, .subscriptions, 2026, 10, 6, transfer: true, merchant: "Netflix"),
            TestSupport.tx(100, .expense, .subscriptions, 2026, 11, 1, merchant: "Netflix")
        ]
        let found = SpendingOpportunityAnalytics.opportunities(txs, recurring: [], now: now)
        let opportunity = try #require(found.first)
        #expect(found.count == 1 && opportunity.baseline == 15 && opportunity.evidence.count == 2)
    }

    @Test func smallRepeatedPurchasesCreateOneMerchantOpportunity() {
        let txs = (1...5).map { TestSupport.tx(8, .expense, .eatingOut, 2026, 10, $0, merchant: "Coffee shop") }
        let found = SpendingOpportunityAnalytics.opportunities(txs, recurring: [], now: now)
        #expect(found.count == 1 && found.first?.baseline == 40)
    }

    @Test func partialRefundsFromAmountGroupedMerchantsReduceTheOpportunity() throws {
        let txs = [TestSupport.tx(20, .expense, .subscriptions, 2026, 10, 1, merchant: "Apple"),
                   TestSupport.tx(5, .income, .subscriptions, 2026, 10, 3, merchant: "Apple")]
        let found = SpendingOpportunityAnalytics.opportunities(txs, recurring: [], now: now)
        #expect(found.count == 1 && found.first?.baseline == 15)
    }

    @Test func thirtyDayReviewUsesOnlyItsWindowAndNetSpending() {
        let action = SpendingAction(id: "CAFE", name: "Cafe", merchantKey: "CAFE", baseline: 300, target: 150, startedAt: TestSupport.date(2026, 10, 1))
        let txs = [TestSupport.tx(20, .expense, .eatingOut, 2026, 10, 2, merchant: "Cafe"),
                   TestSupport.tx(5, .income, .eatingOut, 2026, 10, 3, merchant: "Cafe"),
                   TestSupport.tx(100, .expense, .eatingOut, 2026, 11, 2, merchant: "Cafe")]
        let follow = SpendingOpportunityAnalytics.followUp(action, transactions: txs, now: TestSupport.date(2026, 11, 5))
        #expect(follow.spent == 15 && follow.isFinished && follow.daysElapsed == 30)
        #expect(follow.reductionToDate == 285)
        #expect(SpendingOpportunityAnalytics.followUp(action, transactions: txs, now: TestSupport.date(2026, 9, 29)).daysElapsed == 0)
    }

    @Test func incomeSourcesMergeConfirmedPayersWithoutIncludingTransfersOrRefunds() throws {
        let txs = [TestSupport.tx(1000, .income, .salary, 2026, 9, 1, merchant: "Employer A"),
                   TestSupport.tx(200, .income, .salary, 2026, 8, 1, merchant: "Employer B"),
                   TestSupport.tx(900, .income, .transfers, 2026, 9, 2, transfer: true, merchant: "Own account"),
                   TestSupport.tx(99, .income, .shopping, 2026, 9, 3, merchant: "Refund")]
        let rules = [IncomeSourceRule(merchantKey: "EMPLOYER A", name: "Work"), IncomeSourceRule(merchantKey: "EMPLOYER B", name: "Work")]
        let sources = IncomeSourceAnalytics.sources(txs, rules: rules, now: now)
        let source = try #require(sources.first)
        #expect(sources.count == 1 && source.confirmed && source.total == 1200 && source.share == 1)
        #expect(source.monthsWithIncome == 2)
    }

    @Test func lateSalaryUsesBudgetMonthForIncomeSources() {
        let salary = TestSupport.tx(1000, .income, .salary, 2026, 9, 28, merchant: "Employer")
        #expect(IncomeSourceAnalytics.sources([salary], rules: [], now: now).isEmpty)
    }

    @Test func aSharedSavingsPoolIsNeverAllocatedTwice() {
        let first = SavingsGoal(name: "Trip", targetAmount: 200)
        let second = SavingsGoal(name: "Home", targetAmount: 500)
        var plan = SavingsPlan(); plan.essentialMonthly = 100; plan.coverageMonths = 1
        plan.emergencySaved = 50; plan.monthlyContribution = 300; plan.goalPriority = [second.id, first.id]
        let allocations = SavingsPlanAnalytics.allocations(plan, goals: [first, second], contributions: [], now: now)
        #expect(allocations.map(\.amount) == [50, 250])
        #expect(allocations.map(\.id).last == second.id)
        #expect(allocations.reduce(0) { $0 + $1.amount } == 300)
    }

    @Test func linkedEmergencyGoalOverridesManualBalanceAndIsNotAllocatedAgain() {
        let goal = SavingsGoal(name: "Emergency", targetAmount: 100, startingAmount: 50)
        var plan = SavingsPlan(); plan.essentialMonthly = 100; plan.coverageMonths = 1
        plan.goalID = goal.id; plan.emergencySaved = 999; plan.monthlyContribution = 200
        #expect(SavingsPlanAnalytics.saved(plan, goals: [goal], contributions: [], now: now) == 50)
        #expect(SavingsPlanAnalytics.allocations(plan, goals: [goal], contributions: [], now: now).map(\.amount) == [50])
    }

    @Test func manualAllocationsDoNotCreateCashOrDuplicateTheSavingsReserve() {
        let goal = SavingsGoal(name: "Fund", targetAmount: 1000)
        let contributions = [GoalContribution(goalID: goal.id, amount: 200, date: TestSupport.date(2026, 10, 2))]
        let transactions = [TestSupport.tx(1000, .income, .salary, 2026, 10, 1), TestSupport.tx(50, .expense, .savings, 2026, 10, 2)]
        let input = SafeToSpendAnalytics.input(transactions: transactions, loans: [], recurring: [], savingsTarget: 200, today: now, contributions: contributions)
        let result = SafeToSpendAnalytics.compute(input)
        #expect(input.savedThisMonth == 50 && result.remainingSavingsTarget == 150)
        #expect(result.spendablePool == 800)
        #expect(FinanceAnalytics.cashBalance(transactions) == 950)
        #expect(SavingsPlanAnalytics.remainingReserve(target: 100, savedExpense: 0, contributions: contributions, month: now) == 200)
    }

    @Test func savingsScenariosAvoidDivisionByZeroAndDoNotAssumeInvestmentReturns() {
        var plan = SavingsPlan(); plan.essentialMonthly = 1000; plan.coverageMonths = 3; plan.monthlyContribution = 100
        let scenarios = SavingsPlanAnalytics.scenarios(plan, saved: 0, income: 1500, expenses: 1300)
        #expect(scenarios.map(\.months) == [60, 30, 20])
        #expect(scenarios.map(\.margin) == [150, 100, 50])
        plan.monthlyContribution = 0
        #expect(SavingsPlanAnalytics.scenarios(plan, saved: 0, income: 0, expenses: 0).allSatisfy { $0.months == nil })
    }

    @Test func planningRoundTripMergeAndDeleteKeepAllDocumentTypes() throws {
        let source = try StoreTestSupport.memory()
        var project = SideProject(); project.name = "Experiment"; project.budget = 100
        let action = SpendingAction(id: "CAFE", name: "Cafe", merchantKey: "CAFE", baseline: 100, target: 50, startedAt: now)
        try PlanningStore.save(project, key: project.id.uuidString, in: source.context)
        try PlanningStore.save(action, key: action.id, in: source.context)
        try PlanningStore.save(SavingsPlan(), in: source.context)
        try PlanningStore.save(SalaryPreparation(), in: source.context)
        try PlanningStore.save(confirmed, in: source.context)
        try PlanningStore.save(IncomeSourceRule(merchantKey: "WORK", name: "Work"), key: "WORK", in: source.context)
        let data = try DataExportService.exportAll(from: source.context, defaults: StoreTestSupport.defaults())
        #expect(try BackupRestoreService.inspect(data).planning == 6)
        let target = try StoreTestSupport.memory()
        #expect(try BackupRestoreService.restore(data, into: target.context, mode: .replace).planning == 6)
        #expect(try BackupRestoreService.restore(data, into: target.context, mode: .merge).planning == 0)
        let records = try target.context.fetch(FetchDescriptor<PlanningRecord>())
        let restored = try #require(PlanningStore.values(records, as: SideProject.self).first)
        #expect(restored.name == "Experiment" && restored.budget == 100)
        try DataExportService.deleteAllData(in: target.context)
        #expect(try target.context.fetchCount(FetchDescriptor<PlanningRecord>()) == 0)
    }

    @Test func malformedPlanningBackupCannotWipeExistingRecords() throws {
        let store = try StoreTestSupport.memory()
        store.context.insert(TestSupport.tx(30, .expense, .shopping)); try store.context.save()
        var bundle = ExportBundle()
        bundle.planning = [.init(id: UUID(), kind: "savings", key: "main", payload: Data("broken".utf8), updatedAt: now)]
        let data = try DataExportService.encoder.encode(bundle)
        #expect(throws: (any Error).self) { try BackupRestoreService.restore(data, into: store.context, mode: .replace) }
        #expect(try store.context.fetchCount(FetchDescriptor<FinanceTransaction>()) == 1)
    }

    @Test func olderBackupsDecodeWithoutPlanning() throws {
        let data = Data("{\"version\":3,\"transactions\":[]}".utf8)
        #expect(try BackupRestoreService.decode(data).planning.isEmpty)
    }

    @Test func batchSourceChangesValidateBeforeWritingAnyPayer() throws {
        let store = try StoreTestSupport.memory()
        try PlanningStore.save(IncomeSourceRule(merchantKey: "A", name: "Original"), key: "A", in: store.context)
        let edits = [("A", IncomeSourceRule(merchantKey: "A", name: "Changed")),
                     ("B", IncomeSourceRule(merchantKey: "B", name: "  "))]
        #expect(throws: (any Error).self) { try PlanningStore.saveBatch(edits, in: store.context) }
        let records = try store.context.fetch(FetchDescriptor<PlanningRecord>())
        #expect(records.count == 1)
        #expect(try PlanningStore.value(records, key: "A", as: IncomeSourceRule.self)?.name == "Original")
    }

    @Test func mismatchedPlanningIdentityCannotBeSavedOrRestored() throws {
        let store = try StoreTestSupport.memory()
        #expect(throws: (any Error).self) { try PlanningStore.save(IncomeSourceRule(merchantKey: "A", name: "Work"), key: "B", in: store.context) }
        #expect(try store.context.fetchCount(FetchDescriptor<PlanningRecord>()) == 0)
    }

    @Test func duplicateLoanIDsAreRejectedWithoutCrashing() {
        let first = loan(500, rate: 10, payment: 50)
        let second = loan(200, rate: 5, payment: 20); second.id = first.id
        #expect(DebtPayoffPlanner.simulate([first, second], settings: confirmed, strategy: .avalanche).error != nil)
    }

    @Test func restartedActionUsesFreshSpendingAndBeginsTomorrow() {
        let action = SpendingAction(id: "CAFE", name: "Cafe", merchantKey: "CAFE", baseline: 200, target: 100, startedAt: TestSupport.date(2026, 1, 1), status: "dismissed")
        let restarted = SpendingOpportunityAnalytics.restart(action, transactions: [TestSupport.tx(20, .expense, .eatingOut, 2026, 10, 5, merchant: "Cafe")], now: now)
        #expect(restarted.baseline == 20 && restarted.target == 20 && restarted.status == "active")
        #expect(calendar.isDate(restarted.startedAt, inSameDayAs: TestSupport.date(2026, 10, 20)))
    }

    @Test func unknownPayloadVersionCannotBeOverwritten() throws {
        let store = try StoreTestSupport.memory()
        let record = PlanningRecord(kind: "savings", key: "main", payload: Data("{\"version\":999,\"value\":{}}".utf8))
        store.context.insert(record); try store.context.save()
        #expect(throws: (any Error).self) { try PlanningStore.save(SavingsPlan(), in: store.context) }
        #expect(String(data: record.payload, encoding: .utf8)?.contains("999") == true)
    }

    @Test func planningOnlyStoresReceiveAutomaticBackups() throws {
        let store = try StoreTestSupport.memory()
        try PlanningStore.save(SalaryPreparation(), in: store.context)
        let service = AutoBackupService(folder: StoreTestSupport.tempDirectory(), defaults: StoreTestSupport.defaults())
        let file = try #require(try service.backupIfDue(from: store.context, now: now))
        #expect(try BackupRestoreService.inspect(Data(contentsOf: file.url)).planning == 1)
    }

    @Test func localRemindersContainNoFinancialAmounts() {
        var plan = SavingsPlan(); plan.monthlyContribution = 123.45; plan.reminder = true; plan.day = 20
        let action = SpendingAction(id: "CAFE", name: "Cafe", merchantKey: "CAFE", baseline: 300, target: 200, startedAt: TestSupport.date(2026, 9, 20))
        let reminders = NotificationPlanner.plan(budgets: [], loans: [], recurring: [], transactions: [], preferences: NotificationPreferences(), delivered: [], now: now, savingsPlan: plan, spendingActions: [action])
        #expect(reminders.count == 2)
        #expect(reminders.allSatisfy { !$0.body.contains("123") && !$0.body.contains("300") && !$0.body.contains("200") })
        let delivered = Set(reminders.map(\.id))
        #expect(NotificationPlanner.plan(budgets: [], loans: [], recurring: [], transactions: [], preferences: NotificationPreferences(), delivered: delivered, now: now, savingsPlan: plan, spendingActions: [action]).isEmpty)
    }

    @Test func projectMarginAndSalaryScriptsUseOnlyEnteredValues() {
        var project = SideProject(); project.name = "Test"; project.price = 50; project.unitCost = 20; project.budget = 100
        #expect(IncomeGrowthTemplates.breakEvenUnits(project) == 4)
        project.unitCost = 60
        #expect(IncomeGrowthTemplates.breakEvenUnits(project) == nil)
        var salary = SalaryPreparation(); salary.role = "Engineer"; salary.achievements = "Reduced costs"; salary.scriptOverrides = ["My edited script"]
        let scripts = IncomeGrowthTemplates.salary(salary)
        #expect(scripts.count == 3 && scripts[0].text == "My edited script")
        #expect(scripts[1].text.contains("Engineer"))
    }
}
