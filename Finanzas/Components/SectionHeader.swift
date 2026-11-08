import SwiftUI

struct SectionHeader: View {
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: AppTheme.Spacing.item) {
                SectionTitle(title).fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: AppTheme.Spacing.item)
                actionButton
            }
            VStack(alignment: .leading, spacing: AppTheme.Spacing.item) {
                SectionTitle(title).fixedSize(horizontal: false, vertical: true)
                actionButton
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder private var actionButton: some View {
        if let actionTitle, let action {
            Button(actionTitle, action: action)
                .buttonStyle(SecondaryButtonStyle())
                .fixedSize(horizontal: true, vertical: false)
        }
    }
}
