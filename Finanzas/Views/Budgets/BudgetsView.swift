import SwiftUI
import SwiftData

struct BudgetsView: View {
    @Query private var budgets: [Budget]
    @Query private var transactions: [FinanceTransaction]
    @Environment(\.modelContext) private var context
    @State private var showAdd = false
    @State private var selected: BudgetProgress?
    private let month = Date()

    private var progress: [BudgetProgress] {
        FinanceAnalytics.budgetProgress(budgets: budgets, transactions: transactions, month: month)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if progress.isEmpty {
                    EmptyStateView(
                        symbol: "gauge.with.dots.needle.33percent",
                        title: loc("Set limits for the categories that matter."),
                        actionTitle: loc("Create budget"), action: { showAdd = true }
                    )
                } else {
                    summary
                    ForEach(progress) { item in
                        Button { selected = item } label: {
                            FinanceCard { BudgetRow(progress: item, pace: BudgetPace.elapsedFraction(now: month)) }
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
            .padding(AppTheme.Spacing.screen)
            .contentColumn(maxWidth: 720)
        }
        .screenBackground()
        .navigationTitle(loc("Budgets"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showAdd = true } label: { Label(loc("Add budget"), systemImage: "plus") }
            }
        }
        .sheet(isPresented: $showAdd) { AddBudgetView(existing: budgets, onSave: { }) }
        .sheet(item: $selected) { item in BudgetDetailView(progress: item, month: month) }
    }

    private var summary: some View {
        let spent = progress.reduce(0) { $0 + $1.spent }
        let limit = progress.reduce(0) { $0 + $1.limit }
        return FinanceCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(loc("Total budgeted")).eyebrowStyle()
                HStack(alignment: .firstTextBaseline) {
                    CurrencyText(amount: spent, font: AppTheme.amountFont(.title))
                    Text("/ \(CurrencyFormatter.string(limit))").foregroundStyle(AppTheme.textSecondary)
                }
                ProgressBar(progress: limit > 0 ? spent / limit : 0)
            }
        }
    }
}

extension BudgetProgress: Hashable {
    func hash(into hasher: inout Hasher) { hasher.combine(category) }
}

struct AddBudgetView: View {
    let existing: [Budget]
    var preselected: FinanceCategory?
    var onSave: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var category: FinanceCategory = .supermarket
    @State private var limitText = ""
    @State private var carriesOver = false

    private var limit: Double? { AmountParser.parse(limitText).flatMap { $0 > 0 ? $0 : nil } }

    var body: some View {
        VStack(spacing: 0) {
            SheetTitle(title: loc("Monthly budget"))
            Form {
                Picker(loc("Category"), selection: $category) {
                    ForEach(FinanceCategory.expenseCategories) { Label($0.displayName, systemImage: $0.symbolName).tag($0) }
                }
                TextField(loc("Monthly limit"), text: $limitText, prompt: Text(loc("e.g. %@", CurrencyFormatter.editable(300))))
                    .multilineTextAlignment(.trailing)
                Toggle(loc("Carry unspent money over to the next month"), isOn: $carriesOver)
            }
            .formStyle(.grouped).scrollContentBackground(.hidden)
            Text(carriesOver
                 ? loc("Whatever you do not spend this month is added to next month's limit. Overspending is not carried forward.")
                 : loc("The limit applies from this month and carries over until you change it."))
                .font(.footnote).foregroundStyle(AppTheme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24)
            SheetFooter(confirmTitle: loc("Save"), isDisabled: limit == nil, onCancel: { dismiss() }, onConfirm: {
                guard let limit else { return }
                BudgetEditing.setLimit(category: category, limit: limit, month: Date(), carriesOver: carriesOver, existing: existing, context: context)
                if context.saveOrRollback("budgets") { onSave(); dismiss() }
            })
        }
        .sheetFrame(width: 440, height: 380)
        .sheetActionsTouchBar(confirmTitle: loc("Save"), isDisabled: limit == nil, onCancel: { dismiss() }, onConfirm: {
            guard let limit else { return }
            BudgetEditing.setLimit(category: category, limit: limit, month: Date(), carriesOver: carriesOver, existing: existing, context: context)
            if context.saveOrRollback("budgets") { onSave(); dismiss() }
        })
        .background(AppTheme.background)
        .onAppear {
            if let preselected { category = preselected }
            loadCurrent(for: category)
        }
        .onChange(of: category) { _, new in loadCurrent(for: new) }
    }

    /// Shows the budget now in force for the category (its limit and carry-over choice), or a blank one.
    private func loadCurrent(for category: FinanceCategory) {
        let current = FinanceAnalytics.effectiveBudgets(existing, month: Date()).first { $0.category == category }
        limitText = current.map { CurrencyFormatter.editable($0.monthlyLimit) } ?? ""
        carriesOver = current?.carriesOver ?? false
    }
}
