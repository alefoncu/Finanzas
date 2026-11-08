import SwiftUI
import Observation

enum AppSection: Hashable, CaseIterable, Identifiable {
    case dashboard, transactions, recurring, planning, loans, investments
    var id: Self { self }

    var title: String {
        switch self {
        case .dashboard: return loc("Dashboard")
        case .transactions: return loc("Transactions")
        case .recurring: return loc("Fixed expenses")
        case .loans: return loc("Loans and credit cards")
        case .investments: return loc("Investments")
        case .planning: return loc("Planning")
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: return "house.fill"
        case .transactions: return "arrow.left.arrow.right"
        case .recurring: return "repeat.circle.fill"
        case .loans: return "creditcard.fill"
        case .investments: return "chart.line.uptrend.xyaxis"
        case .planning: return "list.bullet.clipboard"
        }
    }
}

/// Cross-screen navigation that is not a simple push (section changes, global sheets).
@MainActor
@Observable
final class AppRouter {
    var selection: AppSection = .dashboard
    var planningTab: PlanningTab = .savings
    var showAddTransaction = false
    var showImport = false
    var showReport = false
    var showDashboardNotices = false
    var showWelcome = false
    /// Pending search request from ⌘F or Touch Bar; Transactions consumes it after focusing.
    var searchRequest = 0

    func requestSearch() {
        selection = .transactions
        searchRequest += 1
    }

    /// Closes every sheet (used when the app locks, so nothing stays visible above the lock screen).
    func dismissSheets() {
        showDashboardNotices = false
        showAddTransaction = false; showImport = false; showReport = false; showWelcome = false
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
