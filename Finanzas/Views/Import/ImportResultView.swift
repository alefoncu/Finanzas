import SwiftUI

struct ImportResultView: View {
    let model: ImportViewModel
    var onDone: () -> Void

    var body: some View {
        let result = model.result ?? ImportCommitResult()
        VStack(spacing: 22) {
            Spacer()
            Image(systemName: "checkmark.circle.fill").font(.system(size: 56)).foregroundStyle(AppTheme.positive)
            Text(loc("Import complete")).eyebrowStyle()
            Text(loc("%d movements imported", result.imported)).font(.title.weight(.semibold)).foregroundStyle(AppTheme.textPrimary)
            VStack(alignment: .leading, spacing: 8) {
                line(loc("%d duplicates ignored", result.duplicatesIgnored))
                if result.transfersMarked > 0 { line(loc("%d transfers between your accounts (not counted as income or expenses)", result.transfersMarked)) }
                line(loc("%d manually reviewed", result.reviewed))
                if result.rulesLearned > 0 { line(loc("%d new categorization rules saved", result.rulesLearned)) }
            }
            .font(.subheadline).foregroundStyle(AppTheme.textSecondary)
            Button(loc("Done"), action: onDone).buttonStyle(CompactPrimaryButtonStyle()).tint(AppTheme.accent).keyboardShortcut(.defaultAction)
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(24)
    }

    private func line(_ text: String) -> some View { Label(text, systemImage: "checkmark") }
}
