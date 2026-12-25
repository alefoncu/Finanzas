import SwiftUI
import SwiftData

struct SavingsPlanningView: View {
    let records: [PlanningRecord]
    let transactions: [FinanceTransaction]
    let goals: [SavingsGoal]
    let contributions: [GoalContribution]
    @State private var showEditor = false
    @AppStorage(AppPreferences.savingsTargetKey) private var monthlyTarget = 0.0
    private var plan: SavingsPlan { (try? PlanningStore.value(records, as: SavingsPlan.self)) ?? SavingsPlan() }

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.section) {
            SectionHeader(title: loc("Emergency fund and saving priorities"), actionTitle: loc("Edit savings plan")) {
                showEditor = true
            }
            if plan.essentialMonthly <= 0 {
                PlanningNote(text: loc("Confirm your essential monthly expenses to size an emergency fund. You can use a history estimate after checking that all three months are complete."))
            } else { summary }
            if plan.monthlyContribution > 0 {
                FinanceCard {
                    VStack(alignment: .leading, spacing: 12) {
                        LabeledContent(loc("Monthly contribution"), value: CurrencyFormatter.shown(plan.monthlyContribution))
                        LabeledContent(loc("Day of month"), value: String(plan.day))
                        if !plan.destination.isEmpty { LabeledContent(loc("Destination account or purpose"), value: plan.destination) }
                        LabeledContent(loc("Current monthly savings target"), value: CurrencyFormatter.shown(monthlyTarget))
                        if abs(monthlyTarget - plan.monthlyContribution) > 0.004 {
                            Button(loc("Use this as the monthly savings target")) { monthlyTarget = plan.monthlyContribution }
                                .buttonStyle(SecondaryButtonStyle())
                            PlanningNote(text: loc("Replaces the current target used in Safe to spend. It is not added to it."))
                        }
                    }
                }
                allocations
            }
        }
        .labeledContentStyle(SummaryRowStyle())
        .sheet(isPresented: $showEditor) { SavingsPlanEditor(plan: plan, transactions: transactions, goals: goals) }
    }

    private var summary: some View {
        let saved = SavingsPlanAnalytics.saved(plan, goals: goals, contributions: contributions)
        let target = plan.essentialMonthly * Double(plan.coverageMonths)
        let scenarios = SavingsPlanAnalytics.scenarios(plan, saved: saved, income: plan.confirmedMonthlyIncome ?? 0, expenses: plan.confirmedMonthlyExpenses ?? 0)
        return VStack(alignment: .leading, spacing: 18) {
            FinanceCard {
                VStack(alignment: .leading, spacing: 12) {
                    LabeledContent(loc("Emergency fund target"), value: CurrencyFormatter.shown(target))
                    LabeledContent(loc("Already allocated to emergency savings"), value: CurrencyFormatter.shown(saved))
                    ProgressBar(progress: target > 0 ? saved / target : 0)
                    Text(loc("%@ months of essential expenses covered", String(format: "%.1f", locale: AppPreferences.locale, saved / plan.essentialMonthly)))
                    if let id = plan.goalID, !goals.contains(where: { $0.id == id && !$0.isArchived }) {
                        Text(loc("The linked goal is missing or archived. Choose another goal or enter savings manually.")).foregroundStyle(AppTheme.negative)
                    }
                }
            }
            SectionHeader(title: loc("Contribution scenarios"))
            PlanningNote(text: loc("Scenarios without investment returns. The monthly margin uses the income and expenses you confirm in the plan."))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230))], alignment: .leading, spacing: 12) {
                ForEach(scenarios) { scenario in
                    FinanceCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(scenario.multiplier < 1 ? loc("Small contribution") : scenario.multiplier == 1 ? loc("Planned contribution") : loc("Higher contribution")).font(.headline)
                            CurrencyText(amount: scenario.contribution, font: AppTheme.amountFont(.title2))
                            Text(scenario.months.map { loc("%d months to the target", $0) } ?? loc("No completion within 100 years at this contribution")).font(.caption)
                            if plan.confirmedMonthlyIncome != nil && plan.confirmedMonthlyExpenses != nil {
                                Text(loc("Estimated monthly margin: %@", CurrencyFormatter.shown(scenario.margin)))
                                    .foregroundStyle(scenario.margin < 0 ? AppTheme.negative : AppTheme.textSecondary)
                            } else { PlanningNote(text: loc("Confirm income and expenses to assess the monthly margin.")) }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .labeledContentStyle(SummaryRowStyle())
    }

    private var allocations: some View {
        let allocations = SavingsPlanAnalytics.allocations(plan, goals: goals, contributions: contributions)
        return FinanceCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(loc("Next contribution allocation")).font(.headline)
                ForEach(allocations) { allocation in
                    LabeledContent(allocation.name, value: CurrencyFormatter.shown(allocation.amount))
                }
                PlanningNote(text: loc("One shared monthly amount: emergency fund first, then your ordered goals. This preview does not create contributions or reserve an additional amount."))
                Text(loc("The app plans and reminds; schedule actual transfers with your bank. Goal contributions are allocations, not proof that money moved.")).font(.footnote).foregroundStyle(AppTheme.textSecondary)
            }
        }
        .labeledContentStyle(SummaryRowStyle())
    }
}

private struct SavingsPlanEditor: View {
    @State var plan: SavingsPlan
    let transactions: [FinanceTransaction]
    let goals: [SavingsGoal]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    @State private var completeHistory = false
    @State private var essentials: Set<FinanceCategory> = [.housing, .supermarket, .transport, .health, .insurance, .loans]

    var body: some View {
        PlanningSheet(title: loc("Edit savings plan"), error: error, save: save) {
            Section(loc("Emergency fund")) {
                PlanningNumberField(title: loc("Essential monthly expenses"), value: $plan.essentialMonthly)
                Stepper(loc("Coverage: %d months", plan.coverageMonths), value: $plan.coverageMonths, in: 1...24)
                PlanningNote(text: loc("Three to six months is an editable starting point. Include annual bills and adapt the amount to your household."))
                Picker(loc("Emergency savings balance"), selection: $plan.goalID) {
                    Text(loc("Enter manually")).tag(nil as UUID?)
                    ForEach(goals.filter { !$0.isArchived }) { Text($0.name).tag(Optional($0.id)) }
                }
                if plan.goalID == nil { PlanningNumberField(title: loc("Already saved for emergencies"), value: $plan.emergencySaved) }
                DisclosureGroup(loc("Estimate essential expenses from history")) {
                    ForEach(FinanceCategory.expenseCategories.filter { ![.transfers, .savings].contains($0) }) { category in
                        Toggle(category.displayName, isOn: Binding(get: { essentials.contains(category) }, set: { value in
                            if value { essentials.insert(category) } else { essentials.remove(category) }
                        }))
                    }
                    Toggle(loc("I confirm the previous three full months contain all household expenses."), isOn: $completeHistory)
                    Button(loc("Use history estimate")) { plan.essentialMonthly = max(0, SavingsPlanAnalytics.essentialEstimate(transactions, categories: essentials)) }.disabled(!completeHistory)
                    PlanningNote(text: loc("Review the estimate and add any annual bills not represented in these months."))
                }
            }
            Section(loc("Contribution plan")) {
                PlanningNumberField(title: loc("Monthly contribution"), value: $plan.monthlyContribution)
                Stepper(loc("Day of the month: %d", plan.day), value: $plan.day, in: 1...31)
                TextField(loc("Destination account or purpose"), text: $plan.destination)
                Toggle(loc("Remind me locally before the contribution day"), isOn: $plan.reminder)
                PlanningNote(text: loc("Reminders require notifications to be enabled in Settings. No amounts appear in notifications."))
            }
            Section(loc("Monthly margin assumptions")) {
                Toggle(loc("Use confirmed income and expenses"), isOn: Binding(get: {
                    plan.confirmedMonthlyIncome != nil && plan.confirmedMonthlyExpenses != nil
                }, set: { enabled in
                    plan.confirmedMonthlyIncome = enabled ? 0 : nil
                    plan.confirmedMonthlyExpenses = enabled ? 0 : nil
                }))
                if plan.confirmedMonthlyIncome != nil && plan.confirmedMonthlyExpenses != nil {
                    PlanningNumberField(title: loc("Confirmed monthly net income"), value: Binding(get: { plan.confirmedMonthlyIncome ?? 0 }, set: { plan.confirmedMonthlyIncome = $0 }))
                    PlanningNumberField(title: loc("Monthly expenses excluding savings"), value: Binding(get: { plan.confirmedMonthlyExpenses ?? 0 }, set: { plan.confirmedMonthlyExpenses = $0 }))
                }
                Toggle(loc("I confirm the previous three full months contain all household expenses."), isOn: $completeHistory)
                Button(loc("Use three full months for the margin")) {
                    let capacity = IncomeSourceAnalytics.recentCapacity(transactions)
                    plan.confirmedMonthlyIncome = capacity.income; plan.confirmedMonthlyExpenses = capacity.expenses
                }.disabled(!completeHistory)
                PlanningNote(text: loc("For irregular income, enter a cautious monthly scenario. Do not treat missing bank history as zero income or zero expenses."))
            }
            Section(loc("Goal priority after the emergency fund")) {
                ForEach(orderedGoals) { goal in
                    HStack {
                        Text(goal.name)
                        Spacer()
                        Button(loc("Move up")) { moveUp(goal.id) }
                            .disabled(orderedGoals.first?.id == goal.id)
                    }
                }
            }
        }
    }
    private var orderedGoals: [SavingsGoal] {
        let active = goals.filter { !$0.isArchived && $0.id != plan.goalID }.sorted { $0.createdAt < $1.createdAt }
        let ids = plan.goalPriority + active.filter { !plan.goalPriority.contains($0.id) }.map(\.id)
        return ids.compactMap { id in active.first { $0.id == id } }
    }
    private func moveUp(_ id: UUID) {
        var order = orderedGoals.map(\.id)
        if let index = order.firstIndex(of: id), index > 0 { order.swapAt(index, index - 1) }
        plan.goalPriority = order
    }
    private func save() {
        do { try PlanningStore.save(plan, in: context); dismiss() }
        catch { self.error = loc("Could not save: %@", error.localizedDescription) }
    }
}
