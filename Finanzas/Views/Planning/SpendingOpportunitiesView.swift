import SwiftUI
import SwiftData

struct SpendingOpportunitiesView: View {
    let records: [PlanningRecord]
    let transactions: [FinanceTransaction]
    let recurring: [RecurringPayment]
    @Environment(\.modelContext) private var context
    @State private var editing: SpendingAction?
    @State private var error: String?
    @State private var showDismissed = false

    private var actions: [SpendingAction] { (try? PlanningStore.values(records, as: SpendingAction.self)) ?? [] }
    @State private var suggestions: [SpendingOpportunity] = []

    private func refreshSuggestions() {
        let savedActions = actions
        suggestions = SpendingOpportunityAnalytics.opportunities(transactions, recurring: recurring).filter { opportunity in
            guard let action = savedActions.first(where: { $0.id == opportunity.id }) else { return true }
            return action.status == "postponed" && Date() >= Calendar.current.date(byAdding: .day, value: 30, to: action.startedAt)!
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            PlanningNote(text: loc("Review signals from the last 30 days. These do not prove a purchase was unnecessary or a bill was overpriced. Amounts are not added across overlapping opportunities."))
            if let error { Text(error).foregroundStyle(AppTheme.negative) }
            if !actions.filter({ $0.status == "active" || $0.status == "completed" }).isEmpty {
                SectionHeader(title: loc("Your 30-day actions"))
                ForEach(actions.filter { $0.status == "active" || $0.status == "completed" }) { action in actionCard(action) }
            }
            SectionHeader(title: loc("Review opportunities"))
            if suggestions.isEmpty { PlanningNote(text: loc("No new opportunities found. Import more history or review your active actions.")) }
            ForEach(suggestions) { opportunity in
                FinanceCard {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(opportunity.name).font(.headline)
                            Spacer()
                            CurrencyText(amount: opportunity.baseline, font: AppTheme.amountFont(.title2))
                        }
                        PlanningNote(text: opportunity.reason)
                        Text(loc("Recorded spending · last 30 days")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                        HStack {
                            Button(loc("Set a 30-day target")) { editing = draft(opportunity) }.buttonStyle(SecondaryButtonStyle())
                            Button(loc("Postpone 30 days")) { store(draft(opportunity, status: "postponed")) }
                            Button(loc("Dismiss")) { store(draft(opportunity, status: "dismissed")) }
                        }
                        DisclosureGroup(loc("Supporting movements")) {
                            ForEach(opportunity.evidence) { tx in
                                NavigationLink(value: tx) {
                                    HStack { Text(tx.displayTitle); Text(DateFormat.dayMonth(tx.date)); Spacer(); CurrencyText(amount: tx.expenseAmount, font: .callout.monospacedDigit()) }
                                        .padding(.vertical, 4)
                                }
                            }
                        }
                    }
                }
            }
            DisclosureGroup(loc("Dismissed and postponed"), isExpanded: $showDismissed) {
                ForEach(actions.filter { $0.status == "dismissed" || $0.status == "postponed" }) { action in
                    HStack { Text(action.name); Spacer(); Button(loc("Review again")) { editing = SpendingOpportunityAnalytics.restart(action, transactions: transactions) } }.padding(.vertical, 6)
                }
            }
        }
        .refreshOnFinanceSave(id: "spending-opportunities") { refreshSuggestions() }
        .sheet(item: $editing) { SpendingActionEditor(action: $0) }
    }

    private func actionCard(_ action: SpendingAction) -> some View {
        let follow = SpendingOpportunityAnalytics.followUp(action, transactions: transactions)
        return FinanceCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack { Text(action.name).font(.headline); Spacer(); Button(loc("Edit")) { editing = action } }
                Text(loc("%@ spent · %@ target for 30 days", CurrencyFormatter.string(follow.spent), CurrencyFormatter.string(action.target)))
                Text(loc("%d of 30 days · starts %@", follow.daysElapsed, DateFormat.full(action.startedAt))).font(.caption)
                ProgressBar(progress: Double(follow.daysElapsed) / 30)
                Text(loc("Observed reduction to date: %@", CurrencyFormatter.string(follow.reductionToDate))).font(.callout)
                PlanningNote(text: loc("Compared with the previous spending pace. A reduction does not establish that this action caused it."))
                if follow.isFinished && action.status != "completed" {
                    Button(loc("Complete review")) { var updated = action; updated.status = "completed"; store(updated) }
                }
            }
        }
    }

    private func draft(_ opportunity: SpendingOpportunity, status: String = "active") -> SpendingAction {
        SpendingAction(id: opportunity.id, name: opportunity.name, merchantKey: opportunity.merchantKey,
            baseline: opportunity.baseline, target: opportunity.baseline,
            startedAt: status == "active" ? Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: Date()))! : Date(), status: status)
    }
    private func store(_ action: SpendingAction) {
        do { try PlanningStore.save(action, key: action.id, in: context) }
        catch { self.error = loc("Could not save: %@", error.localizedDescription) }
    }
}

private struct SpendingActionEditor: View {
    @State var action: SpendingAction
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    var body: some View {
        PlanningSheet(title: loc("30-day spending target"), error: error, save: save) {
            Text(action.name).font(.headline)
            LabeledContent(loc("Previous 30 days"), value: CurrencyFormatter.string(action.baseline))
            PlanningNumberField(title: loc("Target spending for 30 days"), value: $action.target)
            LabeledContent(loc("Start date"), value: DateFormat.full(action.startedAt))
            PlanningNote(text: loc("Choose your own target. Nothing is cancelled and no money is moved."))
        }
    }
    private func save() {
        action.status = "active"
        do { try PlanningStore.save(action, key: action.id, in: context); dismiss() }
        catch { self.error = loc("Could not save: %@", error.localizedDescription) }
    }
}
