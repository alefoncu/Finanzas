import SwiftUI
import SwiftData

/// Mac shell: sidebar with the main areas and a prominent "Add transaction" action.
struct MainView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.modelContext) private var context
    @Environment(\.undoManager) private var undoManager

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        @Bindable var router = router
        NavigationSplitView {
            List(selection: $router.selection) {
                Section(loc("Day to day")) {
                    navigationRow(.dashboard)
                    navigationRow(.transactions)
                    navigationRow(.recurring)
                }
                Section(loc("Your future")) {
                    navigationRow(.planning)
                    navigationRow(.loans)
                    navigationRow(.investments)
                }
            }
            .listStyle(.sidebar)
            // Like Reminders or Notes: the main "new" action sits at the bottom of the sidebar.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button { router.showAddTransaction = true } label: {
                    Label(loc("Add transaction"), systemImage: "plus.circle.fill")
                        .font(.system(size: 13, weight: .medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.borderless)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .help(loc("Add transaction") + " (⌘N)")
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 240, max: 300)
        } detail: {
            GeometryReader { geometry in
                ZStack {
                    sectionContent
                        .frame(width: geometry.size.width, height: geometry.size.height)
                        .id(router.selection)
                        .transition(reduceMotion ? .identity : .opacity)
                }
                .animation(reduceMotion ? nil : AppTheme.Motion.navigation, value: router.selection)
            }
        }
        .frame(minWidth: 720, minHeight: 540)
        .financeTouchBar()
        .sheet(isPresented: $router.showAddTransaction) { AddTransactionView() }
        .sheet(isPresented: $router.showImport) { ImportStatementView() }
        .sheet(isPresented: $router.showReport) { ReportExportView() }
        .onAppear { context.undoManager = undoManager }
        .onChange(of: undoManager) { _, manager in context.undoManager = manager }
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch router.selection {
        case .dashboard: DashboardView()
        case .transactions: TransactionsView()
        case .recurring: RecurringView()
        case .loans: LoansView()
        case .investments: InvestmentsView()
        case .planning: PlanningView()
        }
    }

    private func navigationRow(_ section: AppSection) -> some View {
        Label {
            Text(section.title).font(.system(size: 13, weight: .medium))
                .padding(.vertical, 5)
        } icon: {
            Image(systemName: section.symbol).font(.system(size: 15, weight: .medium))
        }
        .tag(section)
    }
}
