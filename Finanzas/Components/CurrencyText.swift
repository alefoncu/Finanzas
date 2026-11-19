import SwiftUI

/// Money text uses the standard SwiftUI numeric transition.
/// It deliberately has no `minimumScaleFactor`: in compact rows that shrank some amounts to an unreadable size.
struct CurrencyText: View {
    let amount: Double
    var code: String = AppPreferences.currencyCode
    var signed = false
    var font: Font = AppTheme.amountFont(.title2)
    var color: Color = AppTheme.textPrimary
    var fractionDigits: ClosedRange<Int>?
    /// Ledger rows opt out so scanning or editing never rolls every visible amount.
    var animatesChanges = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AppPreferences.hideAmountsKey) private var hideAmounts = false

    var body: some View {
        Text(CurrencyFormatter.shown(amount, code: code, signed: signed, fractionDigits: fractionDigits, hidden: hideAmounts))
            .accessibilityLabel(hideAmounts ? loc("Amount hidden") : CurrencyFormatter.string(amount, code: code, signed: signed, fractionDigits: fractionDigits))
            .font(font)
            .foregroundStyle(color)
            .lineLimit(1)
            .contentTransition(reduceMotion || !animatesChanges ? .identity : .numericText(value: amount))
            .animation(reduceMotion || !animatesChanges ? nil : AppTheme.Motion.value, value: amount)
            .transaction { transaction in
                if reduceMotion || !animatesChanges {
                    transaction.animation = nil
                    transaction.disablesAnimations = true
                }
            }
    }
}

extension Double {
    /// Positive → green, negative → rose, zero → neutral.
    var signColor: Color {
        if self > 0.004 { return AppTheme.positive }
        if self < -0.004 { return AppTheme.negative }
        return AppTheme.textSecondary
    }
}

/// A big amount that steps down through three sizes until it fits, instead of being cut off with "…".
/// (It does not use `minimumScaleFactor`, which made some amounts shrink to an unreadable size.)
struct FittingCurrencyText: View {
    let amount: Double
    var code: String = AppPreferences.currencyCode
    /// Largest first, e.g. `(56, 44, 34)`.
    let sizes: (CGFloat, CGFloat, CGFloat)
    var weight: Font.Weight = .semibold
    var color: Color = AppTheme.textPrimary
    var tracking: CGFloat = 0

    var body: some View {
        ViewThatFits(in: .horizontal) {
            amountText(sizes.0).fixedSize(horizontal: true, vertical: false)
            amountText(sizes.1).fixedSize(horizontal: true, vertical: false)
            amountText(sizes.2)
        }
    }

    private func amountText(_ size: CGFloat) -> some View {
        CurrencyText(amount: amount, code: code, font: .system(size: size, weight: weight).monospacedDigit(), color: color)
            .tracking(tracking * size / sizes.0)
    }
}
