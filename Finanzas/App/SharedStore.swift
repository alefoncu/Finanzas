import SwiftData

/// The single database container and lock of this process, so App Intents and the menu bar item use the very
/// same store as the window instead of opening a second connection to the file.
@MainActor
enum SharedStore {
    static var container: ModelContainer?
    static let lock = AppLockController()
}
