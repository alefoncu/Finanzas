import SwiftUI
import SwiftData

struct IndependencePlanEditor: View {
    @State var plan: FinancialIndependencePlan
    let records: [PlanningRecord]
    let transactions: [FinanceTransaction]
    let positions: [InvestmentPosition]
    let goals: [SavingsGoal]
    let contributions: [GoalContribution]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    @State private var completeHistory = false

    var body: some View {
        PlanningSheet(title: loc("Edit independence scenario"), error: error, save: save) {
            Section(loc("Income and percentage allocation")) {
                PlanningNumberField(title: loc("Net monthly income for this scenario"), value: $plan.monthlyIncome)
                Toggle(loc("I have checked that the previous three full months of income are complete."), isOn: $completeHistory)
                Button(loc("Use the last three full months of recorded income")) {
                    plan.monthlyIncome = IncomeSourceAnalytics.recentCapacity(transactions).income
                }.disabled(!completeHistory)
                PlanningNumberField(title: loc("Needs and fixed essentials (%)"), value: $plan.needsPercent)
                PlanningNumberField(title: loc("Wants and leisure (%)"), value: $plan.wantsPercent)
                PlanningNumberField(title: loc("Saving and investment (%)"), value: $plan.savingPercent)
                PlanningNote(text: loc("The three percentages must total 100. Savings and investment share one allocation; they are not two separate 20% amounts."))
                Button(loc("Reset percentages to 50/30/20")) { plan.needsPercent = 50; plan.wantsPercent = 30; plan.savingPercent = 20 }
                DisclosureGroup(loc("Choose which categories count as needs")) {
                    ForEach(FinanceCategory.expenseCategories.filter { ![.savings, .transfers, .other].contains($0) }) { category in
                        Toggle(category.displayName, isOn: Binding(get: { plan.needsCategories.contains(category.rawValue) }, set: { enabled in
                            plan.needsCategories.removeAll { $0 == category.rawValue }
                            if enabled { plan.needsCategories.append(category.rawValue) }
                        }))
                    }
                    PlanningNote(text: loc("Remaining named expense categories count as wants. Other and external-transfer entries remain unclassified until you review their movements. Split movements keep their category portions."))
                }
            }
            Section(loc("Emergency reserve assumptions")) {
                Toggle(loc("Base the reserve on monthly income, as in the video"), isOn: $plan.emergencyBasedOnSalary)
                if !plan.emergencyBasedOnSalary {
                    PlanningNumberField(title: loc("Essential monthly expenses"), value: $plan.essentialMonthlyExpenses)
                }
                Stepper(loc("Coverage: %d months", plan.emergencyMonths), value: $plan.emergencyMonths, in: 1...24)
                PlanningNumberField(title: loc("Confirmed emergency balance"), value: $plan.emergencySaved)
                Toggle(loc("Fill the emergency reserve before investing new contributions"), isOn: $plan.emergencyFirst)
                Button(loc("Copy my existing savings plan assumptions")) { copySavingsPlan() }
                    .disabled(!records.contains { $0.kind == SavingsPlan.kind })
                PlanningNote(text: loc("A salary-based reserve is the video's reference. Expense-based coverage uses your essential costs. Existing goals and savings balances are never added to investment capital."))
            }
            Section(loc("Capital target and investment horizon")) {
                Toggle(loc("Use monthly income as the replacement target"), isOn: $plan.useSalaryAsTarget)
                if !plan.useSalaryAsTarget { PlanningNumberField(title: loc("Desired monthly income in today's money"), value: $plan.desiredMonthlyIncome) }
                PlanningNumberField(title: loc("Annual withdrawal assumption (%)"), value: $plan.withdrawalPercent)
                PlanningNote(text: loc("4% gives the video's monthly income ×300. This withdrawal assumption is separate from the return used to accumulate capital."))
                PlanningNumberField(title: loc("Current invested capital"), value: $plan.investedCapital)
                Button(loc("Use the confirmed portfolio value")) {
                    plan.investedCapital = InvestmentAnalytics.portfolioValueEUR(positions)
                }.disabled(positions.isEmpty)
                PlanningNote(text: loc("Uses the app's confirmed valuations in EUR. Unconfirmed import history and the emergency fund are excluded. A portfolio snapshot is not spendable cash."))
                PlanningNumberField(title: loc("Assumed annual gross return (%)"), value: $plan.annualReturnPercent)
                PlanningNumberField(title: loc("Annual investment fee assumption (%)"), value: $plan.annualFeePercent)
                PlanningNumberField(title: loc("Assumed annual inflation (%)"), value: $plan.inflationPercent)
                Stepper(loc("Projection horizon: %d years", plan.horizonYears), value: $plan.horizonYears, in: 1...100)
                PlanningNote(text: loc("Zero return is the initial assumption. You can model losses or gains. A constant scenario does not reproduce market volatility or guarantee income for life."))
            }
        }
    }
    private func copySavingsPlan() {
        do {
            guard let saved = try PlanningStore.value(records, as: SavingsPlan.self) else { return }
            plan.essentialMonthlyExpenses = saved.essentialMonthly
            plan.emergencyMonths = saved.coverageMonths
            plan.emergencySaved = SavingsPlanAnalytics.saved(saved, goals: goals, contributions: contributions)
            plan.emergencyBasedOnSalary = false
        } catch { self.error = loc("Could not save: %@", error.localizedDescription) }
    }
    private func save() {
        do { try PlanningStore.save(plan, in: context); dismiss() }
        catch { self.error = loc("Could not save: %@", error.localizedDescription) }
    }
}

struct BankBenefitsEditor: View {
    @State var plan: FinancialIndependencePlan
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?

    var body: some View {
        PlanningSheet(title: loc("Configure bank assumptions"), error: error, save: save) {
            Section(loc("Remunerated cash scenario")) {
                PlanningNumberField(title: loc("Cash balance to simulate"), value: $plan.bank.balance)
                PlanningNumberField(title: loc("Annual interest rate (%)"), value: $plan.bank.annualRatePercent)
                Toggle(loc("The entered rate is effective annual rate (TAE)"), isOn: $plan.bank.effectiveAnnualRate)
                PlanningNote(text: loc("When off, the rate is nominal annual rate (TIN) with monthly compounding. Both calculations assume monthly gross reinvestment, not the provider's exact payment schedule."))
                Toggle(loc("There is a remunerated balance cap"), isOn: Binding(get: { plan.bank.remuneratedCap != nil }, set: { plan.bank.remuneratedCap = $0 ? 0 : nil }))
                if plan.bank.remuneratedCap != nil {
                    PlanningNumberField(title: loc("Maximum remunerated balance"), value: Binding(get: { plan.bank.remuneratedCap ?? 0 }, set: { plan.bank.remuneratedCap = $0 }))
                }
                Stepper(loc("Term: %d months", plan.bank.months), value: $plan.bank.months, in: 1...120)
                PlanningNumberField(title: loc("Estimated tax on interest (%)"), value: $plan.bank.estimatedInterestTaxPercent)
                PlanningNumberField(title: loc("Monthly account fees"), value: $plan.bank.monthlyAccountFee)
            }
            Section(loc("Cashback eligibility assumptions")) {
                PlanningNumberField(title: loc("Eligible purchases per month"), value: $plan.bank.eligibleMonthlyPurchases)
                PlanningNumberField(title: loc("Cashback rate (%)"), value: $plan.bank.cashbackPercent)
                Toggle(loc("There is a monthly cashback cap"), isOn: Binding(get: { plan.bank.monthlyCashbackCap != nil }, set: { plan.bank.monthlyCashbackCap = $0 ? 0 : nil }))
                if plan.bank.monthlyCashbackCap != nil {
                    PlanningNumberField(title: loc("Maximum cashback per month"), value: Binding(get: { plan.bank.monthlyCashbackCap ?? 0 }, set: { plan.bank.monthlyCashbackCap = $0 }))
                }
                PlanningNumberField(title: loc("Required monthly investment, if any"), value: $plan.bank.requiredMonthlyInvestment)
                PlanningNote(text: loc("Enter only purchases that satisfy the current terms. Required investment contributions remain your invested money and are shown separately from fees. Cashback may have additional conditions and tax consequences."))
            }
            Toggle(loc("I have reviewed the rate, term, caps and eligibility for this scenario."), isOn: $plan.bank.conditionsConfirmed)
            PlanningNote(text: loc("These are manual assumptions, not verified bank offers. No account is opened and no payment, purchase or investment is executed."))
        }
    }
    private func save() {
        do { try PlanningStore.save(plan, in: context); dismiss() }
        catch { self.error = loc("Could not save: %@", error.localizedDescription) }
    }
}
