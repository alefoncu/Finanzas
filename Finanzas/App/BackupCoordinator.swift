import Foundation
import SwiftData

/// Glue between the backup services and the app: resolves the (possibly user-chosen) folder and logs failures.
@MainActor
enum BackupCoordinator {
    /// Runs `body` with a service pointing at the backup folder, with sandbox access open for the duration.
    static func withService<T>(defaults: UserDefaults = .standard, _ body: (AutoBackupService) throws -> T) rethrows -> T {
        let folder = BackupFolderStore.resolve(defaults: defaults)
        defer { folder.stop() }
        return try body(AutoBackupService(folder: folder.url, defaults: defaults))
    }

    static func runIfDue(context: ModelContext) {
        do {
            try withService { service in _ = try service.backupIfDue(from: context) }
        } catch {
            ErrorLog.shared.record(.error, "backup", "Automatic backup failed.", error: error)
        }
    }

    /// A safety copy of the current data, made before anything destructive (restore, delete all).
    @discardableResult
    static func makeSafetyCopy(context: ModelContext) throws -> BackupFile {
        try withService { try $0.createBackup(from: context, kind: .safety) }
    }

    static func status(context: ModelContext) -> BackupStatus {
        let hasData = ((try? context.fetchCount(FetchDescriptor<FinanceTransaction>())) ?? 0) > 0
            || ((try? context.fetchCount(FetchDescriptor<Loan>())) ?? 0) > 0
            || ((try? context.fetchCount(FetchDescriptor<InvestmentPosition>())) ?? 0) > 0
            || ((try? context.fetchCount(FetchDescriptor<SavingsGoal>())) ?? 0) > 0
            || ((try? context.fetchCount(FetchDescriptor<PlanningRecord>())) ?? 0) > 0
        return withService { $0.status(hasData: hasData) }
    }
}
