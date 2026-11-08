import SwiftUI
import SwiftData

/// Shown on the dashboard when there is data but no recent backup.
struct BackupReminderCard: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @State private var status: BackupStatus = .notNeeded
    @State private var error: String?

    var body: some View {
        Group {
            if let text { card(text) }
        }
        .task { status = BackupCoordinator.status(context: context) }
    }

    private var text: String? {
        switch status {
        case .never: return loc("You have data but no backup yet. A copy protects you if something goes wrong with this Mac.")
        case .stale(_, let days): return loc("Your last backup is %d days old.", days)
        default: return nil
        }
    }

    private func card(_ text: String) -> some View {
        FinanceCard(secondary: true) {
            HStack(spacing: 12) {
                Image(systemName: "externaldrive.badge.exclamationmark").font(.title3).foregroundStyle(AppTheme.warning).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(text).font(.subheadline).foregroundStyle(AppTheme.textPrimary)
                    if let error { Text(error).font(.caption).foregroundStyle(AppTheme.negative) }
                }
                Spacer()
                Button(loc("Back up now")) { backUp() }.buttonStyle(CompactPrimaryButtonStyle())
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func backUp() {
        do {
            try BackupCoordinator.withService { _ = try $0.createBackup(from: context, kind: .manual) }
            error = nil
        } catch {
            ErrorLog.shared.record(.error, "backup", "Backup from the reminder failed.", error: error)
            self.error = error.localizedDescription
        }
        status = BackupCoordinator.status(context: context)
    }
}
