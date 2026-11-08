import Foundation
import Testing
import SwiftData
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Video financial planning scenarios")
struct FinancialIndependenceTests {
    var example: FinancialIndependencePlan {
        var plan = FinancialIndependencePlan(); plan.monthlyIncome = 1300; return plan
    }
    let now = TestSupport.date(2026, 10, 19)

    @Test func theFiveVideoNumbersAreReproducedWithoutAClaimOfYield() throws {
        let plan = example
        try plan.validate()
        let budget = FinancialIndependenceAnalytics.budget(plan)
        #expect(budget.needs == 650 && budget.wants == 390 && budget.saving == 260)
        #expect(plan.emergencyTarget == 3900)
        #expect(FinancialIndependenceAnalytics.targetCapital(monthlyIncome: plan.targetIncome, withdrawalPercent: 4) == 390000)
        #expect(plan.annualReturnPercent == 0)
    }

    @Test func percentagesConserveEveryCentEvenForTinyIncomes() {
        for income in [0.01, 0.03, 100.01, 1300.99] {
            var plan = example; plan.monthlyIncome = income
            for (needs, wants, saving) in [(50.0, 30.0, 20.0), (50, 50, 0), (0, 0, 100), (33.33, 33.33, 33.34)] {
                plan.needsPercent = needs; plan.wantsPercent = wants; plan.savingPercent = saving
                let output = FinancialIndependenceAnalytics.budget(plan)
                #expect(abs(output.needs + output.wants + output.saving - income) < 0.00001)
                #expect(min(output.needs, output.wants, output.saving) >= 0)
            }
        }
    }

    @Test func invalidRatesAndPercentageTotalsAreRejected() {
        var plan = example; plan.savingPercent = 50
        #expect(throws: (any Error).self) { try plan.validate() }
        plan = example; plan.withdrawalPercent = 0
        #expect(throws: (any Error).self) { try plan.validate() }
        plan = example; plan.annualReturnPercent = -100
        #expect(FinancialIndependenceAnalytics.project(plan).points.isEmpty)
        plan = example; plan.annualFeePercent = .nan
        #expect(throws: (any Error).self) { try plan.validate() }
        #expect(FinancialIndependenceAnalytics.targetCapital(monthlyIncome: 1300, withdrawalPercent: 0) == nil)
    }

    @Test func zeroReturnUsesContributionsOnlyAndFillsTheReserveOnce() throws {
        var plan = example; plan.horizonYears = 2
        let result = FinancialIndependenceAnalytics.project(plan)
        let last = try #require(result.points.last)
        #expect(result.error == nil && result.reachedMonth == nil)
        #expect(last.emergencyBalance == 3900 && last.capital == 2340)
        #expect(last.investedContributions == last.capital)
        #expect(last.emergencyBalance + last.capital == 24 * 260)
    }

    @Test func aPartialFinalReserveContributionLeavesTheRemainderForInvestment() throws {
        var plan = example; plan.emergencySaved = 3890; plan.horizonYears = 1
        let result = FinancialIndependenceAnalytics.project(plan)
        let last = try #require(result.points.last)
        #expect(last.emergencyBalance == 3900 && last.capital == 3110)
    }

    @Test func emergencyBalancesAndSalaryOrExpenseBasesAreDistinct() {
        var plan = example; plan.essentialMonthlyExpenses = 600; plan.emergencyBasedOnSalary = false
        #expect(plan.emergencyTarget == 1800)
        plan.emergencySaved = 1800; plan.investedCapital = 500
        let first = FinancialIndependenceAnalytics.project(plan).points.first
        #expect(first?.capital == 500 && first?.emergencyBalance == 1800)
    }

    @Test func annualCompoundingInflationAndFeesHaveIndependentEffects() throws {
        var plan = example; plan.savingPercent = 0; plan.needsPercent = 50; plan.wantsPercent = 50
        plan.emergencyFirst = false; plan.investedCapital = 10000; plan.annualReturnPercent = 10
        plan.annualFeePercent = 1; plan.inflationPercent = 2; plan.horizonYears = 1
        let last = try #require(FinancialIndependenceAnalytics.project(plan).points.last)
        #expect(abs(last.capital - 10890) < 0.001)
        #expect(abs(last.realCapital - 10890 / 1.02) < 0.001)
        #expect(last.investedContributions == 10000)
    }

    @Test func lossScenariosAreSupportedAndNeverGuaranteedToReachTheTarget() throws {
        var plan = example; plan.annualReturnPercent = -20; plan.investedCapital = 10000
        plan.savingPercent = 0; plan.needsPercent = 50; plan.wantsPercent = 50; plan.horizonYears = 1
        let projection = FinancialIndependenceAnalytics.project(plan)
        #expect(abs(try #require(projection.points.last).capital - 8000) < 0.001)
        #expect(projection.reachedMonth == nil && projection.error == nil)
    }

    @Test func targetCrossingIsMeasuredMonthlyRatherThanRoundedToYears() {
        var plan = example; plan.useSalaryAsTarget = false; plan.desiredMonthlyIncome = 10
        plan.emergencyFirst = false; plan.horizonYears = 1
        let result = FinancialIndependenceAnalytics.project(plan)
        #expect(result.targetCapital == 3000 && result.reachedMonth == 12)
        plan.investedCapital = 3000
        #expect(FinancialIndependenceAnalytics.project(plan).reachedMonth == 0)
    }

    @Test func delayedContributionsAreNotPretendedToHaveBeenInvested() throws {
        var plan = example; plan.emergencyFirst = false; plan.horizonYears = 10
        let now = try #require(FinancialIndependenceAnalytics.project(plan).points.last)
        let later = try #require(FinancialIndependenceAnalytics.project(plan, startDelayYears: 5).points.last)
        #expect(now.capital == 31200 && later.capital == 15600)
        #expect(later.investedContributions == later.capital)
    }

    @Test func excessiveProjectionGrowthFailsExplicitlyInsteadOfShowingInfinity() {
        var plan = example; plan.investedCapital = 1e12; plan.annualReturnPercent = 100; plan.horizonYears = 100
        let result = FinancialIndependenceAnalytics.project(plan)
        #expect(result.error != nil)
        #expect(result.points.allSatisfy { $0.capital.isFinite && $0.realCapital.isFinite })
    }

    @Test func spendingComparisonKeepsRefundsSplitsAndOwnTransfersCorrect() {
        let split = TestSupport.tx(100, .expense, .supermarket, 2026, 10, 2)
        split.splits = [TransactionSplit(category: .leisure, amount: 30)]
        let rows = [split,
            TestSupport.tx(10, .income, .supermarket, 2026, 10, 3),
            TestSupport.tx(1000, .expense, .housing, 2026, 10, 4, transfer: true),
            TestSupport.tx(50, .expense, .other, 2026, 10, 4),
            TestSupport.tx(20, .expense, .savings, 2026, 10, 5),
            TestSupport.tx(5, .expense, .transfers, 2026, 10, 6),
            TestSupport.tx(999, .expense, .housing, 2026, 10, 25)]
        let result = FinancialIndependenceAnalytics.observed(rows, plan: example, month: now, now: now)
        #expect(result.needs == 60 && result.wants == 30 && result.savingEntries == 20 && result.unclassified == 55)
        #expect(result.movements.count == 5)
    }

    @Test func effectiveAndNominalInterestRatesDoNotGetConfused() throws {
        var input = BankBenefitAssumptions(); input.balance = 1000; input.annualRatePercent = 12; input.conditionsConfirmed = true
        let effective = try #require(FinancialIndependenceAnalytics.bankBenefits(input))
        #expect(abs(effective.grossInterest - 120) < 0.001)
        input.effectiveAnnualRate = false
        let nominal = try #require(FinancialIndependenceAnalytics.bankBenefits(input))
        #expect(abs(nominal.grossInterest - 1000 * (pow(1.01, 12) - 1)) < 0.001)
        #expect(nominal.grossInterest > effective.grossInterest)
    }

    @Test func bankCapsTaxesFeesAndCashbackConditionsStaySeparate() throws {
        var input = BankBenefitAssumptions(); input.balance = 60000; input.remuneratedCap = 50000
        input.annualRatePercent = 3; input.effectiveAnnualRate = false; input.conditionsConfirmed = true
        input.estimatedInterestTaxPercent = 20; input.monthlyAccountFee = 2
        input.eligibleMonthlyPurchases = 2000; input.cashbackPercent = 1; input.monthlyCashbackCap = 15
        input.requiredMonthlyInvestment = 50
        let result = try #require(FinancialIndependenceAnalytics.bankBenefits(input))
        #expect(abs(result.grossInterest - 1500) < 0.001)
        #expect(result.estimatedInterestTax == 300 && result.accountFees == 24)
        #expect(result.netInterestAfterFees == 1176 && result.grossCashback == 180 && result.requiredInvestment == 600)
    }

    @Test func anUnconfirmedOrInvalidOfferDoesNotProduceBenefits() {
        var input = BankBenefitAssumptions(); input.balance = 10000; input.annualRatePercent = 10
        #expect(FinancialIndependenceAnalytics.bankBenefits(input) == nil)
        input.conditionsConfirmed = true; input.monthlyCashbackCap = -1
        #expect(FinancialIndependenceAnalytics.bankBenefits(input) == nil)
    }

    @Test func theScenarioRoundTripsAndOldPlanningBackupsRemainReadable() throws {
        let source = try StoreTestSupport.memory()
        try PlanningStore.save(example, in: source.context)
        let data = try DataExportService.exportAll(from: source.context, defaults: StoreTestSupport.defaults())
        #expect(try BackupRestoreService.inspect(data).version == 5)
        let target = try StoreTestSupport.memory()
        #expect(try BackupRestoreService.restore(data, into: target.context, mode: .replace).planning == 1)
        let records = try target.context.fetch(FetchDescriptor<PlanningRecord>())
        let restored = try #require(try PlanningStore.value(records, as: FinancialIndependencePlan.self))
        #expect(restored.monthlyIncome == 1300 && restored.withdrawalPercent == 4)
        let old = Data("{\"version\":4,\"planning\":[]}".utf8)
        #expect(try BackupRestoreService.decode(old).planning.isEmpty)
    }
}
