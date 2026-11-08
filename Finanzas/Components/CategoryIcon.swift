import SwiftUI

struct CategoryIcon: View {
    let category: FinanceCategory
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: category.symbolName)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(category.labelColor)
            .frame(width: size, height: size)
            .background(category.color.opacity(0.10), in: RoundedRectangle(cornerRadius: AppTheme.Radius.small))
            .accessibilityHidden(true)
    }
}
