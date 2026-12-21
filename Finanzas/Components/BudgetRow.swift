import SwiftUI

/// One budget at a glance: what is left leads; the bar and one muted line back it up.
struct BudgetRow: View {
    let progress: BudgetProgress

    private var statusColor: Color {
        progress.isOver ? AppTheme.negative : (progress.isNearLimit ? AppTheme.warning : AppTheme.textPrimary)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                CategoryIcon(category: progress.category, size: 28)
                Text(progress.category.displayName).font(.subheadline.weight(.medium)).foregroundStyle(AppTheme.textPrimary)
                Spacer()
                Text(progress.isOver
                     ? loc("%@ over", CurrencyFormatter.shownCompact(-progress.remaining))
                     : loc("%@ left", CurrencyFormatter.shownCompact(progress.remaining)))
                    .font(.headline.monospacedDigit())
                    .foregroundStyle(statusColor)
            }
            ProgressBar(progress: progress.fraction, tint: progress.isNearLimit ? AppTheme.warningFill : progress.category.color)
            Text("\(CurrencyFormatter.shownCompact(progress.spent)) / \(CurrencyFormatter.shownCompact(progress.limit))")
                .font(.caption.monospacedDigit())
                .foregroundStyle(AppTheme.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}
