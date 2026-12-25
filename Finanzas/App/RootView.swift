import SwiftUI
import SwiftData
import AppKit

/// Everything that wraps the main screen: lock, onboarding and the background chores (backups, reminders).
struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppLockController.self) private var lock
    @Environment(AppRouter.self) private var router
    @AppStorage(AppPreferences.onboardingDoneKey) private var onboardingDone = false

    @AppStorage(NotificationPreferences.enabledKey) private var notificationsEnabled = false
    @State private var reminderRefreshTask: Task<Void, Never>?

    var body: some View {
        @Bindable var router = router
        MainView()
            .lockGate(lock)
            .sheet(isPresented: $router.showWelcome) { OnboardingView() }
            .task { await launch(); scheduleReminders() }
            #if DEBUG
            .task { await SnapshotRunner.runIfRequested(router: router, context: context, lock: lock) }
            #endif
            .task {
                while !Task.isCancelled {
                    _ = await DailyPriceCoordinator.shared.refresh(context: context)
                    do { try await Task.sleep(for: .seconds(3600)) } catch { break }
                }
            }
            // Data saves invalidate reminders without subscribing the entire window
            // to every movement or scanning the history during navigation and layout.
            .onReceive(NotificationCenter.default.publisher(for: ModelContext.didSave)) { _ in scheduleReminders() }
            .onChange(of: notificationsEnabled) { scheduleReminders() }
            .saveFailureAlert()
            .onDisappear { reminderRefreshTask?.cancel() }
            // App-level activation (not the per-window scene phase), so moving between the app's own windows
            // (main and Settings) never counts as leaving the app.
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in lock.appResigned() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                Task { _ = await DailyPriceCoordinator.shared.refresh(context: context) }
                lock.appBecameActive()
                BackupCoordinator.runIfDue(context: context)
            }
            .onChange(of: lock.isLocked) { _, locked in if locked { router.dismissSheets() } }
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.screensDidSleepNotification)) { _ in lock.lockNow() }
            .onReceive(DistributedNotificationCenter.default().publisher(for: Notification.Name("com.apple.screenIsLocked"))) { _ in lock.lockNow() }
    }

    private func scheduleReminders() {
        reminderRefreshTask?.cancel()
        guard notificationsEnabled else { return }
        reminderRefreshTask = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
            guard !Task.isCancelled else { return }
            await NotificationService.shared.refresh(context: context)
        }
    }

    private func launch() async {
        do {
            try ImportClassificationRepair.repair(context: context) {
                _ = try BackupCoordinator.makeSafetyCopy(context: context)
            }
        } catch {
            ErrorLog.shared.record(.error, "import", "Classification repair failed.", error: error)
        }
        // Someone who already has data does not need the welcome tour.
        if !onboardingDone {
            let hasTransactions = ((try? context.fetchCount(FetchDescriptor<FinanceTransaction>())) ?? 0) > 0
            let hasLoans = ((try? context.fetchCount(FetchDescriptor<Loan>())) ?? 0) > 0
            if !hasTransactions && !hasLoans { router.showWelcome = true } else { onboardingDone = true }
        }
        BackupCoordinator.runIfDue(context: context)
    }
}
