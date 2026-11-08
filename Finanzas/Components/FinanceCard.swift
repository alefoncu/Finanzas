import SwiftUI

/// Stable content surface; Liquid Glass belongs to navigation and controls.
struct FinanceCard<Content: View>: View {
    var secondary = false
    var padding: CGFloat = AppTheme.Spacing.card
    /// Stretch to the height the row gives it, so side-by-side cards end on the same line.
    var fillsHeight = false
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil, alignment: fillsHeight ? .topLeading : .leading)
            .financeSurface(secondary: secondary)
    }
}
