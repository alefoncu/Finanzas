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
    @State private var error: String?
    @State private var month = Calendar.current.startOfMonth(for: Date())
    private var plan: FinancialIndependencePlan { (try? PlanningStore.value(records, as: FinancialIndependencePlan.self)) ?? FinancialIndependencePlan() }

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.section) {
            if let error { Text(error).foregroundStyle(AppTheme.negative) }
            if plan.monthlyIncome <= 0 {
                starter
            } else {
                numbers
                projection
                budgetComparison
                reserve
            }
            DisclosureGroup(loc("Calculation sources and assumptions")) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(loc("Percentages, emergency coverage and investment assumptions are editable; this is a scenario, not a promise of financial independence."))
                    Text(loc("The capital target is annual income divided by the withdrawal percentage you choose. It does not establish a guaranteed yield, dividends or a safe withdrawal rate."))
                    Link(loc("Budgeting guidance · Finanzas para Todos"), destination: URL(string: "https://www.finanzasparatodos.es/gestionar-tus-finanzas-pon-en-practica-la-regla-50-30-20")!)
                    Link(loc("Investment risks · CNMV"), destination: URL(string: "https://www.cnmv.es/portal/inversor/rentavariable-advertencias?lang=es")!)
                }
                .font(.callout).foregroundStyle(AppTheme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12)
            }
        }
        .sheet(isPresented: $editing) {
            IndependencePlanEditor(plan: plan, records: records, transactions: transactions, positions: positions, goals: goals, contributions: contributions)
        }
    }

    /// Before a scenario exists, show what it would look like with the income already on record.
    private var starter: some View {
        let observed = IncomeSourceAnalytics.recentCapacity(transactions).income
        var preview = plan
        preview.monthlyIncome = observed
        let allocation = FinancialIndependenceAnalytics.budget(preview)
        return FinanceCard(padding: 24) {
            VStack(alignment: .leading, spacing: 16) {
                Text(loc("Your 50/30/20 plan")).font(.title2.weight(.semibold))
                Text(loc("Split your income into needs, wants and saving, and see how long it would take to live off your investments."))
                    .foregroundStyle(AppTheme.textSecondary)
                if observed > 0 {
                    Text(loc("With your average income on record, %@ a month:", CurrencyFormatter.shown(observed, fractionDigits: 0...0)))
                        .font(.body.weight(.medium))
                    splitBar(preview, allocation: allocation)
                }
                Button(loc("Set my income")) { editing = true }.buttonStyle(.borderedProminent).controlSize(.large)
            }
        }
    }

    private func splitBar(_ plan: FinancialIndependencePlan, allocation: PercentageBudget) -> some View {
        let parts: [(String, Double, Double, Color)] = [
            (loc("Needs and fixed essentials"), allocation.needs, plan.needsPercent, AppTheme.chartPalette[0]),
            (loc("Wants and leisure"), allocation.wants, plan.wantsPercent, AppTheme.chartPalette[1]),
            (loc("Saving and investment"), allocation.saving, plan.savingPercent, AppTheme.chartPalette[2])
        ]
        let total = max(parts.reduce(0) { $0 + $1.2 }, 1)
        return VStack(alignment: .leading, spacing: 10) {
            GeometryReader { proxy in
                HStack(spacing: 2) {
                    ForEach(parts, id: \.0) { part in
                        part.3.frame(width: max(0, (proxy.size.width - 4) * part.2 / total))
                    }
                }
                .clipShape(Capsule())
            }
            .frame(height: 12).accessibilityHidden(true)
            ColumnsLayout(minWidth: 190, spacing: 12) {
                ForEach(parts, id: \.0) { part in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Circle().fill(part.3).frame(width: 8, height: 8)
                            Text((part.0 + " · " + CurrencyFormatter.percent(part.2 / 100, digits: 0)).keepingSeparators).font(.callout)
                        }
                        .foregroundStyle(AppTheme.textSecondary)
                        Text(CurrencyFormatter.shown(part.1)).font(.title3.weight(.semibold).monospacedDigit())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private var numbers: some View {
        let allocation = FinancialIndependenceAnalytics.budget(plan)
        let target = FinancialIndependenceAnalytics.targetCapital(monthlyIncome: plan.targetIncome, withdrawalPercent: plan.withdrawalPercent) ?? 0
        let projected = FinancialIndependenceAnalytics.project(plan)
        return FinanceCard(padding: 24) {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top) {
                    HeroAmount(label: loc("Invested capital target"), amount: target) {
                        Text(loc("%@ per month · %@ withdrawal assumption", CurrencyFormatter.shown(plan.targetIncome), CurrencyFormatter.percent(plan.withdrawalPercent / 100)))
                            .font(.callout).foregroundStyle(AppTheme.textSecondary)
                        if let month = projected.reachedMonth {
                            StatusChip(text: loc("Reached in about %d years", Int((Double(month) / 12).rounded(.up))), kind: .good)
                        } else if projected.error == nil {
                            StatusChip(text: loc("Not reached within %d years", plan.horizonYears), kind: .warning)
                        }
                    }
                    Button(loc("Edit scenario")) { editing = true }.buttonStyle(.bordered)
                }
                Divider().overlay(AppTheme.separator)
                splitBar(plan, allocation: allocation)
            }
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
                LabeledContent(loc("Recorded income in this budget month"), value: CurrencyFormatter.shown(observed.income))
                comparisonRow(loc("Needs and fixed essentials"), spent: observed.needs, limit: allocation.needs)
                comparisonRow(loc("Wants and leisure"), spent: observed.wants, limit: allocation.wants)
                if abs(observed.unclassified) > 0.004 {
                    LabeledContent(loc("Other and external transfers to classify"), value: CurrencyFormatter.shown(observed.unclassified))
                }
                LabeledContent(loc("Recorded saving-category entries"), value: CurrencyFormatter.shown(observed.savingEntries))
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
        .labeledContentStyle(SummaryRowStyle())
    }

    private func comparisonRow(_ title: String, spent: Double, limit: Double) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            LabeledContent(title, value: loc("%@ recorded / %@ limit", CurrencyFormatter.shown(spent), CurrencyFormatter.shown(limit)))
            ProgressBar(progress: limit > 0 ? max(0, spent) / limit : 0)
            if spent > limit { Text(loc("Above the chosen limit by %@", CurrencyFormatter.shown(spent - limit))).font(.caption).foregroundStyle(AppTheme.negative) }
        }
        .labeledContentStyle(SummaryRowStyle())
    }

    private var reserve: some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(loc("Emergency fund before investment contributions")).font(.headline)
                LabeledContent(loc("Chosen emergency target"), value: CurrencyFormatter.shown(plan.emergencyTarget))
                LabeledContent(loc("Confirmed emergency balance"), value: CurrencyFormatter.shown(plan.emergencySaved))
                ProgressBar(progress: plan.emergencyTarget > 0 ? plan.emergencySaved / plan.emergencyTarget : 0)
                PlanningNote(text: plan.emergencyFirst ? loc("The projection fills the emergency reserve first, then invests the same monthly allocation. The reserve never counts as invested capital.") : loc("The projection invests the full monthly allocation immediately. It does not assume the emergency reserve is already funded."))
                Button(loc("Open my savings plan")) { router.selection = .goals }.buttonStyle(SecondaryButtonStyle())
            }
        }
        .labeledContentStyle(SummaryRowStyle())
    }

    private var projection: some View {
        let current = FinancialIndependenceAnalytics.project(plan)
        return VStack(alignment: .leading, spacing: 16) {
            Text(loc("How long the capital target could take")).font(.system(size: 15, weight: .semibold))
            PlanningNote(text: loc("%d-year scenario · annual return %@ · fees %@ · inflation %@", plan.horizonYears,
                CurrencyFormatter.percent(plan.annualReturnPercent / 100), CurrencyFormatter.percent(plan.annualFeePercent / 100), CurrencyFormatter.percent(plan.inflationPercent / 100)))
            if let error = current.error { Text(error).foregroundStyle(AppTheme.negative) }
            else if let last = current.points.last {
                FinanceCard {
                    VStack(alignment: .leading, spacing: 12) {
                        LabeledContent(loc("Target capital in today's money"), value: CurrencyFormatter.shown(current.targetCapital))
                        LabeledContent(loc("Projected nominal invested capital"), value: CurrencyFormatter.shown(last.capital))
                        LabeledContent(loc("Projected invested capital in today's money"), value: CurrencyFormatter.shown(last.realCapital))
                        LabeledContent(loc("Initial capital plus investment contributions"), value: CurrencyFormatter.shown(last.investedContributions))
                        LabeledContent(loc("Projected emergency reserve, kept separate"), value: CurrencyFormatter.shown(last.emergencyBalance))
                        Text(current.reachedMonth.map { loc("Target first reached in the scenario after %d years and %d months.", $0 / 12, $0 % 12) } ?? loc("The target is not reached within the selected horizon."))
                    }
                }
                Chart {
                    ForEach(current.points) { point in
                        LineMark(x: .value(loc("Years"), Double(point.month) / 12), y: .value(loc("Capital"), point.realCapital))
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
                        AxisValueLabel { if let amount = value.as(Double.self) { Text(CurrencyFormatter.shownCompact(amount)) } }
                    }
                }
                .frame(height: 260).accessibilityLabel(loc("Real invested capital and the target over time"))
                DisclosureGroup(loc("Yearly projection details")) {
                    LazyVStack(alignment: .leading, spacing: 10) {
                        ForEach(current.points) { point in
                            LabeledContent(loc("Year %d", point.month / 12), value: loc("%@ nominal · %@ in today's money", CurrencyFormatter.shown(point.capital), CurrencyFormatter.shown(point.realCapital)))
                        }
                    }.padding(.top, 10)
                }
            }
            PlanningNote(text: loc("Constant nominal contributions at month end. Returns are compounded monthly after the annual fee assumption; inflation adjusts purchasing power and the target. Taxes on investment sales, market volatility and withdrawal sustainability are not modelled."))
        }
        .labeledContentStyle(SummaryRowStyle())
    }

    private func save(_ value: FinancialIndependencePlan) {
        do { try PlanningStore.save(value, in: context) }
        catch { self.error = loc("Could not save: %@", error.localizedDescription) }
    }
}
