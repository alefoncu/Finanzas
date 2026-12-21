import SwiftUI
import SwiftData

enum PlanningTab: String, CaseIterable, Identifiable {
    case savings, income, independence
    var id: String { rawValue }
    var title: String {
        switch self {
        case .savings: return loc("Goals and savings")
        case .income: return loc("Income")
        case .independence: return loc("Financial independence")
        }
    }
    /// Short label so all five areas fit as segments in a typical window.
    var shortTitle: String {
        switch self {
        case .savings: return loc("Savings")
        case .income: return loc("Income")
        case .independence: return loc("Independence")
        }
    }
}

struct PlanningView: View {
    /// The area to show; the enclosing section supplies the selector.
    let tab: PlanningTab
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showCreateGoal = false
    @Query private var records: [PlanningRecord]
    @Query private var transactions: [FinanceTransaction]
    @Query private var loans: [Loan]
    @Query private var goals: [SavingsGoal]
    @Query private var contributions: [GoalContribution]
    @Query private var recurring: [RecurringPayment]
    @Query private var positions: [InvestmentPosition]

    private var readError: String? {
        do { for record in records { try PlanningStore.validate(record) }; return nil }
        catch { return loc("A saved plan could not be read. Restore a valid backup before editing it.") }
    }

    var body: some View {
        @Bindable var router = router
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    if let readError { Text(readError).foregroundStyle(AppTheme.negative) }
                    else {
                        content
                    }
                }
                .padding(AppTheme.Spacing.screen)
                .contentColumn(maxWidth: 1080)
            }
            .screenBackground()
            .financeTouchBar(context: "planning", primary: planningTouchBarPrimary, isPresented: showCreateGoal)
            .navigationTitle(tab.title)
            .navigationDestination(for: FinanceTransaction.self) { TransactionDetailView(transaction: $0) }
            .navigationDestination(for: SavingsGoal.self) { GoalDetailView(goal: $0) }
            .settingsToolbar()
        }
    }

    private var planningTouchBarPrimary: TouchBarButton {
        switch tab {
        case .savings:
            return TouchBarButton(id: "planningAction", title: loc("Create goal"), symbol: "plus", prominent: true,
                                  action: { showCreateGoal = true })
        case .income:
            return TouchBarButton(id: "planningAction", title: loc("Fixed expenses"), symbol: "repeat",
                                  action: { router.selection = .commitments; router.commitmentTab = .recurring })
        case .independence:
            return TouchBarButton(id: "planningAction", title: loc("Investments"), symbol: "chart.line.uptrend.xyaxis",
                                  action: { router.selection = .wealth; router.wealthTab = .investments })
        }
    }

    @ViewBuilder private var content: some View {
        switch tab {
        case .savings:
            VStack(alignment: .leading, spacing: AppTheme.Spacing.section) {
                GoalsView(showAdd: $showCreateGoal)
                Divider()
                SavingsPlanningView(records: records, transactions: transactions, goals: goals, contributions: contributions)
            }
        case .income:
            IncomeSourcesView(records: records, transactions: transactions)
        case .independence: FinancialIndependenceView(records: records, transactions: transactions, positions: positions, goals: goals, contributions: contributions)
        }
    }
}

struct PlanningSheet<Content: View>: View {
    let title: String
    let error: String?
    let save: () -> Void
    @ViewBuilder var content: () -> Content
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            SheetTitle(title: title)
            Form { content() }.formStyle(.grouped)
            if let error { Text(error).foregroundStyle(AppTheme.negative).font(.callout).padding(.horizontal, 20) }
            SheetFooter(confirmTitle: loc("Save"), onCancel: { dismiss() }, onConfirm: save)
        }.sheetFrame(width: 620, height: 700)
            .sheetActionsTouchBar(confirmTitle: loc("Save"), onCancel: { dismiss() }, onConfirm: save)
            .screenBackground()
    }
}

struct PlanningNumberField: View {
    var title: String
    @Binding var value: Double
    var body: some View {
        TextField(title, value: $value, format: .number.precision(.fractionLength(0...2)))
    }
}

/// Explanatory text stays out of the way: one small button reveals it on demand.
struct PlanningNote: View {
    var text: String
    @State private var isShown = false

    var body: some View {
        // Short notes are just the information; only long explanations fold away.
        if text.count <= 110 {
            Text(text).font(.callout).foregroundStyle(AppTheme.textSecondary).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            folded.frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var folded: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button { isShown.toggle() } label: {
                Label(isShown ? loc("Hide explanation") : loc("How does this work?"), systemImage: "questionmark.circle")
                    .font(.footnote.weight(.medium))
            }
            .buttonStyle(.plain)
            .foregroundStyle(AppTheme.accent)
            if isShown {
                Text(text).font(.callout).foregroundStyle(AppTheme.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
