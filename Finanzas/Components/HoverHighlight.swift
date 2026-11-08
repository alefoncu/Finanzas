import SwiftUI

/// A quiet tint under the pointer, so rows that open something feel alive without extra chrome.
/// Honours Reduce Motion by changing without animation.
private struct HoverHighlight: ViewModifier {
    var cornerRadius: CGFloat = AppTheme.Radius.small
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(AppTheme.cardSecondary.opacity(hovering ? 0.8 : 0))
                    .padding(.horizontal, -8)
            }
            .onHover { hovering = $0 }
            .animation(reduceMotion ? nil : AppTheme.Motion.highlight, value: hovering)
    }
}

extension View {
    func hoverHighlight(cornerRadius: CGFloat = AppTheme.Radius.small) -> some View {
        modifier(HoverHighlight(cornerRadius: cornerRadius))
    }
}
