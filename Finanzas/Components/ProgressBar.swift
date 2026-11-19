import SwiftUI

/// Elegant progress bar. Overflow (>100 %) is shown with a rose tone and an end marker,
/// not by flooding the screen with red.
struct ProgressBar: View {
    let progress: Double
    var tint: Color = AppTheme.accent
    var height: CGFloat = 8
    /// A tick at this share of the bar (0...1), e.g. how much of the month has passed.
    var marker: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    private var clamped: Double { min(max(progress, 0), 1) }
    private var overflow: Bool { progress > 1 }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(AppTheme.separator.opacity(0.8))
                Capsule()
                    .fill(overflow ? AppTheme.negative : tint)
                    .frame(width: max(height, proxy.size.width * clamped))
                    .opacity(progress <= 0 ? 0 : 1)
                // Overflow must not rely on the rose tone alone (System Settings › Accessibility › Differentiate Without Color).
                if overflow && differentiateWithoutColor {
                    Image(systemName: "exclamationmark")
                        .font(.system(size: max(height - 1, 7), weight: .heavy))
                        .foregroundStyle(AppTheme.onAccent)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 3)
                        .accessibilityHidden(true)
                }
                if let marker {
                    Capsule()
                        .fill(AppTheme.textPrimary.opacity(0.7))
                        .frame(width: 2, height: height + 6)
                        .offset(x: min(max(marker, 0), 1) * proxy.size.width - 1, y: 0)
                        .accessibilityHidden(true)
                }
            }
        }
        .frame(height: height)
        .animation(reduceMotion ? nil : AppTheme.Motion.value, value: clamped)
        .transaction { transaction in
            if reduceMotion {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
        .accessibilityElement()
        .accessibilityLabel(loc("Progress"))
        .accessibilityValue(CurrencyFormatter.percent(progress, digits: 0))
    }
}
