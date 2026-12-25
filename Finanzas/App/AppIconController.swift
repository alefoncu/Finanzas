import AppKit

/// Keeps the running application's Dock icon in sync with its appearance preference.
@MainActor
final class AppIconController: NSObject, NSApplicationDelegate {
    private var appearanceObservation: NSKeyValueObservation?
    private var displayedDark: Bool?
    private var preference: AppAppearance = .system

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.isAutomaticCustomizeTouchBarMenuItemEnabled = true
        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.initial, .new]) { [weak self] _, _ in
            Task { @MainActor in self?.updateIcon() }
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(preferencesChanged),
            name: UserDefaults.didChangeNotification, object: nil
        )
        applyAppearancePreference()
        #if DEBUG
        SnapshotRunner.openWindowIfNeeded()
        #endif
    }

    @objc private func preferencesChanged(_ notification: Notification) {
        // Defaults notifications can arrive before SwiftUI has refreshed its windows.
        Task { @MainActor [weak self] in self?.applyAppearancePreference() }
    }

    func applyAppearancePreference(_ rawValue: String? = nil) {
        preference = AppAppearance(rawValue: rawValue ?? UserDefaults.standard.string(forKey: AppPreferences.appearanceKey) ?? "") ?? .system
        // preferredColorScheme only changes individual SwiftUI windows. Keep AppKit's
        // application appearance in sync too, and clear the override for System.
        switch preference {
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .system: NSApp.appearance = nil
        }
        updateIcon()
    }

    private func updateIcon() {
        let dark: Bool
        switch preference {
        case .dark: dark = true
        case .light: dark = false
        case .system: dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        }
        guard displayedDark != dark,
              let image = NSImage(named: dark ? "DockIconDark" : "DockIconLight") else { return }
        NSApp.applicationIconImage = image
        displayedDark = dark
    }
}
