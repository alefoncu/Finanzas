import SwiftUI
import Observation

/// Every screen is one click away in the sidebar; there are no second-level selectors.
enum AppSection: String, Hashable, CaseIterable, Identifiable {
    case dashboard, transactions, budgets, goals, income, recurring, loans, investments, independence
    var id: Self { self }

    var title: String {
        switch self {
        case .dashboard: return loc("Dashboard")
        case .transactions: return loc("Transactions")
        case .budgets: return loc("Budgets")
        case .goals: return loc("Goals and savings")
        case .income: return loc("Income")
        case .recurring: return loc("Fixed expenses")
        case .loans: return loc("Loans")
        case .investments: return loc("Investments")
        case .independence: return loc("Financial independence")
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: return "house"
        case .transactions: return "arrow.left.arrow.right"
        case .budgets: return "chart.pie"
        case .goals: return "target"
        case .income: return "arrow.down.circle"
        case .recurring: return "repeat"
        case .loans: return "creditcard"
        case .investments: return "chart.line.uptrend.xyaxis"
        case .independence: return "flag.checkered"
        }
    }
}

/// Sidebar headings.
enum SidebarGroup: CaseIterable, Identifiable {
    case overview, plan, commitments, wealth
    var id: Self { self }

    var title: String? {
        switch self {
        case .overview: return nil
        case .plan: return loc("Planning")
        case .commitments: return loc("Commitments")
        case .wealth: return loc("Wealth")
        }
    }

    var sections: [AppSection] {
        switch self {
        case .overview: return [.dashboard, .transactions]
        case .plan: return [.budgets, .goals, .income]
        case .commitments: return [.recurring, .loans]
        case .wealth: return [.investments, .independence]
        }
    }
}

/// Cross-screen navigation that is not a simple push (section changes, global sheets).
@MainActor
@Observable
final class AppRouter {
    var selection: AppSection = .dashboard
    var showAddTransaction = false
    var showImport = false
    var showReport = false
    var showDashboardNotices = false
    var showWelcome = false
    var showPalette = false
    var showMonthReport = false
    /// Pending search request from ⌘F or Touch Bar; Transactions consumes it after focusing.
    var searchRequest = 0
    /// A movement to show in the detail pane of Movements.
    var inspectRequest: UUID?

    func requestSearch() {
        selection = .transactions
        searchRequest += 1
    }

    /// Closes every sheet (used when the app locks, so nothing stays visible above the lock screen).
    func dismissSheets() {
        showDashboardNotices = false
        showAddTransaction = false; showImport = false; showReport = false; showWelcome = false; showPalette = false; showMonthReport = false
    }
}

extension View {
    /// Constrains content to a comfortable reading width on large Mac windows.
    func contentColumn(maxWidth: CGFloat = AppTheme.contentWidth) -> some View {
        self.frame(maxWidth: maxWidth).frame(maxWidth: .infinity)
    }
}
