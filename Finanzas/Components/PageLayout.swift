import SwiftUI

/// The scaffold shared by every section: one scroll view, one margin, one reading width.
struct PageScroll<Content: View>: View {
    var maxWidth: CGFloat = AppTheme.contentWidth
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: AppTheme.Spacing.section) { content }
                .padding(AppTheme.Spacing.screen)
                .contentColumn(maxWidth: maxWidth)
        }
        .screenBackground()
    }
}

/// A card with its title inside, and at most one quiet action on the right.
struct Panel<Content: View>: View {
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?
    var fillsHeight = false
    @ViewBuilder var content: Content

    var body: some View {
        FinanceCard(fillsHeight: fillsHeight) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(AppTheme.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    if let actionTitle, let action {
                        Button(actionTitle, action: action)
                            .buttonStyle(.plain).font(.callout.weight(.medium)).foregroundStyle(AppTheme.accent)
                    }
                }
                content
            }
        }
    }
}

/// The one large figure of a screen: label, amount and, below, whatever explains it.
struct HeroAmount<Detail: View>: View {
    let label: String
    let amount: Double
    var code: String = AppPreferences.currencyCode
    var color: Color = AppTheme.textPrimary
    @ViewBuilder var detail: Detail

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).eyebrowStyle()
            FittingCurrencyText(amount: amount, code: code, sizes: (44, 36, 28), weight: .bold, color: color, tracking: -0.8)
                .fontDesign(.rounded)
            detail
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A secondary figure, sized for a row of two to four.
struct StatTile: View {
    let title: String
    let value: String
    var note: String?
    var noteColor: Color = AppTheme.textSecondary

    var body: some View {
        FinanceCard(padding: 16, fillsHeight: true) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).eyebrowStyle().lineLimit(1)
                Text(value).font(.system(size: 22, weight: .semibold).monospacedDigit())
                    .foregroundStyle(AppTheme.textPrimary).lineLimit(1).minimumScaleFactor(0.8)
                if let note {
                    Text(note).font(.callout).foregroundStyle(noteColor)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// "Label … value" inside a card: value on the right, or underneath when both don't fit on one line.
/// (`LabeledContent` outside a `Form` leaves the value glued to its label.)
struct SummaryRowStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                configuration.label.fixedSize()
                Spacer(minLength: 12)
                configuration.content.monospacedDigit().fixedSize()
            }
            VStack(alignment: .leading, spacing: 2) {
                configuration.label.fixedSize(horizontal: false, vertical: true)
                configuration.content.monospacedDigit().foregroundStyle(AppTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Equal-width tiles in a row, or stacked when the window is narrow.
struct TileRow<Content: View>: View {
    var minWidth: CGFloat = 190
    @ViewBuilder var content: Content

    var body: some View {
        ColumnsLayout(minWidth: minWidth, spacing: AppTheme.Spacing.section) { content }
    }
}

/// As many equal columns as fit; cards in a row share one height and the last row takes the full width.
struct ColumnsLayout: Layout {
    var minWidth: CGFloat
    var spacing: CGFloat

    private func rows(_ subviews: Subviews, width: CGFloat) -> [(items: [LayoutSubview], itemWidth: CGFloat, height: CGFloat)] {
        let columns = max(1, min(subviews.count, Int((width + spacing) / (minWidth + spacing))))
        return stride(from: 0, to: subviews.count, by: columns).map { start in
            let items = Array(subviews[start..<min(start + columns, subviews.count)])
            let itemWidth = (width - spacing * CGFloat(items.count - 1)) / CGFloat(items.count)
            let height = items.map { $0.sizeThatFits(ProposedViewSize(width: itemWidth, height: nil)).height }.max() ?? 0
            return (items, itemWidth, height)
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? minWidth * CGFloat(subviews.count)
        let all = rows(subviews, width: width)
        return CGSize(width: width, height: all.reduce(0) { $0 + $1.height } + spacing * CGFloat(all.count - 1))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            var x = bounds.minX
            for item in row.items {
                item.place(at: CGPoint(x: x, y: y), anchor: .topLeading,
                           proposal: ProposedViewSize(width: row.itemWidth, height: row.height))
                x += row.itemWidth + spacing
            }
            y += row.height + spacing
        }
    }
}

/// A short status in words, with an icon, so it never depends on colour alone.
struct StatusChip: View {
    enum Kind { case good, warning, bad, neutral }
    let text: String
    var kind: Kind = .neutral

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.callout.weight(.semibold))
            .foregroundStyle(ink)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(ink.opacity(0.10), in: .rect(cornerRadius: AppTheme.Radius.chip))
            .fixedSize(horizontal: false, vertical: true)
    }

    private var symbol: String {
        switch kind {
        case .good: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .bad: return "exclamationmark.octagon.fill"
        case .neutral: return "info.circle"
        }
    }

    private var ink: Color {
        switch kind {
        case .good: return AppTheme.positive
        case .warning: return AppTheme.warning
        case .bad: return AppTheme.negative
        case .neutral: return AppTheme.textSecondary
        }
    }
}

/// A two-line list row with a leading symbol and a trailing amount.
struct AmountRow<Leading: View>: View {
    let title: String
    var detail: String?
    let amount: String
    var amountColor: Color = AppTheme.textPrimary
    @ViewBuilder var leading: Leading

    var body: some View {
        HStack(spacing: 12) {
            leading
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(AppTheme.textPrimary).lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true).help(title)
                if let detail { Text(detail).font(.callout).foregroundStyle(AppTheme.textSecondary).lineLimit(1) }
            }
            Spacer(minLength: 8)
            Text(amount).font(.body.weight(.semibold).monospacedDigit()).foregroundStyle(amountColor).lineLimit(1)
        }
        .padding(.vertical, 7)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A category budget in one compact block: name, state in words, bar with today's mark.
struct BudgetLine: View {
    let category: FinanceCategory
    let spent: Double
    let limit: Double
    var marker: Double? = BudgetPace.elapsedFraction()

    private var isOver: Bool { spent > limit }
    private var isNear: Bool { !isOver && limit > 0 && spent / limit >= FinanceAnalytics.budgetWarningFraction }
    private var ink: Color { isOver ? AppTheme.negative : (isNear ? AppTheme.warning : AppTheme.textSecondary) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: category.symbolName).foregroundStyle(category.color).frame(width: 18)
                    .accessibilityHidden(true)
                Text(category.displayName).font(.body.weight(.medium)).foregroundStyle(AppTheme.textPrimary).lineLimit(1)
                Spacer(minLength: 8)
                if isOver || isNear {
                    Image(systemName: isOver ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(ink).accessibilityHidden(true)
                }
                Text(isOver ? loc("%@ over", CurrencyFormatter.shownCompact(spent - limit))
                            : loc("%@ left", CurrencyFormatter.shownCompact(limit - spent)))
                    .font(.callout.weight(.semibold).monospacedDigit()).foregroundStyle(ink)
            }
            ProgressBar(progress: limit > 0 ? spent / limit : 0,
                        tint: isNear ? AppTheme.warningFill : AppTheme.accent, height: 6, marker: marker)
            Text(loc("%@ of %@", CurrencyFormatter.shownCompact(spent), CurrencyFormatter.shownCompact(limit)))
                .font(.caption.monospacedDigit()).foregroundStyle(AppTheme.textSecondary)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
