import SwiftUI

/// The five sidebar areas group related screens behind one quiet selector,
/// so the menu stays short and each screen keeps a single job.
enum PlanSubsection: String, CaseIterable, Identifiable {
    case budgets, goals, income
    var id: String { rawValue }
    var title: String {
        switch self {
        case .budgets: return loc("Budgets")
        case .goals: return loc("Goals and savings")
        case .income: return loc("Income")
        }
    }
}

enum CommitmentSubsection: String, CaseIterable, Identifiable {
    case recurring, loans
    var id: String { rawValue }
    var title: String {
        switch self {
        case .recurring: return loc("Fixed expenses")
        case .loans: return loc("Loans")
        }
    }
}

enum WealthSubsection: String, CaseIterable, Identifiable {
    case investments, independence
    var id: String { rawValue }
    var title: String {
        switch self {
        case .investments: return loc("Investments")
        case .independence: return loc("Financial independence")
        }
    }
}

struct SubsectionPicker<Tab: Hashable & CaseIterable & Identifiable>: View where Tab.AllCases: RandomAccessCollection {
    @Binding var selection: Tab
    let title: (Tab) -> String

    var body: some View {
        VStack(spacing: 0) {
            Picker(loc("Area"), selection: $selection) {
                ForEach(Tab.allCases) { Text(title($0)).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 460)
            .padding(.horizontal, AppTheme.Spacing.screen)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            Divider().overlay(AppTheme.separator)
        }
    }
}

struct PlanSectionView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        VStack(spacing: 0) {
            SubsectionPicker(selection: $router.planTab) { $0.title }
            switch router.planTab {
            case .budgets: NavigationStack { BudgetsView() }
            case .goals: PlanningView(tab: .savings)
            case .income: PlanningView(tab: .income)
            }
        }
        .screenBackground()
    }
}

struct CommitmentsSectionView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        VStack(spacing: 0) {
            SubsectionPicker(selection: $router.commitmentTab) { $0.title }
            switch router.commitmentTab {
            case .recurring: RecurringView()
            case .loans: LoansView()
            }
        }
        .screenBackground()
    }
}

struct WealthSectionView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        @Bindable var router = router
        VStack(spacing: 0) {
            SubsectionPicker(selection: $router.wealthTab) { $0.title }
            switch router.wealthTab {
            case .investments: InvestmentsView()
            case .independence: PlanningView(tab: .independence)
            }
        }
        .screenBackground()
    }
}
