import SwiftUI
import SwiftData

struct IncomeSourcesView: View {
    let records: [PlanningRecord]
    let transactions: [FinanceTransaction]
    @State private var editing: IncomeSourceSummary?
    private var rules: [IncomeSourceRule] { (try? PlanningStore.values(records, as: IncomeSourceRule.self)) ?? [] }
    @State private var sources: [IncomeSourceSummary] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SectionHeader(title: loc("Where your recorded income comes from"))
            PlanningNote(text: loc("Six completed budget months. Transfers between your accounts and purchase refunds are excluded. Confirm payer groups; different payers can belong to the same source."))
            if sources.isEmpty { PlanningNote(text: loc("No income recorded in the previous six full months. Add history to analyse sources.")) }
            ForEach(sources) { source in
                FinanceCard {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(source.name).font(.headline)
                                Text(source.confirmed ? loc("Confirmed source") : loc("Suggested payer group")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                            }
                            Spacer()
                            CurrencyText(amount: source.total, font: AppTheme.amountFont(.title2))
                        }
                        ProgressBar(progress: source.share)
                        Text(loc("%@ of recorded income · %d of 6 months with receipts", CurrencyFormatter.percent(source.share), source.monthsWithIncome))
                        Button(loc("Name and classify source")) { editing = source }.buttonStyle(SecondaryButtonStyle())
                        DisclosureGroup(loc("Monthly income history")) {
                            VStack(spacing: 6) {
                                ForEach(0..<6, id: \.self) { index in
                                    LabeledContent(DateFormat.monthYear(Calendar.current.addingMonths(index - 6, to: Calendar.current.startOfMonth(for: Date()))), value: CurrencyFormatter.shown(source.monthly[index]))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                        }
                    }
                }
            }
            if let largest = sources.first {
                let total = sources.reduce(0) { $0 + $1.total } / 6
                FinanceCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(loc("Income concentration scenario")).font(.headline)
                        Text(loc("Largest recorded source: %@ (%@).", largest.name, CurrencyFormatter.percent(largest.share)))
                        Text(loc("Recorded monthly average without this source: %@", CurrencyFormatter.shown(total - largest.total / 6)))
                        PlanningNote(text: loc("A historical scenario, not a prediction. Months with no receipts may reflect missing statements. Salary allocation can differ from the bank booking month."))
                    }
                }
            }
        }
        .refreshOnFinanceSave(id: "income-sources") {
            sources = IncomeSourceAnalytics.sources(transactions, rules: rules)
        }
        .sheet(item: $editing) { IncomeSourceEditor(source: $0, rules: rules) }
    }
}

private struct IncomeSourceEditor: View {
    let source: IncomeSourceSummary
    let rules: [IncomeSourceRule]
    @State private var name = ""
    @State private var category = "salary"
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    var body: some View {
        PlanningSheet(title: loc("Confirm income source"), error: error, save: save) {
            TextField(loc("Source name"), text: $name)
            Picker(loc("Source type"), selection: $category) {
                Text(loc("Salary")).tag("salary")
                Text(loc("Services or freelance")).tag("services")
                Text(loc("Rental income")).tag("rent")
                Text(loc("Dividends and interest")).tag("investment")
                Text(loc("Other")).tag("other")
            }
            PlanningNote(text: loc("Use the same source name to combine related payer groups. This label does not change bank movements or their categories."))
            ForEach(source.merchantKeys, id: \.self) { Text($0).font(.caption).textSelection(.enabled) }
        }
        .onAppear {
            name = source.name
            category = rules.first { source.merchantKeys.contains($0.merchantKey) }?.category ?? "salary"
        }
    }
    private func save() {
        do {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            // Validate all records before applying a multi-payer edit.
            let edits = source.merchantKeys.map { IncomeSourceRule(merchantKey: $0, name: trimmed, category: category) }
            try PlanningStore.saveBatch(edits.map { ($0.merchantKey, $0) }, in: context)
            dismiss()
        } catch { self.error = loc("Could not save: %@", error.localizedDescription) }
    }
}
