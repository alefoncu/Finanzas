import SwiftUI
import SwiftData

struct DashboardView: View {
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]
    @Query private var budgets: [Budget]
    @Query private var loans: [Loan]
    @Query private var loanPayments: [LoanPayment]
    @Query private var positions: [InvestmentPosition]
    @Query private var investmentTransactions: [InvestmentTransaction]
    @Query private var recurring: [RecurringPayment]
    @Query private var contributions: [GoalContribution]

    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Environment(AppLockController.self) private var lock
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(AppPreferences.openingBalanceKey) private var openingBalance = 0.0
    @AppStorage(AppPreferences.savingsTargetKey) private var savingsTarget = 0.0

    @State private var snapshot = DashboardSnapshot(month: Date())
    @State private var hasLoadedSnapshot = false
    @State private var now = Date()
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
            PageScroll {
                if !snapshot.hasTransactions && loans.isEmpty && positions.isEmpty {
                    emptyState
                } else {
                    dashboardLayout
                }
            }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .financeTouchBar(context: "dashboard", items: [
                .button(TouchBarButton(id: "notices", title: loc("Notices"),
                    symbol: noticeCount > 0 ? "bell.badge" : "bell", action: { router.showDashboardNotices = true })),
                .button(TouchBarButton(id: "importStatement", title: loc("Import statement"), symbol: "square.and.arrow.down",
                    action: { router.showImport = true }))
            ])
            .navigationTitle(loc("Dashboard"))
            .navigationSubtitle(DateFormat.monthYear(now).uppercasingFirstLetter)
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
            }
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

    // Answer first, then the month in three figures, then what needs attention, then analysis.
    @ViewBuilder
    private var dashboardLayout: some View {
        if let result = snapshot.safeToSpend {
            SafeToSpendCard(result: result, income: snapshot.income, expenses: snapshot.expenses)
        }

        TileRow {
            StatTile(title: loc("Spent this month"), value: CurrencyFormatter.shown(snapshot.expenses),
                     note: spendingNote.text, noteColor: spendingNote.color)
            StatTile(title: loc("Income this month"), value: CurrencyFormatter.shown(snapshot.income),
                     note: loc("Net: %@", CurrencyFormatter.shown(snapshot.available, signed: true)))
            StatTile(title: loc("Net worth"), value: CurrencyFormatter.shown(snapshot.netWorth.netWorth),
                     note: loc("Debt: %@", CurrencyFormatter.shown(snapshot.netWorth.debt)))
        }

        ColumnsLayout(minWidth: 270, spacing: AppTheme.Spacing.section) {
            upcomingPanel
            budgetsPanel
            recentPanel
        }

        ColumnsLayout(minWidth: 400, spacing: AppTheme.Spacing.section) {
            CategoryChart(categories: snapshot.categories, total: snapshot.expenses)
            MonthlySpendingChart(history: snapshot.history)
        }

        AdaptiveColumns(sideMin: 280, sideMax: 340, spacing: AppTheme.Spacing.section, primaryMin: 460) {
            if let comparison = snapshot.comparison { MonthComparisonCard(comparison: comparison) }
        } secondary: {
            NetWorthCard(summary: snapshot.netWorth, monthlyDebtPayments: snapshot.monthlyDebtPayments)
        }
    }

    private var spendingNote: (text: String?, color: Color) {
        guard let comparison = snapshot.comparison, comparison.previousExpenses > 0 else { return (nil, AppTheme.textSecondary) }
        let delta = comparison.expensesDelta
        if abs(delta) < 1 { return (loc("Same as last month"), AppTheme.textSecondary) }
        let amount = CurrencyFormatter.shown(abs(delta), fractionDigits: 0...0)
        return delta > 0
            ? (loc("%@ more than by this day last month", amount), AppTheme.negative)
            : (loc("%@ less than by this day last month", amount), AppTheme.positive)
    }

    private var upcomingPanel: some View {
        Panel(title: loc("Next 14 days"), actionTitle: loc("Fixed expenses"),
              action: { router.selection = .recurring }, fillsHeight: true) {
            if snapshot.upcoming.isEmpty {
                quiet(loc("No payments expected in the next two weeks."))
            } else {
                VStack(spacing: 0) {
                    ForEach(snapshot.upcoming.prefix(5)) { item in
                        AmountRow(title: item.title,
                                  detail: item.isOverdue ? loc("Overdue") + " · " + DateFormat.dayMonth(item.date) : DateFormat.weekdayDayMonth(item.date),
                                  amount: CurrencyFormatter.shown(item.amount)) {
                            Image(systemName: item.kind == .loan ? "creditcard" : "repeat")
                                .foregroundStyle(item.isOverdue ? AppTheme.warning : AppTheme.textSecondary)
                                .frame(width: 20).accessibilityHidden(true)
                        }
                    }
                }
                Text(loc("Total: %@", CurrencyFormatter.shown(snapshot.upcoming.reduce(0) { $0 + $1.amount })))
                    .font(.callout.weight(.medium)).foregroundStyle(AppTheme.textSecondary)
            }
        }
    }

    /// Only what needs a decision; when nothing does, the closest to the limit.
    private var budgetsPanel: some View {
        let limited = snapshot.budgets.sorted { $0.fraction > $1.fraction }
        let atRisk = limited.filter { $0.isOver || $0.isNearLimit }
        let shown = Array((atRisk.isEmpty ? limited : atRisk).prefix(3))
        return Panel(title: atRisk.isEmpty ? loc("Budgets") : loc("Budgets to watch"), actionTitle: loc("See all"),
                     action: { router.selection = .budgets }, fillsHeight: true) {
            if shown.isEmpty {
                quiet(loc("Set limits for the categories that matter."))
                Button(loc("Create budget")) { router.selection = .budgets }.buttonStyle(SecondaryButtonStyle())
            } else {
                VStack(spacing: 4) {
                    ForEach(shown) { item in
                        BudgetLine(category: item.category, spent: item.spent, limit: item.limit)
                    }
                }
                if atRisk.isEmpty {
                    Label(loc("All budgets are on track."), systemImage: "checkmark.circle")
                        .font(.callout).foregroundStyle(AppTheme.positive)
                }
            }
        }
    }

    private var recentPanel: some View {
        Panel(title: loc("Recent transactions"), actionTitle: loc("See all"),
              action: { router.selection = .transactions }, fillsHeight: true) {
            if snapshot.recent.isEmpty {
                quiet(loc("No transactions yet."))
            } else {
                VStack(spacing: 0) {
                    ForEach(snapshot.recent) { tx in
                        NavigationLink(value: tx) {
                            AmountRow(title: tx.displayTitle,
                                      detail: DateFormat.dayMonth(tx.date) + " · " + (tx.isInternalTransfer ? loc("Transfers") : tx.category.displayName),
                                      amount: CurrencyFormatter.shown(tx.signedAmount, signed: true),
                                      amountColor: tx.isInternalTransfer ? AppTheme.textSecondary : (tx.type == .income ? AppTheme.positive : AppTheme.textPrimary)) {
                                Image(systemName: tx.isInternalTransfer ? "arrow.left.arrow.right" : tx.category.symbolName)
                                    .foregroundStyle(tx.isInternalTransfer ? AppTheme.textSecondary : tx.category.color)
                                    .frame(width: 20).accessibilityHidden(true)
                            }
                        }
                        .buttonStyle(.plain)
                        .hoverHighlight()
                    }
                }
            }
        }
    }

    private func quiet(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(AppTheme.textSecondary)
            .fixedSize(horizontal: false, vertical: true).padding(.vertical, 6)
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
        .sheetFrame(width: 620, height: 580)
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
            positions: positions, investmentTransactions: investmentTransactions, recurring: recurring, openingBalance: openingBalance,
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
