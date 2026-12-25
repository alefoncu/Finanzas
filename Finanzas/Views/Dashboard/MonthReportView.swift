import SwiftUI
import SwiftData

/// One short page: what you spent, how it compares with last month and what to watch.
struct MonthReportView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @State private var month = MonthReport.defaultMonth(today: Date())
    @State private var snapshot: DashboardSnapshot?

    private var today: Date { Date() }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            Divider()
            ScrollView {
                if let snapshot {
                    content(snapshot)
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 160)
                }
            }
            Divider()
            HStack {
                Spacer()
                Button(loc("Close")) { router.showMonthReport = false }
                    .buttonStyle(CompactPrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .sheetFrame(width: 620, height: 720)
        .screenBackground()
        .task(id: month) { load() }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(loc("Month summary")).font(.title2.weight(.semibold))
                Text(DateFormat.monthYear(month).uppercasingFirstLetter).font(.subheadline).foregroundStyle(AppTheme.textSecondary)
            }
            Spacer()
            HStack(spacing: 4) {
                Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel(loc("Previous month"))
                Button { shift(1) } label: { Image(systemName: "chevron.right") }
                    .disabled(!MonthReport.canAdvance(from: month, today: today))
                    .accessibilityLabel(loc("Next month"))
            }
        }
    }

    @ViewBuilder
    private func content(_ s: DashboardSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 6) {
                Text(loc("You spent")).font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                CurrencyText(amount: s.expenses, font: AppTheme.amountFont(.largeTitle))
                if let c = s.comparison { versus(c) }
            }
            if let c = s.comparison {
                MonthComparisonCard(comparison: c)
            } else {
                HStack(spacing: 28) {
                    figure(loc("Income"), s.income)
                    figure(loc("Net"), s.income - s.expenses, signed: true)
                }
            }
            if !s.categories.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(loc("Where it went")).font(.headline)
                    ForEach(s.categories.prefix(3)) { item in
                        HStack {
                            Label(item.category.displayName, systemImage: item.category.symbolName)
                            Spacer()
                            Text(CurrencyFormatter.percent(item.share, digits: 0)).foregroundStyle(AppTheme.textSecondary)
                            CurrencyText(amount: item.amount, font: .subheadline.weight(.semibold).monospacedDigit())
                        }
                    }
                }
            }
            watch(s)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func versus(_ c: MonthComparison) -> some View {
        let flat = abs(c.expensesDelta) < 0.005
        let text: String
        if flat {
            text = loc("Same as last month")
        } else if let relative = c.expensesRelative {
            text = loc("%@ vs last month", CurrencyFormatter.percent(relative, signed: true, digits: 0))
        } else {
            text = CurrencyFormatter.shown(c.expensesDelta, signed: true)
        }
        let color = flat ? AppTheme.textSecondary : (c.expensesDelta > 0 ? AppTheme.negative : AppTheme.positive)
        return Label(text, systemImage: flat ? "equal" : (c.expensesDelta > 0 ? "arrow.up.right" : "arrow.down.right"))
            .font(.subheadline.weight(.semibold)).foregroundStyle(color)
    }

    private func figure(_ title: String, _ amount: Double, signed: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline).foregroundStyle(AppTheme.textSecondary)
            CurrencyText(amount: amount, signed: signed, font: AppTheme.amountFont(.title2))
        }
    }

    @ViewBuilder
    private func watch(_ s: DashboardSnapshot) -> some View {
        let over = s.budgets.filter(\.isOver)
        let near = s.budgets.filter(\.isNearLimit)
        VStack(alignment: .leading, spacing: 10) {
            Text(loc("Keep an eye on")).font(.headline)
            if over.isEmpty && near.isEmpty {
                Label(loc("No budget is overrun."), systemImage: "checkmark.circle").foregroundStyle(AppTheme.positive)
            }
            ForEach(over) { budget in
                line(budget, color: AppTheme.negative, symbol: "exclamationmark.circle.fill")
            }
            ForEach(near) { budget in
                line(budget, color: AppTheme.warning, symbol: "exclamationmark.triangle.fill")
            }
        }
    }

    private func line(_ budget: BudgetProgress, color: Color, symbol: String) -> some View {
        HStack {
            Label(budget.category.displayName, systemImage: symbol).foregroundStyle(color)
            Spacer()
            Text(loc("%@ of %@", CurrencyFormatter.shown(budget.spent), CurrencyFormatter.shown(budget.limit)))
                .font(.subheadline.monospacedDigit()).foregroundStyle(AppTheme.textSecondary)
        }
    }

    private func shift(_ delta: Int) {
        guard let next = Calendar.current.date(byAdding: .month, value: delta, to: month) else { return }
        month = Calendar.current.startOfMonth(for: next)
    }

    private func load() {
        snapshot = nil
        snapshot = MonthSummaryService.snapshot(in: context, now: MonthReport.referenceDate(for: month, today: today), includeDetails: true)
    }
}
