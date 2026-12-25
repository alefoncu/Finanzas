import SwiftUI
import Charts
import SwiftData

struct DebtPlansView: View {
    let records: [PlanningRecord]
    let loans: [Loan]
    @State private var settings = DebtPlanSettings()
    @State private var results: [DebtPlanResult] = []
    @State private var selected: DebtStrategy = .avalanche
    @State private var showSettings = false
    private var signature: String {
        loans.map { "\($0.id)|\($0.currentBalance)|\($0.monthlyPayment)|\($0.annualInterestRate)" }.joined() + records.filter { $0.kind == DebtPlanSettings.kind }.map { String($0.updatedAt.timeIntervalSince1970) }.joined()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SectionHeader(title: loc("Compare repayment strategies"), actionTitle: loc("Configure comparison")) {
                showSettings = true
            }
            PlanningNote(text: [
                loc("The same monthly budget is used in all three plans. Freed payments are redirected to the remaining debts. The simulation begins next month using current balances."),
                loc("Snowball: smallest balance first. Avalanche: highest nominal rate first. Hybrid: clear one debt below your threshold, then use avalanche."),
                loans.contains(where: { $0.isActive && $0.isRevolving }) ? loc("Revolving cards are approximated with the fixed payment you confirm. Variable payments, rate reviews and new purchases are not modelled.") : ""
            ].filter { !$0.isEmpty }.joined(separator: "\n\n"))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240))], alignment: .leading, spacing: 14) {
                ForEach(results) { result in
                    FinanceCard {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(result.strategy.title).font(.headline)
                            if result.isComplete, let last = result.rows.last {
                                CurrencyText(amount: result.totalCost, font: AppTheme.amountFont(.title2))
                                Text(loc("Estimated interest and fees")).font(.caption)
                                Text(loc("%d months · %@", result.rows.count, DateFormat.monthYear(last.date)))
                                Text(loc("Interest %@ · fees %@", CurrencyFormatter.shown(result.interest), CurrencyFormatter.shown(result.fees))).font(.caption)
                                if let first = result.payoffOrder.first, let loan = loans.first(where: { $0.id == first }) {
                                    Text(loc("First cleared: %@", loan.name)).font(.caption)
                                }
                            } else { PlanningNote(text: result.error ?? loc("No result")) }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            if let cheapest = results.filter(\.isComplete).min(by: { $0.totalCost < $1.totalCost }) {
                Text(loc("Lowest estimated cost under these assumptions: %@.", cheapest.strategy.title)).font(.callout)
                Chart(results.filter(\.isComplete)) { result in
                    ForEach(result.rows) { row in
                        LineMark(x: .value(loc("Month"), row.date), y: .value(loc("Debt balance"), row.balance))
                            .foregroundStyle(by: .value(loc("Strategy"), result.strategy.title))
                    }
                }
                .chartYAxis {
                    AxisMarks { value in
                        AxisGridLine().foregroundStyle(AppTheme.separator)
                        AxisValueLabel { if let amount = value.as(Double.self) { Text(CurrencyFormatter.shownCompact(amount)) } }
                    }
                }
                .frame(height: 240).accessibilityLabel(loc("Debt balance by repayment strategy"))
            }
            Picker(loc("Monthly schedule"), selection: $selected) {
                ForEach(DebtStrategy.allCases) { Text($0.title).tag($0) }
            }.pickerStyle(.segmented)
            if let result = results.first(where: { $0.strategy == selected }), !result.rows.isEmpty {
                LabeledContent(loc("Payoff order"), value: result.payoffOrder.compactMap { id in loans.first { $0.id == id }?.name }.joined(separator: " → "))
                DisclosureGroup(loc("Monthly payments and payoff order")) {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(result.rows) { row in
                            DisclosureGroup {
                                ForEach(loans.filter { row.payments[$0.id] != nil }) { loan in
                                    LabeledContent(loan.name, value: CurrencyFormatter.shown(row.payments[loan.id] ?? 0))
                                }
                                LabeledContent(loc("Interest"), value: CurrencyFormatter.shown(row.interest))
                                LabeledContent(loc("Fees"), value: CurrencyFormatter.shown(row.fees))
                                ForEach(row.cleared, id: \.self) { id in
                                    Text(loc("Cleared: %@", loans.first { $0.id == id }?.name ?? loc("Loan"))).foregroundStyle(AppTheme.positive)
                                }
                            } label: {
                                HStack {
                                    Text(DateFormat.monthYear(row.date))
                                    Spacer()
                                    Text(loc("Pay %@ · balance %@", CurrencyFormatter.shown(row.paid), CurrencyFormatter.shown(row.balance)))
                                }.font(.callout)
                            }
                        }
                    }.padding(.top, 12)
                }
            }
            PlanningNote(text: loc("A mathematical scenario. Contract fees, changing rates and payment dates can change the actual outcome. No payment is made by the app."))
        }
        .labeledContentStyle(SummaryRowStyle())
        .task(id: signature) {
            settings = (try? PlanningStore.value(records, as: DebtPlanSettings.self)) ?? DebtPlanSettings()
            results = DebtStrategy.allCases.map { DebtPayoffPlanner.simulate(loans, settings: settings, strategy: $0) }
        }
        .sheet(isPresented: $showSettings) { DebtPlanEditor(settings: settings, loans: loans) }
    }
}

private struct DebtPlanEditor: View {
    @State var settings: DebtPlanSettings
    let loans: [Loan]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    var body: some View {
        PlanningSheet(title: loc("Configure comparison"), error: error, save: save) {
            PlanningNumberField(title: loc("Extra monthly budget"), value: $settings.extraMonthly)
            PlanningNumberField(title: loc("Hybrid small-debt threshold"), value: $settings.hybridThreshold)
            PlanningNumberField(title: loc("Extra repayment fee assumption (%)"), value: $settings.extraFeePercent)
            PlanningNote(text: loc("Use a fee assumption that fits the included contracts, or compare debts separately. Zero means fees are excluded, not that your lender charges none."))
            Section(loc("Included debts")) {
                ForEach(loans.filter(\.isActive)) { loan in
                    Toggle(isOn: Binding(get: { !settings.excludedIDs.contains(loan.id) }, set: { included in
                        settings.excludedIDs.removeAll { $0 == loan.id }
                        if !included { settings.excludedIDs.append(loan.id) }
                    })) {
                        VStack(alignment: .leading) {
                            Text(loan.name)
                            Text(loc("%@ balance · %@ payment · %@ nominal rate", CurrencyFormatter.shown(loan.currentBalance), CurrencyFormatter.shown(loan.monthlyPayment), CurrencyFormatter.percent(loan.annualInterestRate / 100))).font(.caption)
                        }
                    }
                }
            }
            Toggle(loc("I confirm constant rates, fixed payments and no new borrowing for this scenario."), isOn: $settings.assumptionsConfirmed)
        }
    }
    private func save() {
        do { try PlanningStore.save(settings, in: context); dismiss() }
        catch { self.error = loc("Could not save: %@", error.localizedDescription) }
    }
}
