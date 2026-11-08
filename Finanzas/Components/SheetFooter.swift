import SwiftUI

/// The button row of a macOS sheet: Cancel, then the default action, both on the trailing edge at standard size.
struct SheetFooter: View {
    var cancelTitle: String = loc("Cancel")
    let confirmTitle: String
    var isDisabled = false
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Spacer(minLength: 0)
            Button(cancelTitle, action: onCancel).keyboardShortcut(.cancelAction)
            Button(confirmTitle, action: onConfirm)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(isDisabled)
        }
        .controlSize(.large)
        .padding(.horizontal, 20).padding(.vertical, 16)
    }
}

/// The title row of a sheet. Plain text: the sheet's own footer carries the buttons.
struct SheetTitle: View {
    let title: String
    var body: some View {
        Text(title).font(.headline).foregroundStyle(AppTheme.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }
}
