// Hallmark · Workbench · native macOS · existing teal tokens
// Pre-emit critique: Philosophy 5 · Hierarchy 5 · Execution 4 · Specificity 5 · Restraint 5 · Variety 4
import SwiftUI
import SwiftData

struct DashboardView: View {
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]
    @Query private var budgets: [Budget]
    @Query private var loans: [Loan]
    @Query private var loanPayments: [LoanPayment]
    @Query private var positions: [InvestmentPosition]
    @Query private var recurring: [RecurringPayment]
    @Query private var contributions: [GoalContribution]

    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Environment(AppLockController.self) private var lock
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppPreferences.openingBalanceKey) private var openingBalance = 0.0
    @AppStorage(AppPreferences.savingsTargetKey) private var savingsTarget = 0.0

    @State private var snapshot = DashboardSnapshot(month: Date())
    @State private var hasLoadedSnapshot = false
    @State private var now = Date()
    // Budgets are core to the month, so they start open; the choice is remembered.
    @AppStorage("dashboardBudgetsExpanded") private var showBudgets = true
    @State private var backupPending = false
    @AppStorage("dismissedRecurringSuggestions") private var dismissedRaw = ""
    @AppStorage("dashboard.reviewedNotices") private var reviewedNotices = "[]"
    @AppStorage("dashboard.noticesSnoozedUntil") private var snoozedUntil = 0.0

    private var reviewedKeys: Set<String> {
        Set((try? JSONDecoder().decode([String].self, from: Data(reviewedNotices.utf8))) ?? [])
    }

    private var unreadInsights: [Insight] {
        DashboardNoticePolicy.unread(snapshot.insights, month: now, reviewed: reviewedKeys)
    }

    private var backupKey: String {
        "backup-\(Calendar.current.component(.year, from: now))-\(Calendar.current.component(.month, from: now))"
    }

    private var noticeCount: Int {
        unreadInsights.count + (backupPending && !reviewedKeys.contains(backupKey) ? 1 : 0)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if !snapshot.hasTransactions && loans.isEmpty && positions.isEmpty {
                    emptyState.padding(AppTheme.Spacing.screen).contentColumn(maxWidth: 640)
                } else {
                    VStack(alignment: .leading, spacing: AppTheme.Spacing.section) {
                        dashboardLayout
                    }
                    .padding(AppTheme.Spacing.screen)
                    .contentColumn(maxWidth: 1240)
                }
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .screenBackground()
            .financeTouchBar(context: "dashboard", items: [
                .button(TouchBarButton(id: "notices", title: loc("Notices"),
                    symbol: noticeCount > 0 ? "bell.badge" : "bell", action: { router.showDashboardNotices = true })),
                .button(TouchBarButton(id: "importStatement", title: loc("Import statement"), symbol: "square.and.arrow.down",
                    action: { router.showImport = true }))
            ])
            .navigationTitle(DateFormat.monthYear(now))
            .sheet(isPresented: Binding(get: { router.showDashboardNotices }, set: { router.showDashboardNotices = $0 }), onDismiss: {
                // Closing with Escape postpones interruptions too; the bell stays available.
                snoozedUntil = Date().addingTimeInterval(24 * 60 * 60).timeIntervalSince1970
                backupPending = needsBackup()
            }) {
                noticePanel
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { router.showDashboardNotices = true } label: {
                        Label(noticeCount > 0 ? loc("Notices (%d)", noticeCount) : loc("Notices"),
                              systemImage: noticeCount > 0 ? "bell.badge.fill" : "bell")
                    }
                    .help(loc("Review your financial notices"))
                    .accessibilityLabel(noticeCount > 0 ? loc("Notices (%d)", noticeCount) : loc("Notices"))
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { router.showAddTransaction = true } label: { Label(loc("Add"), systemImage: "plus") }
                        .help(loc("Add transaction"))
                }
            }
            .settingsToolbar()
            .navigationDestination(for: FinanceTransaction.self) { TransactionDetailView(transaction: $0) }
            .refreshOnFinanceSave(id: [now.hashValue, dismissedRaw.hashValue, openingBalance.hashValue, savingsTarget.hashValue]) { refresh() }
            .onChange(of: lock.isLocked) { _, locked in
                if !locked { now = Date() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { now = Date() }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            EmptyStateView(
                symbol: "chart.pie",
                title: loc("Your financial story starts here."),
                message: loc("Add your first transaction or import a bank statement to see your month at a glance."),
                actionTitle: loc("Add transaction"),
                action: { router.showAddTransaction = true }
            )
            Button(loc("Import bank statement")) { router.showImport = true }.buttonStyle(SecondaryButtonStyle())
        }
    }

    // One reading direction; secondary information never becomes a permanent side rail.
    // Each pair sits side by side only while both halves fit, so the window can be any width.
    @ViewBuilder
    private var dashboardLayout: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.section) {
            AdaptiveColumns(primaryMin: 340) {
                if let result = snapshot.safeToSpend { SafeToSpendCard(result: result, prominent: true) }
            } secondary: {
                FinancialOverviewView(snapshot: snapshot)
            }

            AdaptiveColumns(primaryMin: 340) {
                recentActivity
            } secondary: {
                wealth
            }

            if let comparison = snapshot.comparison {
                VStack(alignment: .leading, spacing: AppTheme.Spacing.item) {
                    sectionTitle(loc("Compared with last month"))
                    MonthComparisonCard(comparison: comparison)
                }
            }

            if let result = snapshot.safeToSpend, !snapshot.monthTransactions.isEmpty {
                MonthTideCard(transactions: snapshot.monthTransactions, result: result)
            }

            VStack(alignment: .leading, spacing: AppTheme.Spacing.item) {
                sectionTitle(loc("Understand your spending"))
                AdaptiveColumns(primaryMin: 420) {
                    CategoryChart(categories: snapshot.categories, total: snapshot.expenses)
                } secondary: {
                    MonthlySpendingChart(history: snapshot.history)
                }
            }

            DisclosureGroup(isExpanded: $showBudgets) {
                BudgetSummaryCard(cards: snapshot.budgetCards).padding(.top, AppTheme.Spacing.item)
            } label: {
                sectionTitle(loc("Plan your month"))
            }
            .tint(AppTheme.accent)
            .animation(reduceMotion ? nil : AppTheme.Motion.layout, value: showBudgets)

            PlanningLink(tab: .opportunities)
            PlanningLink(tab: .income)
        }
    }

    private var recentActivity: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.item) {
            sectionTitle(loc("Recent activity"))
            RecentTransactionsView(transactions: snapshot.monthTransactions, limit: 5) {
                router.selection = .transactions
            }
        }
    }

    private var wealth: some View {
        VStack(alignment: .leading, spacing: AppTheme.Spacing.item) {
            sectionTitle(loc("Your financial position"))
            NetWorthCard(summary: snapshot.netWorth, monthlyDebtPayments: snapshot.monthlyDebtPayments)
            Button { router.selection = .loans } label: {
                MetricCard(title: loc("Credit card payments"),
                           amount: snapshot.creditCardPayments,
                           subtitle: loc("Paid this month · view details"), symbol: "creditcard")
            }
            .buttonStyle(.plain)
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        SectionTitle(title)
    }

    private var noticePanel: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Label(loc("Your financial notices"), systemImage: "bell.badge")
                        .font(.title2.weight(.semibold))
                    Text(loc("Important changes and questions, all in one place."))
                        .font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                }
                Spacer()
                Button { router.showDashboardNotices = false } label: {
                    Image(systemName: "xmark")
                }
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel(loc("Close"))
            }
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    BackupReminderCard()
                    if snapshot.insights.isEmpty && !backupPending {
                        Label(loc("No notices need your attention right now."), systemImage: "checkmark.circle")
                            .foregroundStyle(AppTheme.positive).padding(.vertical, 24)
                    } else if !snapshot.insights.isEmpty {
                        InsightsCard(insights: DashboardNoticePolicy.ordered(snapshot.insights))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                Button(loc("Remind me tomorrow")) { router.showDashboardNotices = false }
                    .buttonStyle(SecondaryButtonStyle())
                Spacer()
                Button(loc("Mark as reviewed"), action: markNoticesReviewed)
                .buttonStyle(CompactPrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .sheetFrame(width: 620, height: 540)
        .sheetActionsTouchBar(cancelTitle: loc("Remind me tomorrow"), confirmTitle: loc("Mark as reviewed"),
                              onCancel: { router.showDashboardNotices = false }, onConfirm: markNoticesReviewed)
        .screenBackground()
    }

    private func markNoticesReviewed() {
        var keys = reviewedKeys
        keys.formUnion(snapshot.insights.map { DashboardNoticePolicy.key($0, month: now) })
        keys.insert(backupKey)
        // Bound persisted history while retaining the current month's decisions.
        let prefix = "\(Calendar.current.component(.year, from: now))-\(Calendar.current.component(.month, from: now)):"
        keys = Set(keys.filter { $0.hasPrefix(prefix) || $0 == backupKey })
        if let data = try? JSONEncoder().encode(Array(keys)), let value = String(data: data, encoding: .utf8) {
            reviewedNotices = value
        }
        router.showDashboardNotices = false
    }

    private func needsBackup() -> Bool {
        switch BackupCoordinator.status(context: context) {
        case .never, .stale: return true
        default: return false
        }
    }

    private func refresh() {
        let updated = DashboardSnapshot.make(
            transactions: transactions, budgets: budgets, loans: loans, loanPayments: loanPayments,
            positions: positions, recurring: recurring, openingBalance: openingBalance,
            savingsTarget: savingsTarget, now: now, contributions: contributions,
            dismissedRecurringKeys: Set(dismissedRaw.split(separator: "\n").map(String.init))
        )
        backupPending = needsBackup()
        if hasLoadedSnapshot {
            snapshot = updated
        } else {
            // Match other screens: first presentation shows real data without
            // animating amounts, bars or layout from the empty placeholder.
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                snapshot = updated
                hasLoadedSnapshot = true
            }
        }
        if scenePhase == .active && !lock.isLocked && !router.showDashboardNotices && !router.showWelcome &&
            !router.showImport && !router.showAddTransaction && !router.showReport &&
            DashboardNoticePolicy.shouldPresent(unreadInsights,
                backupPending: backupPending && !reviewedKeys.contains(backupKey),
                snoozedUntil: Date(timeIntervalSince1970: snoozedUntil), now: now) {
            router.showDashboardNotices = true
        }
    }
}

#if DEBUG
#Preview("Populated") {
    DashboardView()
        .modelContainer(PreviewData.container())
        .environment(AppRouter())
        .environment(AppLockController())
        .preferredColorScheme(.dark)
}

#Preview("Empty") {
    DashboardView()
        .modelContainer(PreviewData.container(populated: false))
        .environment(AppRouter())
        .environment(AppLockController())
}
#endif
