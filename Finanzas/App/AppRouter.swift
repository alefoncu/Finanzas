import SwiftUI
import Observation

enum AppSection: Hashable, CaseIterable, Identifiable {
    case dashboard, transactions, plan, commitments, wealth
    var id: Self { self }

    var title: String {
        switch self {
        case .dashboard: return loc("Dashboard")
        case .transactions: return loc("Transactions")
        case .plan: return loc("Budget and goals")
        case .commitments: return loc("Commitments")
        case .wealth: return loc("Wealth")
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: return "house.fill"
        case .transactions: return "arrow.left.arrow.right"
        case .plan: return "target"
        case .commitments: return "repeat.circle.fill"
        case .wealth: return "chart.line.uptrend.xyaxis"
        }
    }
}

/// Cross-screen navigation that is not a simple push (section changes, global sheets).
@MainActor
@Observable
final class AppRouter {
    var selection: AppSection = .dashboard
    var planTab: PlanSubsection = .budgets
    var commitmentTab: CommitmentSubsection = .recurring
    var wealthTab: WealthSubsection = .investments
    var showAddTransaction = false
    var showImport = false
    var showReport = false
    var showDashboardNotices = false
    var showWelcome = false
    var showPalette = false
    var showMonthReport = false
    /// Pending search request from ⌘F or Touch Bar; Transactions consumes it after focusing.
    var searchRequest = 0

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

/// Adds the gear button that opens Settings.
struct SettingsToolbarModifier: ViewModifier {
    @Environment(\.openSettings) private var openSettings

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { openSettings() } label: {
                    Image(systemName: "gearshape")
                }
                .help(loc("Settings"))
                .accessibilityLabel(loc("Settings"))
            }
        }
    }
}

extension View {
    func settingsToolbar() -> some View { modifier(SettingsToolbarModifier()) }

    /// Constrains content to a comfortable reading width on large Mac windows.
    func contentColumn(maxWidth: CGFloat = 980) -> some View {
        self.frame(maxWidth: maxWidth).frame(maxWidth: .infinity)
    }
}
