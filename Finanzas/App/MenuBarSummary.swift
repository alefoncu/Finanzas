import SwiftUI
import SwiftData
import AppKit

/// Keeps the figure shown in the menu bar up to date. It reads the same store as the window and never leaves the Mac.
@MainActor @Observable
final class MenuBarModel {
    private(set) var perDay: Double?
    private(set) var overCommitted = false
    @ObservationIgnored private var started = false

    func start() {
        guard !started else { return }
        started = true
        refresh()
        Task { @MainActor [weak self] in
            // Saves (from the window, an import or a Shortcut) and the change of day both move the figure.
            let center = NotificationCenter.default
            let saves = center.notifications(named: ModelContext.didSave)
            let days = center.notifications(named: .NSCalendarDayChanged)
            await withTaskGroup(of: Void.self) { group in
                group.addTask { for await _ in saves { await MainActor.run { self?.refresh() } } }
                group.addTask { for await _ in days { await MainActor.run { self?.refresh() } } }
            }
        }
    }

    func refresh() {
        guard let container = SharedStore.container,
              let result = MonthSummaryService.snapshot(in: container.mainContext)?.safeToSpend else {
            perDay = nil
            return
        }
        perDay = result.perDay
        overCommitted = result.isOverCommitted
    }
}

struct MenuBarLabel: View {
    let model: MenuBarModel
    @AppStorage(AppPreferences.hideAmountsKey) private var hideAmounts = false

    var body: some View {
        let lock = SharedStore.lock
        HStack(spacing: 4) {
            Image(systemName: lock.isLocked ? "lock.fill" : "sun.max")
            if !lock.isLocked, !hideAmounts, !model.overCommitted, let perDay = model.perDay {
                Text(CurrencyFormatter.compact(perDay))
            }
        }
        .task { model.start() }
        .accessibilityLabel("Finanzas")
    }
}

struct MenuBarContent: View {
    let model: MenuBarModel
    let router: AppRouter
    @Environment(\.openWindow) private var openWindow
    @AppStorage(AppPreferences.hideAmountsKey) private var hideAmounts = false

    var body: some View {
        let locked = SharedStore.lock.isLocked
        if locked {
            Text(loc("Finanzas is locked"))
        } else if model.overCommitted {
            Text(loc("No spending room"))
        } else if let perDay = model.perDay {
            Text(loc("You can spend today") + ": " + CurrencyFormatter.shownCompact(perDay, hidden: hideAmounts))
        }
        Divider()
        Button(loc("Add transaction")) {
            showMainWindow()
            router.showAddTransaction = true
        }
        .disabled(locked)
        Button(loc("Open Finanzas")) { showMainWindow() }
        Toggle(loc("Hide amounts"), isOn: $hideAmounts)
        Divider()
        Button(loc("Quit Finanzas")) { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private func showMainWindow() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}
