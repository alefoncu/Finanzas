import Foundation

struct NotificationPreferences: Equatable {
    var budgets = true
    var payments = true
    /// How many days before a due date the reminder fires.
    var leadDays = 1
    /// Hour of the day (local time) reminders are delivered at.
    var hour = 9

    static let enabledKey = "notificationsEnabled"
    static let budgetsKey = "notificationsBudgets"
    static let paymentsKey = "notificationsPayments"

    static func load(_ defaults: UserDefaults = .standard) -> NotificationPreferences {
        NotificationPreferences(
            budgets: defaults.object(forKey: budgetsKey) as? Bool ?? true,
            payments: defaults.object(forKey: paymentsKey) as? Bool ?? true
        )
    }
}

struct PlannedNotification: Equatable, Identifiable {
    enum Kind: String { case budget, loan, recurring, saving, review }
    let id: String
    let kind: Kind
    let title: String
    let body: String
    /// nil = deliver as soon as possible.
    let fireDate: Date?
}

/// Decides which local notifications should exist. Pure: the scheduling itself lives in `NotificationService`.
/// Messages never contain amounts, so nothing sensitive shows on a locked screen.
enum NotificationPlanner {
    static let idPrefix = "fin."

    static func plan(
        budgets: [BudgetProgress],
        loans: [Loan],
        recurring: [RecurringPayment],
        transactions: [FinanceTransaction],
        preferences: NotificationPreferences,
        delivered: Set<String>,
        now: Date = Date(),
        calendar: Calendar = .current,
        savingsPlan: SavingsPlan? = nil,
        spendingActions: [SpendingAction] = []
    ) -> [PlannedNotification] {
        var planned: [PlannedNotification] = []
        let month = monthKey(now, calendar: calendar)

        if preferences.budgets {
            for item in budgets where item.limit > 0 {
                let threshold = item.fraction >= 1 ? 100 : (item.fraction >= 0.8 ? 80 : 0)
                guard threshold > 0 else { continue }
                let id = "\(idPrefix)budget.\(item.category.rawValue).\(month).\(threshold)"
                // Once the 100 % alert is out, the 80 % one is moot.
                if delivered.contains(id) || (threshold == 80 && delivered.contains("\(idPrefix)budget.\(item.category.rawValue).\(month).100")) { continue }
                let title = threshold == 100 ? loc("Budget exceeded") : loc("Budget almost used")
                let body = threshold == 100
                    ? loc("You have gone over your %@ budget this month.", item.category.displayName)
                    : loc("You have used 80%% of your %@ budget this month.", item.category.displayName)
                planned.append(PlannedNotification(id: id, kind: .budget, title: title, body: body, fireDate: nil))
            }
        }

        if preferences.payments {
            let today = calendar.startOfDay(for: now)
            // No reminder for an instalment the bank has already charged this month.
            let charged = LoanAnalytics.chargedInstalments(loans, transactions: transactions, month: now, calendar: calendar)
            for loan in loans where loan.isActive && !charged.contains(loan.id) {
                let due = calendar.startOfDay(for: loan.nextPaymentDate)
                guard due >= today else { continue }
                let id = "\(idPrefix)loan.\(loan.id.uuidString).\(dayKey(due, calendar: calendar))"
                let name = loan.name.isEmpty ? loc("Loan") : loan.name
                if let item = reminder(id: id, kind: .loan, title: loc("Loan payment coming up"),
                                       body: loc("%@: payment due %@.", name, DateFormat.dayMonth(due)),
                                       due: due, preferences: preferences, delivered: delivered, now: now, calendar: calendar) { planned.append(item) }
            }
            for charge in RecurringAnalytics.schedule(confirmed: recurring, transactions: transactions, now: now, calendar: calendar) where !charge.isOverdue {
                let due = charge.date
                let id = "\(idPrefix)recurring.\(charge.payment.id.uuidString).\(dayKey(due, calendar: calendar))"
                if let item = reminder(id: id, kind: .recurring, title: loc("Recurring payment coming up"),
                                       body: loc("%@ is expected on %@.", charge.payment.name, DateFormat.dayMonth(due)),
                                       due: due, preferences: preferences, delivered: delivered, now: now, calendar: calendar) { planned.append(item) }
            }
        }
        if preferences.payments, let savingsPlan, savingsPlan.reminder, savingsPlan.monthlyContribution > 0 {
            let due = RecurringAnalytics.nextChargeDate(dayOfMonth: savingsPlan.day, now: now, calendar: calendar)
            let id = "\(idPrefix)saving.\(dayKey(due, calendar: calendar))"
            if let item = reminder(id: id, kind: .saving, title: loc("Savings plan reminder"),
                                  body: loc("Review your planned contribution and arrange it with your bank."), due: due,
                                  preferences: preferences, delivered: delivered, now: now, calendar: calendar) { planned.append(item) }
        }
        for action in spendingActions where action.status == "active" {
            let due = calendar.date(byAdding: .day, value: 30, to: calendar.startOfDay(for: action.startedAt))!
            let id = "\(idPrefix)review.\(TransactionFingerprint.normalize(action.id)).\(dayKey(due, calendar: calendar))"
            if let item = reminder(id: id, kind: .review, title: loc("Review your spending action"),
                                  body: loc("Your 30-day review is ready in Planning."), due: due,
                                  preferences: preferences, delivered: delivered, now: now, calendar: calendar) { planned.append(item) }
        }
        return planned
    }

    /// The reminder time is `leadDays` before the due day at the chosen hour. If that moment has passed but the
    /// payment is still ahead, it fires right away (once); payments further out than the lead time wait.
    private static func reminder(
        id: String, kind: PlannedNotification.Kind, title: String, body: String, due: Date,
        preferences: NotificationPreferences, delivered: Set<String>, now: Date, calendar: Calendar
    ) -> PlannedNotification? {
        guard !delivered.contains(id) else { return nil }
        let leadDay = calendar.date(byAdding: .day, value: -preferences.leadDays, to: due) ?? due
        let fire = calendar.date(bySettingHour: preferences.hour, minute: 0, second: 0, of: leadDay) ?? leadDay
        if fire > now { return PlannedNotification(id: id, kind: kind, title: title, body: body, fireDate: fire) }
        return PlannedNotification(id: id, kind: kind, title: title, body: body, fireDate: nil)
    }

    private static func monthKey(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month], from: date)
        return String(format: "%04d%02d", c.year ?? 0, c.month ?? 0)
    }

    private static func dayKey(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d%02d%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}
