#if DEBUG
import AppKit
import SwiftData
import SwiftUI

/// Debug-only UI review: `-seedDemo -snapshot <run>` walks every screen, writes a PNG of each
/// into the app's temporary folder and quits. It captures only the app's own windows.
@MainActor
enum SnapshotRunner {
    private static var folder = FileManager.default.temporaryDirectory
    private static var started = false
    static var isActive: Bool { UserDefaults.standard.string(forKey: "snapshot") != nil }

    /// A launch from the command line may start in the background without creating the window.
    static func openWindowIfNeeded() {
        guard UserDefaults.standard.string(forKey: "snapshot") != nil else { return }
        Task {
            try? await Task.sleep(for: .seconds(1))
            NSApp.activate()
            NSAnimationContext.current.duration = 0
            guard !started, !NSApp.windows.contains(where: { $0.canBecomeMain && $0.isVisible }) else { return }
            if let item = NSApp.windowsMenu?.items.first(where: { $0.title == "Finanzas" }), let action = item.action {
                NSApp.sendAction(action, to: item.target, from: item)
            } else {
                _ = NSApp.delegate?.applicationShouldHandleReopen?(NSApp, hasVisibleWindows: false)
            }
        }
    }

    static func runIfRequested(router: AppRouter, context: ModelContext, lock: AppLockController) async {
        let defaults = UserDefaults.standard
        guard !started, let run = defaults.string(forKey: "snapshot"),
              CommandLine.arguments.contains("-seedDemo") else { return }
        started = true
        NSLog("snapshot started: %@", run)
        // Launched in the background: without this, App Nap delays the deferred refreshes past the capture.
        let activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .latencyCritical], reason: "UI review")
        defer { ProcessInfo.processInfo.endActivity(activity) }
        folder = FileManager.default.temporaryDirectory.appending(path: "snapshots/\(run)", directoryHint: .isDirectory)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let width = defaults.double(forKey: "snapshotWidth"), height = defaults.double(forKey: "snapshotHeight")
        let size = NSSize(width: width > 0 ? width : 1280, height: height > 0 ? height : 820)
        await pause(1.5)
        guard let main = NSApp.windows.first(where: { $0.title.isEmpty == false && $0.canBecomeMain && $0.isVisible })
                ?? NSApp.windows.first(where: { $0.canBecomeMain }) else { NSApp.terminate(nil); return }
        router.showWelcome = false
        NSApp.activate(ignoringOtherApps: true)
        main.setFrame(NSRect(origin: NSPoint(x: 40, y: 60), size: size), display: true)
        main.makeKeyAndOrderFront(nil)

        let screens: [(String, () -> Void)] = [
            ("01-dashboard", { router.selection = .dashboard }),
            ("02-transactions", { router.selection = .transactions }),
            ("03-budgets", { router.selection = .budgets }),
            ("04-goals", { router.selection = .goals }),
            ("05-income", { router.selection = .income }),
            ("06-recurring", { router.selection = .recurring }),
            ("07-loans", { router.selection = .loans }),
            ("08-investments", { router.selection = .investments }),
            ("09-independence", { router.selection = .independence })
        ]
        for (name, go) in screens {
            go()
            await pause(1.4)
            await capturePages(main, name)
        }
        router.selection = .transactions
        await pause(1.0)
        let newest = try? context.fetch(FetchDescriptor<FinanceTransaction>(sortBy: [SortDescriptor(\.date, order: .reverse)]))
        router.inspectRequest = newest?.dropFirst().first?.id
        await pause(1.4)
        capture(main, "02b-transactions-selected")
        // The real Settings window: only there do the tabs take their place in the toolbar.
        if let menu = NSApp.mainMenu?.items.first?.submenu,
           let index = menu.items.firstIndex(where: { $0.keyEquivalent == "," }) {
            let before = Set(NSApp.windows.map(\.windowNumber))
            menu.performActionForItem(at: index)
            await pause(2)
            if let settings = NSApp.windows.first(where: { $0.isVisible && !before.contains($0.windowNumber) }) {
                capture(settings, "23-settings-window")
                settings.close()
            }
        }
        router.selection = .dashboard
        let sheets: [(String, () -> Void)] = [
            ("10-sheet-add", { router.showAddTransaction = true }),
            ("11-sheet-import", { router.showImport = true }),
            ("12-sheet-report", { router.showReport = true }),
            ("13-sheet-palette", { router.showPalette = true }),
            ("14-sheet-month", { router.showMonthReport = true }),
            ("15-sheet-welcome", { router.showWelcome = true }),
            ("16-sheet-notices", { router.showDashboardNotices = true })
        ]
        for (name, go) in sheets {
            go()
            await pause(1.6)
            capture(main.attachedSheet ?? main, name)
            router.dismissSheets()
            await pause(0.8)
        }

        let transactions = (try? context.fetch(FetchDescriptor<FinanceTransaction>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
        let loans = (try? context.fetch(FetchDescriptor<Loan>())) ?? []
        let positions = (try? context.fetch(FetchDescriptor<InvestmentPosition>())) ?? []
        let goals = (try? context.fetch(FetchDescriptor<SavingsGoal>())) ?? []
        var extra: [(String, NSSize, AnyView)] = [
            ("23-settings", NSSize(width: 560, height: 680), AnyView(SettingsView())),
            ("23b-settings-money", NSSize(width: 560, height: 680), AnyView(SettingsView(tab: .money))),
            ("23c-settings-security", NSSize(width: 560, height: 680), AnyView(SettingsView(tab: .security))),
            ("23d-settings-backups", NSSize(width: 560, height: 680), AnyView(SettingsView(tab: .backups))),
            ("23e-settings-data", NSSize(width: 560, height: 680), AnyView(SettingsView(tab: .data))),
            ("24-rules", NSSize(width: 560, height: 560), AnyView(NavigationStack { CategorizationRulesView() })),
            ("25-add-loan", NSSize(width: 480, height: 640), AnyView(AddLoanView())),
            ("26-add-investment", NSSize(width: 480, height: 620), AnyView(AddInvestmentView())),
            ("27-add-recurring", NSSize(width: 480, height: 560), AnyView(RecurringEditorView(payment: nil))),
            ("28-add-goal", NSSize(width: 460, height: 520), AnyView(GoalEditorView(goal: nil))),
            ("29-add-budget", NSSize(width: 440, height: 480), AnyView(AddBudgetView(existing: [], onSave: {})))
        ]
        if let t = transactions.first(where: { $0.source == .bankImport }) ?? transactions.first {
            extra.append(("20-transaction-detail", NSSize(width: 760, height: 720), AnyView(NavigationStack { TransactionDetailView(transaction: t) })))
        }
        if let loan = loans.first { extra.append(("21-loan-detail", NSSize(width: 900, height: 760), AnyView(NavigationStack { LoanDetailView(loan: loan) }))) }
        if let p = positions.first { extra.append(("22-investment-detail", NSSize(width: 900, height: 760), AnyView(NavigationStack { InvestmentDetailView(position: p) }))) }
        if let goal = goals.first { extra.append(("22b-goal-detail", NSSize(width: 720, height: 680), AnyView(NavigationStack { GoalDetailView(goal: goal) }))) }

        for (name, size, view) in extra {
            let root = view.modelContainer(context.container).environment(router).environment(lock)
                .environment(\.locale, AppPreferences.locale)
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.title = name
            window.contentViewController = NSHostingController(rootView: root)
            window.setContentSize(size)
            window.setFrameOrigin(NSPoint(x: 100, y: 80))
            window.makeKeyAndOrderFront(nil)
            await pause(1.4)
            await capturePages(window, name)
            window.close()
        }
        NSApp.terminate(nil)
    }

    private static func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .seconds(seconds))
    }

    /// Captures the window, then scrolls its main scroll view and captures the rest (up to 4 pages).
    private static func capturePages(_ window: NSWindow, _ name: String) async {
        capture(window, name)
        guard let root = window.contentView,
              let scroll = scrollViews(in: root).filter({ $0.frame.width > 300 && $0.frame.height > 200 })
                .max(by: { overflow($0) < overflow($1) }),
              overflow(scroll) > 40, let document = scroll.documentView else { return }
        let step = scroll.contentView.bounds.height * 0.82
        var offset = 0.0
        for page in 2...4 {
            let previous = offset
            offset = min(offset + step, overflow(scroll))
            guard offset > previous + 20 else { break }
            let y = document.isFlipped ? offset - scroll.contentInsets.top : overflow(scroll) - offset
            document.scroll(NSPoint(x: 0, y: y))
            await pause(0.7)
            capture(window, "\(name)-p\(page)")
        }
        document.scroll(NSPoint(x: 0, y: document.isFlipped ? -scroll.contentInsets.top : overflow(scroll)))
    }

    private static func overflow(_ scroll: NSScrollView) -> Double {
        max(0, (scroll.documentView?.frame.height ?? 0) - scroll.contentView.bounds.height)
    }

    private static func scrollViews(in view: NSView) -> [NSScrollView] {
        view.subviews.flatMap { sub in ((sub as? NSScrollView).map { [$0] } ?? []) + scrollViews(in: sub) }
    }

    private static func capture(_ window: NSWindow, _ name: String) {
        // With the display asleep or the window covered, AppKit defers drawing: force it first.
        window.contentView?.layoutSubtreeIfNeeded()
        window.display()
        CATransaction.flush()
        // The window server composites our own windows (including materials) without screen-recording access.
        typealias Create = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        var image: CGImage?
        if let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") {
            image = unsafeBitCast(symbol, to: Create.self)(.null, 1 << 3, UInt32(window.windowNumber), 1 << 0)?.takeRetainedValue()
        }
        var data = image.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
        if data == nil, let view = window.contentView?.superview ?? window.contentView,
           let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
            view.cacheDisplay(in: view.bounds, to: rep)
            data = rep.representation(using: .png, properties: [:])
        }
        try? data?.write(to: folder.appending(path: "\(name).png"))
    }
}
#endif
