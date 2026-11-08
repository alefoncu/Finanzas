import Foundation
import SwiftData
import UserNotifications

/// Schedules the planner's output with the system. Everything is local; nothing is sent anywhere.
@MainActor
final class NotificationService {
    static let shared = NotificationService()
    private let deliveredKey = "notificationsDelivered"
    private var center: UNUserNotificationCenter { .current() }

    func requestAuthorization() async -> Bool {
        do { return try await center.requestAuthorization(options: [.alert, .sound]) }
        catch {
            ErrorLog.shared.record(.warning, "notifications", "Authorization request failed.", error: error)
            return false
        }
    }

    func isAuthorized() async -> Bool {
        let settings = await center.notificationSettings()
        return settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
    }

    func removeAll() async {
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(NotificationPlanner.idPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
    }

    /// Rebuilds the pending reminders from the current data and delivers the alerts that are due now.
    func refresh(context: ModelContext, now: Date = Date(), defaults: UserDefaults = .standard) async {
        guard defaults.bool(forKey: NotificationPreferences.enabledKey), await isAuthorized() else { return }
        do {
            let transactions = try context.fetch(FetchDescriptor<FinanceTransaction>())
            let planning = try context.fetch(FetchDescriptor<PlanningRecord>())
            let budgets = FinanceAnalytics.budgetProgress(budgets: try context.fetch(FetchDescriptor<Budget>()), transactions: transactions, month: now)
            let plan = NotificationPlanner.plan(
                budgets: budgets, loans: try context.fetch(FetchDescriptor<Loan>()),
                recurring: try context.fetch(FetchDescriptor<RecurringPayment>()), transactions: transactions,
                preferences: NotificationPreferences.load(defaults), delivered: delivered(defaults), now: now,
                savingsPlan: try PlanningStore.value(planning, as: SavingsPlan.self),
                spendingActions: try PlanningStore.values(planning, as: SpendingAction.self)
            )
            await removeAll()
            var sentNow: [String] = []
            for item in plan.prefix(60) {
                let content = UNMutableNotificationContent()
                content.title = item.title
                content.body = item.body
                content.sound = .default
                let trigger: UNNotificationTrigger
                if let fire = item.fireDate {
                    trigger = UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: fire), repeats: false)
                } else {
                    trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
                    sentNow.append(item.id)
                }
                try await center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
            }
            remember(sentNow, defaults: defaults)
        } catch {
            ErrorLog.shared.record(.warning, "notifications", "Could not refresh the reminders.", error: error)
        }
    }

    private func delivered(_ defaults: UserDefaults) -> Set<String> {
        Set(defaults.stringArray(forKey: deliveredKey) ?? [])
    }

    private func remember(_ ids: [String], defaults: UserDefaults) {
        guard !ids.isEmpty else { return }
        defaults.set(Array((ids + (defaults.stringArray(forKey: deliveredKey) ?? [])).prefix(200)), forKey: deliveredKey)
    }
}
