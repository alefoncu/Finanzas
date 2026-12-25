import SwiftUI
import SwiftData

/// Mac shell: sidebar with every screen, grouped and a prominent "Add transaction" action.
struct MainView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Environment(\.undoManager) private var undoManager
    @Environment(\.openSettings) private var openSettings

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// No section cross-fade with Reduce Motion, nor while screenshots are being taken.
    private var still: Bool {
        #if DEBUG
        if SnapshotRunner.isActive { return true }
        #endif
        return reduceMotion
    }

    var body: some View {
        @Bindable var router = router
        NavigationSplitView {
            List(selection: $router.selection) {
                ForEach(SidebarGroup.allCases) { group in
                    if let title = group.title {
                        Section(title) { ForEach(group.sections) { navigationRow($0) } }
                    } else {
                        ForEach(group.sections) { navigationRow($0) }
                    }
                }
            }
            .listStyle(.sidebar)
            // Like Reminders or Notes: the main "new" action sits at the bottom of the sidebar.
            .safeAreaInset(edge: .bottom, spacing: 0) { sidebarFooter }
            .navigationSplitViewColumnWidth(min: 240, ideal: 250, max: 300)
        } detail: {
            GeometryReader { geometry in
                ZStack {
                    sectionContent
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .id(router.selection)
                        .transition(still ? .identity : .opacity)
                }
                .animation(still ? nil : AppTheme.Motion.navigation, value: router.selection)
            }
        }
        .frame(minWidth: 720, minHeight: 540)
        .financeTouchBar()
        .sheet(isPresented: $router.showAddTransaction) { AddTransactionView() }
        .sheet(isPresented: $router.showImport) { ImportStatementView() }
        .sheet(isPresented: $router.showReport) { ReportExportView() }
        .sheet(isPresented: $router.showPalette) { CommandPaletteView() }
        .sheet(isPresented: $router.showMonthReport) { MonthReportView() }
        .onAppear { context.undoManager = undoManager }
        .onChange(of: undoManager) { _, manager in context.undoManager = manager }
    }

    private var sidebarFooter: some View {
        HStack(spacing: 8) {
            Button { router.showAddTransaction = true } label: {
                // A narrower saved sidebar gets the short word instead of a cut-off one.
                ViewThatFits(in: .horizontal) {
                    Label(loc("Add transaction"), systemImage: "plus").fixedSize()
                    Label(loc("Add"), systemImage: "plus")
                }
                .frame(maxWidth: .infinity)
            }
            .accessibilityLabel(loc("Add transaction"))
            .buttonStyle(.borderedProminent)
            .help(loc("Add transaction") + " (⌘N)")
            Button { openSettings() } label: { Image(systemName: "gearshape") }
                .buttonStyle(.bordered)
                .help(loc("Settings") + " (⌘,)")
                .accessibilityLabel(loc("Settings"))
        }
        .controlSize(.large)
        .padding(12)
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch router.selection {
        case .dashboard: DashboardView()
        case .transactions: TransactionsView()
        case .budgets: NavigationStack { BudgetsView() }
        case .goals: PlanningView(tab: .savings)
        case .income: PlanningView(tab: .income)
        case .recurring: RecurringView()
        case .loans: LoansView()
        case .investments: InvestmentsView()
        case .independence: PlanningView(tab: .independence)
        }
    }

    private func navigationRow(_ section: AppSection) -> some View {
        Label(section.title, systemImage: section.symbol).tag(section)
    }
}
