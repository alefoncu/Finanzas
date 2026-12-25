import SwiftUI
import SwiftData
import Charts

struct IncomeSourcesView: View {
    let records: [PlanningRecord]
    let transactions: [FinanceTransaction]
    @State private var editing: IncomeSourceSummary?
    private var rules: [IncomeSourceRule] { (try? PlanningStore.values(records, as: IncomeSourceRule.self)) ?? [] }
    @State private var sources: [IncomeSourceSummary] = []

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.section) {
            if sources.isEmpty {
                EmptyStateView(symbol: "arrow.down.circle", title: loc("No income recorded yet."),
                               message: loc("No income recorded in the previous six full months. Add history to analyse sources."))
            } else {
                overview
                sourceList
            }
        }
        .refreshOnFinanceSave(id: "income-sources") {
            sources = IncomeSourceAnalytics.sources(transactions, rules: rules)
        }
        .sheet(item: $editing) { IncomeSourceEditor(source: $0, rules: rules) }
    }

    private struct MonthAmount: Identifiable {
        let month: Date
        let source: String
        let amount: Double
        var id: String { "\(source)-\(month.timeIntervalSinceReferenceDate)" }
    }

    private func month(_ index: Int) -> Date {
        Calendar.current.addingMonths(index - 6, to: Calendar.current.startOfMonth(for: Date()))
    }

    private var overview: some View {
        let total = sources.reduce(0) { $0 + $1.total }
        let average = total / 6
        let amounts = sources.flatMap { source in
            (0..<6).map { MonthAmount(month: month($0), source: source.name, amount: source.monthly[$0]) }
        }
        return FinanceCard(padding: 24) {
            VStack(alignment: .leading, spacing: 18) {
                HeroAmount(label: loc("Average monthly income, last six full months"), amount: average) {
                    if let largest = sources.first {
                        StatusChip(text: loc("%@ brings in %@", largest.name, CurrencyFormatter.percent(largest.share, digits: 0)),
                                   kind: largest.share > 0.8 ? .warning : .neutral)
                        Text(loc("Recorded monthly average without this source: %@", CurrencyFormatter.shown(average - largest.total / 6)))
                            .font(.callout).foregroundStyle(AppTheme.textSecondary)
                    }
                }
                Chart(amounts) { item in
                    BarMark(x: .value(loc("Month"), item.month, unit: .month), y: .value(loc("Income"), item.amount))
                        .foregroundStyle(by: .value(loc("Source"), item.source))
                        .cornerRadius(3)
                }
                .chartForegroundStyleScale(domain: sources.map(\.name),
                                           range: sources.indices.map { AppTheme.chartPalette[$0 % AppTheme.chartPalette.count] })
                .chartXAxis {
                    AxisMarks(values: .stride(by: .month)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).locale(AppPreferences.locale), centered: true)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine().foregroundStyle(AppTheme.separator)
                        AxisValueLabel { if let amount = value.as(Double.self) { Text(CurrencyFormatter.shownCompact(amount)) } }
                    }
                }
                .frame(height: 200)
                .accessibilityLabel(loc("Where your recorded income comes from"))
                PlanningNote(text: loc("Six completed budget months. Transfers between your accounts and purchase refunds are excluded. Confirm payer groups; different payers can belong to the same source."))
            }
        }
    }

    private var sourceList: some View {
        Panel(title: loc("Where your recorded income comes from")) {
            VStack(spacing: 0) {
                ForEach(Array(sources.enumerated()), id: \.element.id) { index, source in
                    if index > 0 { Divider().overlay(AppTheme.separator) }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            Circle().fill(AppTheme.chartPalette[index % AppTheme.chartPalette.count]).frame(width: 9, height: 9)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(source.name).font(.body.weight(.medium))
                                Text(((source.confirmed ? loc("Confirmed source") : loc("Suggested payer group")) + " · "
                                      + loc("%@ of recorded income · %d of 6 months with receipts", CurrencyFormatter.percent(source.share, digits: 0), source.monthsWithIncome)).keepingSeparators)
                                    .font(.callout).foregroundStyle(AppTheme.textSecondary)
                            }
                            Spacer(minLength: 8)
                            Text(CurrencyFormatter.shown(source.total)).font(.body.weight(.semibold).monospacedDigit())
                            Button(loc("Classify")) { editing = source }.buttonStyle(.bordered).controlSize(.small)
                                .help(loc("Name and classify source"))
                        }
                    }
                    .padding(.vertical, 10)
                }
            }
        }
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
