import SwiftUI
import SwiftData

enum PlanningTab: String, CaseIterable, Identifiable {
    case savings, debt, opportunities, income, independence
    var id: String { rawValue }
    var title: String {
        switch self {
        case .opportunities: return loc("Spending opportunities")
        case .debt: return loc("Debt plans")
        case .savings: return loc("Goals and savings")
        case .income: return loc("Income")
        case .independence: return loc("Financial independence")
        }
    }
    /// Short label so all five areas fit as segments in a typical window.
    var shortTitle: String {
        switch self {
        case .opportunities: return loc("Spending")
        case .debt: return loc("Debt")
        case .savings: return loc("Savings")
        case .income: return loc("Income")
        case .independence: return loc("Independence")
        }
    }
}

struct PlanningView: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showIncomeGrowth = false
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
                    ViewThatFits(in: .horizontal) {
                        Picker(loc("Planning area"), selection: $router.planningTab) {
                            ForEach(PlanningTab.allCases) { Text($0.title).tag($0) }
                        }.pickerStyle(.segmented).labelsHidden()
                        Picker(loc("Planning area"), selection: $router.planningTab) {
                            ForEach(PlanningTab.allCases) { Text($0.shortTitle).tag($0) }
                        }.pickerStyle(.segmented).labelsHidden()
                        Picker(loc("Planning area"), selection: $router.planningTab) {
                            ForEach(PlanningTab.allCases) { Text($0.title).tag($0) }
                        }
                    }
                    Divider().overlay(AppTheme.separator)
                    if let readError { Text(readError).foregroundStyle(AppTheme.negative) }
                    else {
                        ZStack(alignment: .topLeading) {
                            content.id(router.planningTab)
                                .transition(reduceMotion ? .identity : .opacity)
                        }
                        .animation(reduceMotion ? nil : AppTheme.Motion.navigation, value: router.planningTab)
                    }
                }
                .padding(AppTheme.Spacing.screen)
                .contentColumn(maxWidth: 1080)
            }
            .screenBackground()
            .financeTouchBar(context: "planning", items: [
                .segments(TouchBarSegments(id: "planningArea", label: loc("Planning area"),
                    options: PlanningTab.allCases.map { TouchBarSegment(title: $0.shortTitle) },
                    selected: PlanningTab.allCases.firstIndex(of: router.planningTab) ?? 0,
                    select: { router.planningTab = PlanningTab.allCases[$0] }))
            ], primary: planningTouchBarPrimary, isPresented: showCreateGoal)
            .navigationTitle(loc("Planning"))
            .navigationDestination(for: FinanceTransaction.self) { TransactionDetailView(transaction: $0) }
            .navigationDestination(for: SavingsGoal.self) { GoalDetailView(goal: $0) }
            .settingsToolbar()
        }
    }

    private var planningTouchBarPrimary: TouchBarButton {
        switch router.planningTab {
        case .savings:
            return TouchBarButton(id: "planningAction", title: loc("Create goal"), symbol: "plus", prominent: true,
                                  action: { showCreateGoal = true })
        case .debt:
            return TouchBarButton(id: "planningAction", title: loc("Loans"), symbol: "creditcard",
                                  action: { router.selection = .loans })
        case .opportunities:
            return TouchBarButton(id: "planningAction", title: loc("Fixed expenses"), symbol: "repeat",
                                  action: { router.selection = .recurring })
        case .income:
            return TouchBarButton(id: "planningAction", title: loc("Income growth"), symbol: "chart.line.uptrend.xyaxis",
                                  action: { showIncomeGrowth.toggle() })
        case .independence:
            return TouchBarButton(id: "planningAction", title: loc("Investments"), symbol: "chart.line.uptrend.xyaxis",
                                  action: { router.selection = .investments })
        }
    }

    @ViewBuilder private var content: some View {
        switch router.planningTab {
        case .opportunities: SpendingOpportunitiesView(records: records, transactions: transactions, recurring: recurring)
        case .debt: DebtPlansView(records: records, loans: loans)
        case .savings:
            VStack(alignment: .leading, spacing: AppTheme.Spacing.section) {
                GoalsView(showAdd: $showCreateGoal)
                Divider()
                SavingsPlanningView(records: records, transactions: transactions, goals: goals, contributions: contributions)
            }
        case .income:
            VStack(alignment: .leading, spacing: AppTheme.Spacing.section) {
                IncomeSourcesView(records: records, transactions: transactions)
                DisclosureGroup(loc("Income growth"), isExpanded: $showIncomeGrowth) {
                    IncomeGrowthView(records: records).padding(.top, 20)
                }
                .animation(reduceMotion ? nil : AppTheme.Motion.layout, value: showIncomeGrowth)
            }
        case .independence: FinancialIndependenceView(records: records, transactions: transactions, positions: positions, goals: goals, contributions: contributions)
        }
    }
}

struct PlanningLink: View {
    var tab: PlanningTab
    @Environment(AppRouter.self) private var router
    var body: some View {
        Button {
            router.planningTab = tab
            router.selection = .planning
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "list.bullet.clipboard").foregroundStyle(AppTheme.accent)
                Text(tab.title).font(.headline)
                Spacer()
                Image(systemName: "chevron.right").font(.caption)
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(AppTheme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
                .contentShape(Rectangle())
        }.buttonStyle(.plain)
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

struct PlanningNote: View {
    var text: String
    var body: some View {
        Text(text).font(.callout).foregroundStyle(AppTheme.textSecondary).fixedSize(horizontal: false, vertical: true)
    }
}
