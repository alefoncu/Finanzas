import SwiftUI
import SwiftData

/// "Budgets by category" grid: every category with spending or a limit; the limit is edited in place.
struct BudgetSummaryCard: View {
    let cards: [BudgetCard]
    @Query private var budgets: [Budget]
    @Environment(\.modelContext) private var context

    private let columns = [GridItem(.adaptive(minimum: 190), spacing: 12, alignment: .top)]

    var body: some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 14) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text(loc("Budgets by category")).eyebrowStyle().fixedSize()
                        Spacer(minLength: 12)
                        legend.fixedSize()
                        allBudgetsLink.fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(loc("Budgets by category")).eyebrowStyle()
                            Spacer(minLength: 12)
                            allBudgetsLink
                        }
                        legend
                    }
                }
                if cards.isEmpty {
                    VStack(spacing: 6) {
                        Text(loc("Set limits for the categories that matter.")).font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                        NavigationLink { BudgetsView() } label: { Text(loc("Create budget")).foregroundStyle(AppTheme.accent) }.buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity, minHeight: 70)
                } else {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(cards) { card in BudgetTile(card: card, onCommit: { save(card.category, $0) }) }
                    }
                }
            }
        }
    }

    private var legend: some View {
        Text(loc("Amber when close, red when over")).font(.caption).foregroundStyle(AppTheme.textSecondary)
    }

    private var allBudgetsLink: some View {
        NavigationLink { BudgetsView() } label: { Text(loc("All budgets")).font(.footnote.weight(.semibold)).foregroundStyle(AppTheme.accent) }
            .buttonStyle(.plain)
    }

    private func save(_ category: FinanceCategory, _ limit: Double?) {
        if let limit, limit > 0 {
            BudgetEditing.setLimit(category: category, limit: limit, month: Date(), existing: budgets, context: context)
        } else {
            BudgetEditing.remove(category: category, from: Date(), existing: budgets, context: context)
        }
        context.saveOrRollback("budgets")
    }
}

private struct BudgetTile: View {
    let card: BudgetCard
    var onCommit: (Double?) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(card.category.displayName).font(.caption.weight(.medium)).foregroundStyle(AppTheme.textPrimary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                TextField(loc("No limit"), text: $text)
                    .textFieldStyle(.plain).multilineTextAlignment(.trailing)
                    .font(.caption.monospacedDigit()).frame(width: 64)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.quaternary))
                    .focused($focused)
                    .onSubmit { commit() }
                    .onChange(of: focused) { _, isFocused in if !isFocused { commit() } }
                    .accessibilityLabel(loc("Monthly limit for %@", card.category.displayName))
            }
            ProgressBar(progress: card.limit == nil ? 0 : card.fraction, tint: card.isNearLimit ? AppTheme.warningFill : card.category.color, height: 4, marker: card.limit == nil ? nil : BudgetPace.elapsedFraction())
            Text(caption).font(.caption2.monospacedDigit()).foregroundStyle(card.isOver ? AppTheme.negative : (card.isNearLimit ? AppTheme.warning : AppTheme.textSecondary))
            if card.carriedOver > 0.005 {
                Label(loc("Includes %@ from last month", CurrencyFormatter.shownCompact(card.carriedOver)), systemImage: "arrow.uturn.forward")
                    .font(.caption2).foregroundStyle(AppTheme.textSecondary).labelStyle(.titleAndIcon)
            }
        }
        .padding(12)
        .background(card.isOver ? AppTheme.negative.opacity(0.10) : (card.isNearLimit ? AppTheme.warningFill.opacity(0.14) : AppTheme.cardSecondary),
                    in: .rect(cornerRadius: AppTheme.Radius.small, style: .continuous))
        .onAppear { text = card.baseLimit.map { String(Int($0.rounded())) } ?? "" }
        .onChange(of: card.baseLimit) { _, new in if !focused { text = new.map { String(Int($0.rounded())) } ?? "" } }
        .accessibilityElement(children: .contain)
    }

    private var caption: String {
        guard let limit = card.limit else { return "\(CurrencyFormatter.shownCompact(card.spent)) · \(loc("no limit"))" }
        return card.isOver
            ? "\(CurrencyFormatter.shownCompact(card.spent)) · \(loc("%@ over", CurrencyFormatter.shownCompact(card.spent - limit)))"
            : "\(CurrencyFormatter.shownCompact(card.spent)) · \(loc("%@ left", CurrencyFormatter.shownCompact(limit - card.spent)))"
    }

    private func commit() {
        let parsed = AmountParser.parse(text)
        if text.trimmingCharacters(in: .whitespaces).isEmpty { if card.limit != nil { onCommit(nil) } }
        else if let parsed, parsed > 0, parsed != card.baseLimit { onCommit(parsed) }
    }
}
