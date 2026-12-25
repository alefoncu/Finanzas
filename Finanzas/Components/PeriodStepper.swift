import SwiftUI

/// Previous / next controls shared by every month or year picker, so they look and read the same everywhere.
/// The optional title sits between the two buttons.
struct PeriodStepper: View {
    var title: String?
    var minTitleWidth: CGFloat = 140
    var canGoNext = true
    /// Larger hit targets for a screen's main month control.
    var large = false
    let previous: () -> Void
    let next: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: previous) { Image(systemName: "chevron.left").frame(width: 14, height: 14) }
                .accessibilityLabel(loc("Previous month"))
                .help(loc("Previous month"))
            if let title { Text(title.uppercasingFirstLetter).font(.subheadline.weight(.medium)).frame(minWidth: minTitleWidth) }
            Button(action: next) { Image(systemName: "chevron.right").frame(width: 14, height: 14) }
                .accessibilityLabel(loc("Next month"))
                .help(loc("Next month"))
                .disabled(!canGoNext)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
        .controlSize(large ? .regular : .small)
        .tint(AppTheme.accent)
    }
}
