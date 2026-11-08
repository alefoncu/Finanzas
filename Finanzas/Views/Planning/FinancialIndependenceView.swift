import SwiftUI
import SwiftData
import Charts

struct FinancialIndependenceView: View {
    let records: [PlanningRecord]
    let transactions: [FinanceTransaction]
    let positions: [InvestmentPosition]
    let goals: [SavingsGoal]
    let contributions: [GoalContribution]
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @AppStorage(AppPreferences.savingsTargetKey) private var savingsTarget = 0.0
    @State private var editing = false
    @State private var editingBank = false
    @State private var error: String?
    @State private var month = Calendar.current.startOfMonth(for: Date())
    private var plan: FinancialIndependencePlan { (try? PlanningStore.value(records, as: FinancialIndependencePlan.self)) ?? FinancialIndependencePlan() }

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            SectionHeader(title: loc("Your income, five planning numbers"), actionTitle: loc("Edit independence scenario")) {
                editing = true
            }
            PlanningNote(text: loc("Based on the video's 50/30/20 example. Percentages, emergency coverage and investment assumptions are editable; this is a scenario, not a promise of financial independence."))
            if let error { Text(error).foregroundStyle(AppTheme.negative) }
            if plan.monthlyIncome <= 0 {
                PlanningNote(text: loc("Enter your own net monthly income, or load the video's 1,300 example to explore the calculations."))
                Button(loc("Load the video's example")) {
                    var example = plan; example.monthlyIncome = 1300
                    example.needsPercent = 50; example.wantsPercent = 30; example.savingPercent = 20
                    example.emergencyMonths = 3; example.emergencyBasedOnSalary = true
                    example.withdrawalPercent = 4; example.useSalaryAsTarget = true
                    save(example)
                }.buttonStyle(SecondaryButtonStyle())
            } else {
                numbers
                budgetComparison
                reserve
                projection
            }
            bankBenefits
            DisclosureGroup(loc("Calculation sources and assumptions")) {
                VStack(alignment: .leading, spacing: 10) {
                    PlanningNote(text: loc("The video's salary ×300 corresponds to annual income divided by a 4% withdrawal assumption. It does not establish a guaranteed yield, dividends or a safe withdrawal rate."))
                    Link(loc("Budgeting guidance · Finanzas para Todos"), destination: URL(string: "https://www.finanzasparatodos.es/gestionar-tus-finanzas-pon-en-practica-la-regla-50-30-20")!)
                    Link(loc("Investment risks · CNMV"), destination: URL(string: "https://www.cnmv.es/portal/inversor/rentavariable-advertencias?lang=es")!)
                }.padding(.top, 12)
            }
        }
        .sheet(isPresented: $editing) {
            IndependencePlanEditor(plan: plan, records: records, transactions: transactions, positions: positions, goals: goals, contributions: contributions)
        }
        .sheet(isPresented: $editingBank) { BankBenefitsEditor(plan: plan) }
    }

    private var numbers: some View {
        let allocation = FinancialIndependenceAnalytics.budget(plan)
        let target = FinancialIndependenceAnalytics.targetCapital(monthlyIncome: plan.targetIncome, withdrawalPercent: plan.withdrawalPercent) ?? 0
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 230))], alignment: .leading, spacing: 14) {
            number(loc("1 · Invested capital target"), target,
                   loc("%@ per month · %@ withdrawal assumption", CurrencyFormatter.string(plan.targetIncome), CurrencyFormatter.percent(plan.withdrawalPercent / 100)))
            number(loc("2 · Monthly saving and investment"), allocation.saving,
                   loc("%@ of your scenario income", CurrencyFormatter.percent(plan.savingPercent / 100)))
            number(loc("3 · Emergency reserve target"), plan.emergencyTarget,
                   plan.emergencyBasedOnSalary ? loc("%d months of net income", plan.emergencyMonths) : loc("%d months of essential expenses", plan.emergencyMonths))
            number(loc("4 · Wants and leisure limit"), allocation.wants,
                   loc("%@ of your scenario income", CurrencyFormatter.percent(plan.wantsPercent / 100)))
            number(loc("5 · Needs and fixed essentials limit"), allocation.needs,
                   loc("%@ of your scenario income", CurrencyFormatter.percent(plan.needsPercent / 100)))
        }
    }

    private func number(_ title: String, _ amount: Double, _ detail: String) -> some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.headline)
                CurrencyText(amount: amount, font: AppTheme.amountFont(.title2))
                PlanningNote(text: detail)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var budgetComparison: some View {
        let observed = FinancialIndependenceAnalytics.observed(transactions, plan: plan, month: month)
        let allocation = FinancialIndependenceAnalytics.budget(plan)
        return FinanceCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(loc("Percentage budget versus recorded spending")).font(.headline)
                    Spacer()
                    PeriodStepper(title: DateFormat.monthYear(month), canGoNext: month < Calendar.current.startOfMonth(for: Date()),
                                  previous: { month = Calendar.current.addingMonths(-1, to: month) },
                                  next: { month = Calendar.current.addingMonths(1, to: month) })
                }
                LabeledContent(loc("Recorded income in this budget month"), value: CurrencyFormatter.string(observed.income))
                comparisonRow(loc("Needs and fixed essentials"), spent: observed.needs, limit: allocation.needs)
                comparisonRow(loc("Wants and leisure"), spent: observed.wants, limit: allocation.wants)
                if abs(observed.unclassified) > 0.004 {
                    LabeledContent(loc("Other and external transfers to classify"), value: CurrencyFormatter.string(observed.unclassified))
                }
                LabeledContent(loc("Recorded saving-category entries"), value: CurrencyFormatter.string(observed.savingEntries))
                PlanningNote(text: loc("Limits use your confirmed scenario income. Current-month spending is partial. Own transfers and refunds follow the app's accounting rules; investment purchases and goal allocations are not added to saving entries."))
                if abs(savingsTarget - allocation.saving) > 0.004 {
                    Button(loc("Use the percentage allocation as my monthly savings target")) { savingsTarget = allocation.saving }
                        .buttonStyle(SecondaryButtonStyle())
                    PlanningNote(text: loc("Replaces the existing monthly savings target. It does not add another reserve or execute investments."))
                }
                DisclosureGroup(loc("Supporting movements")) {
                    LazyVStack {
                        ForEach(observed.movements) { tx in
                            NavigationLink(value: tx) {
                                HStack { Text(tx.displayTitle); Text(DateFormat.dayMonth(tx.date)); Spacer(); CurrencyText(amount: tx.expenseAmount, font: .callout.monospacedDigit()) }.padding(.vertical, 4)
                            }
                        }
                    }.padding(.top, 8)
                }
            }
        }
    }

    private func comparisonRow(_ title: String, spent: Double, limit: Double) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            LabeledContent(title, value: loc("%@ recorded / %@ limit", CurrencyFormatter.string(spent), CurrencyFormatter.string(limit)))
            ProgressBar(progress: limit > 0 ? max(0, spent) / limit : 0)
            if spent > limit { Text(loc("Above the chosen limit by %@", CurrencyFormatter.string(spent - limit))).font(.caption).foregroundStyle(AppTheme.negative) }
        }
    }

    private var reserve: some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(loc("Emergency fund before investment contributions")).font(.headline)
                LabeledContent(loc("Video reference: three salaries"), value: CurrencyFormatter.string(plan.monthlyIncome * 3))
                LabeledContent(loc("Chosen emergency target"), value: CurrencyFormatter.string(plan.emergencyTarget))
                LabeledContent(loc("Confirmed emergency balance"), value: CurrencyFormatter.string(plan.emergencySaved))
                ProgressBar(progress: plan.emergencyTarget > 0 ? plan.emergencySaved / plan.emergencyTarget : 0)
                PlanningNote(text: plan.emergencyFirst ? loc("The projection fills the emergency reserve first, then invests the same monthly allocation. The reserve never counts as invested capital.") : loc("The projection invests the full monthly allocation immediately. It does not assume the emergency reserve is already funded."))
                Button(loc("Open my savings plan")) { router.planningTab = .savings }.buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    private var projection: some View {
        let current = FinancialIndependenceAnalytics.project(plan)
        let delayed = FinancialIndependenceAnalytics.project(plan, startDelayYears: 5)
        return VStack(alignment: .leading, spacing: 16) {
            SectionHeader(title: loc("How long the capital target could take"))
            PlanningNote(text: loc("%d-year scenario · annual return %@ · fees %@ · inflation %@", plan.horizonYears,
                CurrencyFormatter.percent(plan.annualReturnPercent / 100), CurrencyFormatter.percent(plan.annualFeePercent / 100), CurrencyFormatter.percent(plan.inflationPercent / 100)))
            if let error = current.error { Text(error).foregroundStyle(AppTheme.negative) }
            else if let last = current.points.last {
                FinanceCard {
                    VStack(alignment: .leading, spacing: 12) {
                        LabeledContent(loc("Target capital in today's money"), value: CurrencyFormatter.string(current.targetCapital))
                        LabeledContent(loc("Projected nominal invested capital"), value: CurrencyFormatter.string(last.capital))
                        LabeledContent(loc("Projected invested capital in today's money"), value: CurrencyFormatter.string(last.realCapital))
                        LabeledContent(loc("Initial capital plus investment contributions"), value: CurrencyFormatter.string(last.investedContributions))
                        LabeledContent(loc("Projected emergency reserve, kept separate"), value: CurrencyFormatter.string(last.emergencyBalance))
                        Text(current.reachedMonth.map { loc("Target first reached in the scenario after %d years and %d months.", $0 / 12, $0 % 12) } ?? loc("The target is not reached within the selected horizon."))
                        if delayed.error == nil, let later = delayed.points.last {
                            Text(loc("Projected real capital if contributions start five years later: %@", CurrencyFormatter.string(later.realCapital)))
                        }
                    }
                }
                Chart {
                    ForEach(current.points) { point in
                        LineMark(x: .value(loc("Years"), Double(point.month) / 12), y: .value(loc("Capital"), point.realCapital))
                            .foregroundStyle(by: .value(loc("Scenario"), loc("Start now")))
                    }
                    if delayed.error == nil {
                        ForEach(delayed.points) { point in
                            LineMark(x: .value(loc("Years"), Double(point.month) / 12), y: .value(loc("Capital"), point.realCapital))
                                .foregroundStyle(by: .value(loc("Scenario"), loc("Start contributions five years later")))
                        }
                    }
                    RuleMark(y: .value(loc("Capital target"), current.targetCapital)).lineStyle(StrokeStyle(dash: [5]))
                        .foregroundStyle(AppTheme.textSecondary)
                        .annotation(position: .top, alignment: .leading) {
                            Text(loc("Capital target")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                        }
                }
                .chartXAxis {
                    AxisMarks { value in
                        AxisGridLine().foregroundStyle(AppTheme.separator)
                        AxisValueLabel { if let years = value.as(Double.self) { Text(loc("Year %d", Int(years))) } }
                    }
                }
                .chartYAxis {
                    AxisMarks { value in
                        AxisGridLine().foregroundStyle(AppTheme.separator)
                        AxisValueLabel { if let amount = value.as(Double.self) { Text(CurrencyFormatter.compact(amount)) } }
                    }
                }
                .frame(height: 260).accessibilityLabel(loc("Real invested capital and the target over time"))
                DisclosureGroup(loc("Yearly projection details")) {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(current.points) { point in
                            LabeledContent(loc("Year %d", point.month / 12), value: loc("%@ nominal · %@ in today's money", CurrencyFormatter.string(point.capital), CurrencyFormatter.string(point.realCapital)))
                        }
                    }.padding(.top, 10)
                }
            }
            PlanningNote(text: loc("Constant nominal contributions at month end. Returns are compounded monthly after the annual fee assumption; inflation adjusts purchasing power and the target. Taxes on investment sales, market volatility and withdrawal sustainability are not modelled."))
        }
    }

    private var bankBenefits: some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(loc("Interest and cashback scenario")).font(.headline)
                    Spacer()
                    Button(loc("Configure bank assumptions")) { editingBank = true }.buttonStyle(SecondaryButtonStyle())
                }
                PlanningNote(text: loc("The video's final section is a bank promotion. Enter current terms yourself: rate, eligible balance, duration, caps, fees and purchase eligibility. No advertised offer is assumed to be current."))
                if let result = FinancialIndependenceAnalytics.bankBenefits(plan.bank) {
                    Text(loc("Term: %d months", plan.bank.months)).font(.callout)
                    LabeledContent(loc("Gross interest over the selected term"), value: CurrencyFormatter.string(result.grossInterest))
                    LabeledContent(loc("Estimated interest tax"), value: CurrencyFormatter.string(result.estimatedInterestTax))
                    LabeledContent(loc("Account fees over the term"), value: CurrencyFormatter.string(result.accountFees))
                    LabeledContent(loc("Interest after estimated tax and fees"), value: CurrencyFormatter.string(result.netInterestAfterFees))
                    LabeledContent(loc("Gross eligible cashback, separate"), value: CurrencyFormatter.string(result.grossCashback))
                    LabeledContent(loc("Required investment contributions, not a fee"), value: CurrencyFormatter.string(result.requiredInvestment))
                    PlanningNote(text: loc("Monthly gross interest is reinvested, with the cap checked each month. Tax and account fees are estimated separately. Cashback is not added to investment forecasts or income; its tax treatment and eligibility depend on the contract."))
                }
            }
        }
    }
    private func save(_ value: FinancialIndependencePlan) {
        do { try PlanningStore.save(value, in: context) }
        catch { self.error = loc("Could not save: %@", error.localizedDescription) }
    }
}
