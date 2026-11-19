import SwiftUI

struct BudgetRow: View {
    let progress: BudgetProgress
    /// Share of the month gone; set only for the month in progress, to show the pace marker.
    var pace: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                CategoryIcon(category: progress.category, size: 28)
                Text(progress.category.displayName).font(.subheadline.weight(.medium)).foregroundStyle(AppTheme.textPrimary)
                Spacer()
                Text(CurrencyFormatter.percent(progress.fraction, digits: 0))
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(progress.isOver ? AppTheme.negative : (progress.isNearLimit ? AppTheme.warning : AppTheme.textPrimary))
            }
            ProgressBar(progress: progress.fraction, tint: progress.isNearLimit ? AppTheme.warningFill : progress.category.color, marker: pace)
            HStack {
                Text("\(CurrencyFormatter.shownCompact(progress.spent)) / \(CurrencyFormatter.shownCompact(progress.limit))")
                Spacer()
                Text(progress.isOver
                     ? loc("%@ over", CurrencyFormatter.shownCompact(-progress.remaining))
                     : loc("%@ left", CurrencyFormatter.shownCompact(progress.remaining)))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(AppTheme.textSecondary)
            if let pace, !progress.isOver, !progress.isNearLimit {
                paceCaption(pace)
            }
            if progress.isNearLimit {
                Label(loc("Close to the limit"), systemImage: "exclamationmark.circle").font(.caption.weight(.medium)).foregroundStyle(AppTheme.warning)
            }
            if progress.carriedOver > 0.005 {
                Label(loc("Includes %@ from last month", CurrencyFormatter.shownCompact(progress.carriedOver)), systemImage: "arrow.uturn.forward")
                    .font(.caption).foregroundStyle(AppTheme.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// The tick marks where the month stands; this line says what the bar's end is doing relative to it.
    @ViewBuilder private func paceCaption(_ pace: Double) -> some View {
        switch BudgetPace.status(spentFraction: progress.fraction, elapsed: pace) {
        case .ahead:
            Label(loc("Ahead of the month's pace"), systemImage: "speedometer").font(.caption).foregroundStyle(AppTheme.warning)
        case .behind:
            Label(loc("Below the month's pace"), systemImage: "checkmark.circle").font(.caption).foregroundStyle(AppTheme.positive)
        case .onPace:
            EmptyView()
        }
    }
}
