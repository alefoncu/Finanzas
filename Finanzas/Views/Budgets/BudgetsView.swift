import SwiftUI
import SwiftData

struct BudgetsView: View {
    @Query private var budgets: [Budget]
    @Query private var transactions: [FinanceTransaction]
    @State private var showAdd = false
    @State private var selected: BudgetProgress?
    @State private var adding: CategoryTotal?
    private let month = Date()

    private var progress: [BudgetProgress] {
        FinanceAnalytics.budgetProgress(budgets: budgets, transactions: transactions, month: month)
    }

    /// Spending that no limit covers.
    private var unlimited: [CategoryTotal] {
        let limited = Set(progress.map(\.category))
        return FinanceAnalytics.expensesByCategory(transactions, month: month).filter { !limited.contains($0.category) && $0.amount > 0 }
    }

    var body: some View {
        let progress = progress
        PageScroll {
            if progress.isEmpty {
                EmptyStateView(
                    symbol: "chart.pie",
                    title: loc("Set limits for the categories that matter."),
                    actionTitle: loc("Create budget"), action: { showAdd = true }
                )
            } else {
                summary(progress)
                let attention = progress.filter { $0.isOver || $0.isNearLimit }.sorted { $0.fraction > $1.fraction }
                let fine = progress.filter { !$0.isOver && !$0.isNearLimit }.sorted { $0.fraction > $1.fraction }
                ColumnsLayout(minWidth: 320, spacing: AppTheme.Spacing.section) {
                    if !attention.isEmpty { group(loc("Needs attention"), attention) }
                    if !fine.isEmpty { group(loc("On track"), fine) }
                }
            }
            if !unlimited.isEmpty { unlimitedPanel }
        }
        .navigationTitle(loc("Budgets"))
        .navigationSubtitle(DateFormat.monthYear(month).uppercasingFirstLetter)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showAdd = true } label: { Label(loc("Add budget"), systemImage: "plus") }
            }
        }
        .sheet(isPresented: $showAdd) { AddBudgetView(existing: budgets, onSave: { }) }
        .sheet(item: $adding) { AddBudgetView(existing: budgets, preselected: $0.category, onSave: { }) }
        .sheet(item: $selected) { item in BudgetDetailView(progress: item, month: month) }
    }

    private func summary(_ progress: [BudgetProgress]) -> some View {
        let spent = progress.reduce(0) { $0 + $1.spent }
        let limit = progress.reduce(0) { $0 + $1.limit }
        let left = limit - spent
        let over = progress.filter(\.isOver).count
        let days = Calendar.current.remainingDaysInMonth(from: month)
        let elapsed = BudgetPace.elapsedFraction(now: month)
        return FinanceCard(padding: 24) {
            HeroAmount(label: left >= 0 ? loc("Left in your budgets for %d days", days) : loc("Over your budgets this month"),
                       amount: abs(left), color: left >= 0 ? AppTheme.textPrimary : AppTheme.negative) {
                if over > 0 {
                    StatusChip(text: over == 1 ? loc("1 category over its limit") : loc("%d categories over their limit", over), kind: .bad)
                } else {
                    StatusChip(text: loc("No category over its limit"), kind: .good)
                }
                ProgressBar(progress: limit > 0 ? spent / limit : 0, height: 7, marker: elapsed)
                    .padding(.top, 6)
                HStack {
                    Text(loc("%@ spent of %@ budgeted", CurrencyFormatter.shown(spent), CurrencyFormatter.shown(limit)))
                    Spacer(minLength: 8)
                    Text(loc("The mark is today"))
                }
                .font(.callout).foregroundStyle(AppTheme.textSecondary)
            }
        }
    }

    private func group(_ title: String, _ items: [BudgetProgress]) -> some View {
        Panel(title: title, fillsHeight: true) {
            VStack(spacing: 2) {
                ForEach(items) { item in
                    Button { selected = item } label: {
                        BudgetLine(category: item.category, spent: item.spent, limit: item.limit)
                    }
                    .buttonStyle(.plain)
                    .hoverHighlight()
                    .accessibilityHint(loc("Opens the details"))
                    if item.id != items.last?.id { Divider().overlay(AppTheme.separator) }
                }
            }
        }
    }

    private var unlimitedPanel: some View {
        Panel(title: loc("Without a limit")) {
            VStack(spacing: 0) {
                ForEach(unlimited) { item in
                    HStack(spacing: 12) {
                        Image(systemName: item.category.symbolName).foregroundStyle(item.category.color).frame(width: 18)
                            .accessibilityHidden(true)
                        Text(item.category.displayName).font(.body.weight(.medium))
                        Spacer(minLength: 8)
                        Text(CurrencyFormatter.shown(item.amount)).font(.body.monospacedDigit())
                        Button(loc("Set limit")) { adding = item }.buttonStyle(.bordered).controlSize(.small)
                    }
                    .padding(.vertical, 6)
                    if item.id != unlimited.last?.id { Divider().overlay(AppTheme.separator) }
                }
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
