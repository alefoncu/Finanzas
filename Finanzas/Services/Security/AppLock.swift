import Foundation
import Observation
import LocalAuthentication

protocol LocalAuthenticating {
    /// Whether the Mac can authenticate the user (Touch ID, Apple Watch or the login password).
    var canAuthenticate: Bool { get }
    func authenticate(reason: String) async -> Bool
}

/// Touch ID / Apple Watch with the account password as the fallback (`deviceOwnerAuthentication`).
struct SystemAuthenticator: LocalAuthenticating {
    var canAuthenticate: Bool {
        var error: NSError?
        return LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    }

    func authenticate(reason: String) async -> Bool {
        let context = LAContext()
        do { return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) }
        catch { return false }
    }
}

enum AppLockPolicy {
    static let timeoutOptions: [Int] = [0, 60, 300, 900]   // seconds; 0 = as soon as the app is left

    /// Whether the app must lock when it comes back, given when it was left.
    static func shouldLock(resignedAt: Date?, now: Date, timeout: Int) -> Bool {
        guard let resignedAt else { return false }
        return now.timeIntervalSince(resignedAt) >= Double(max(0, timeout))
    }
}

/// Optional lock for the whole app: asks for Touch ID or the Mac password at launch and after inactivity.
@MainActor
@Observable
final class AppLockController {
    static let enabledKey = "appLockEnabled"
    static let timeoutKey = "appLockTimeoutSeconds"

    private(set) var isEnabled: Bool
    private(set) var isLocked: Bool
    private(set) var isAuthenticating = false
    private(set) var failed = false

    private let authenticator: LocalAuthenticating
    private let defaults: UserDefaults
    private let clock: () -> Date
    @ObservationIgnored private var resignedAt: Date?

    init(authenticator: LocalAuthenticating = SystemAuthenticator(), defaults: UserDefaults = .standard, clock: @escaping () -> Date = Date.init) {
        self.authenticator = authenticator
        self.defaults = defaults
        self.clock = clock
        let enabled = defaults.bool(forKey: Self.enabledKey)
        isEnabled = enabled
        // A locked app at launch also covers the case where the Mac was restarted or the app relaunched.
        isLocked = enabled
    }

    var timeout: Int {
        get { defaults.object(forKey: Self.timeoutKey) as? Int ?? 60 }
        set { defaults.set(newValue, forKey: Self.timeoutKey) }
    }

    var canAuthenticate: Bool { authenticator.canAuthenticate }

    /// Turning it on requires a successful authentication first, so a user can never lock themselves out
    /// with a configuration that cannot be satisfied. Turning it off requires one too.
    func setEnabled(_ on: Bool) async -> Bool {
        guard on != isEnabled else { return true }
        if on, !authenticator.canAuthenticate { return false }
        guard await authenticator.authenticate(reason: on ? loc("Turn on the Finanzas lock") : loc("Turn off the Finanzas lock")) else { return false }
        defaults.set(on, forKey: Self.enabledKey)
        isEnabled = on
        isLocked = false
        return true
    }

    func lockNow() {
        guard isEnabled else { return }
        isLocked = true
        failed = false
    }

    func appResigned() {
        guard isEnabled, !isAuthenticating, !isLocked else { return }
        resignedAt = clock()
    }

    func appBecameActive() {
        defer { resignedAt = nil }
        guard isEnabled, !isLocked else { return }
        if AppLockPolicy.shouldLock(resignedAt: resignedAt, now: clock(), timeout: timeout) { isLocked = true; failed = false }
    }

    func unlock() async {
        guard isLocked, !isAuthenticating else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        if await authenticator.authenticate(reason: loc("Unlock your finances")) {
            isLocked = false
            failed = false
        } else {
            failed = true
        }
    }
}
