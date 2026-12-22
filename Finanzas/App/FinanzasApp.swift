import SwiftUI
import SwiftData
import AppKit

@main
struct FinanzasApp: App {
    @NSApplicationDelegateAdaptor(AppIconController.self) private var appIconController
    private let container: ModelContainer?
    private let openError: String?
    @State private var router = AppRouter()
    @State private var lock = SharedStore.lock
    @State private var menuBarModel = MenuBarModel()
    @AppStorage("showMenuBarItem") private var showMenuBarItem = true
    @AppStorage(AppPreferences.appearanceKey) private var appearance = AppAppearance.system.rawValue
    @AppStorage(AppPreferences.languageKey) private var language = AppLanguage.system.rawValue
    @AppStorage(AppPreferences.hideAmountsKey) private var hideAmounts = false

    init() {
        var opened: ModelContainer?
        var failure: String?
        #if DEBUG
        // `-seedDemo` runs against a throw-away in-memory store filled with sample data.
        let demo = CommandLine.arguments.contains("-seedDemo")
        #else
        let demo = false
        #endif
        // Before a changed data layout is migrated, keep a copy of the store so the migration can be undone.
        if !demo { StoreSnapshot.takeIfLayoutChanged() }
        do {
            let container = try SchemaRegistry.makeContainer(inMemory: demo)
            if !demo { StoreSnapshot.markOpened() }
            #if DEBUG
            if demo { PreviewData.populate(container.mainContext) }
            #endif
            opened = container
        } catch {
            // The store is the only source of truth; running without it would silently lose data.
            ErrorLog.shared.record(.error, "store", "Could not open the local database.", error: error)
            failure = error.localizedDescription
        }
        container = opened
        openError = failure
        SharedStore.container = opened
    }

    private var colorScheme: ColorScheme? {
        switch AppAppearance(rawValue: appearance) ?? .system {
        case .system: return nil
        case .dark: return .dark
        case .light: return .light
        }
    }

    var body: some Scene {
        Window("Finanzas", id: "main") {
            Group {
                if let container {
                    RootView()
                        .modelContainer(container)
                        .environment(router)
                        .environment(lock)
                } else {
                    StoreFailureView(message: openError ?? "")
                }
            }
            .id("\(language)|\(hideAmounts)")               // rebuild so localized strings and masked amounts refresh on change
            .environment(\.locale, AppPreferences.locale)
            .preferredColorScheme(colorScheme)
            .onChange(of: appearance, initial: true) { _, value in
                appIconController.applyAppearancePreference(value)
            }
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(loc("Add transaction")) { router.showAddTransaction = true }
                    .keyboardShortcut("n")
                Button(loc("Import bank statement")) { router.showImport = true }
                    .keyboardShortcut("i")
                Button(loc("Month summary")) { router.showMonthReport = true }
                    .keyboardShortcut("m", modifiers: [.command, .shift])
                Divider()
                Button(loc("Export PDF report…")) { router.showReport = true }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
            }
            CommandGroup(after: .sidebar) {
                Divider()
                Toggle(loc("Hide amounts"), isOn: $hideAmounts)
                    .keyboardShortcut("h", modifiers: [.command, .option])
                Toggle(loc("Show in menu bar"), isOn: $showMenuBarItem)
                Divider()
                ForEach(Array(AppSection.allCases.enumerated()), id: \.element) { index, section in
                    Button(section.title) { router.selection = section }
                        .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                }
            }
            CommandGroup(after: .textEditing) {
                Button(loc("Find transactions")) { router.requestSearch() }
                    .keyboardShortcut("f")
                Button(loc("Go to…")) { router.showPalette = true }
                    .keyboardShortcut("k")
            }
            CommandGroup(after: .appVisibility) {
                Button(loc("Lock Finanzas")) { lock.lockNow() }
                    .keyboardShortcut("l", modifiers: [.command, .control])
                    .disabled(!lock.isEnabled)
            }
            CommandGroup(before: .help) {
                Button(loc("Welcome guide")) { router.showWelcome = true }
            }
        }

        MenuBarExtra(isInserted: $showMenuBarItem) {
            MenuBarContent(model: menuBarModel, router: router)
        } label: {
            MenuBarLabel(model: menuBarModel)
        }
        .menuBarExtraStyle(.menu)

        Settings {
            Group {
                if let container {
                    NavigationStack { SettingsView() }
                        .frame(width: 560, height: 680)
                        .modelContainer(container)
                        .environment(router)
                        .environment(lock)
                        .lockGate(lock)
                        .saveFailureAlert()
                }
            }
            .environment(\.locale, AppPreferences.locale)
            .preferredColorScheme(colorScheme)
            .onChange(of: appearance, initial: true) { _, value in
                appIconController.applyAppearancePreference(value)
            }
        }


    }
}

/// What the app shows if the database cannot be opened. It never starts with an empty store in its place.
private struct StoreFailureView: View {
    let message: String

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 40)).foregroundStyle(AppTheme.warning)
            Text(loc("Your data could not be opened")).font(.title2.weight(.semibold))
            Text(loc("Nothing was changed or deleted. Copies of your data are kept in the backup folders; you can restore from them once the problem is fixed."))
                .multilineTextAlignment(.center).foregroundStyle(AppTheme.textSecondary).frame(maxWidth: 440)
            Text(message).font(.caption.monospaced()).foregroundStyle(AppTheme.textSecondary).textSelection(.enabled).frame(maxWidth: 460)
            HStack {
                Button(loc("Show backups in Finder")) {
                    NSWorkspace.shared.activateFileViewerSelecting([AutoBackupService.defaultFolder, StoreSnapshot.defaultDirectory].filter { FileManager.default.fileExists(atPath: $0.path) })
                }
                Button(loc("Quit")) { NSApp.terminate(nil) }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(40)
        .frame(minWidth: 560, minHeight: 360)
    }
}
