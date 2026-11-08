import SwiftUI

/// Full-window cover shown while the app is locked. Nothing behind it is rendered visibly.
struct LockView: View {
    @Environment(AppLockController.self) private var lock

    var body: some View {
        ZStack {
            AmbientBackground().ignoresSafeArea()
            VStack(spacing: 18) {
                Image(systemName: "lock.fill")
                    .font(.system(size: 42, weight: .light))
                    .foregroundStyle(AppTheme.accent)
                    .accessibilityHidden(true)
                Text(loc("Finanzas is locked")).font(.title2.weight(.semibold)).foregroundStyle(AppTheme.textPrimary)
                Text(lock.failed ? loc("Authentication failed. Try again.") : loc("Use Touch ID or your Mac password to continue."))
                    .font(.subheadline).foregroundStyle(lock.failed ? AppTheme.negative : AppTheme.textSecondary)
                Button { Task { await lock.unlock() } } label: {
                    Label(loc("Unlock"), systemImage: "touchid")
                }
                .buttonStyle(PrimaryButtonStyle())
                .frame(maxWidth: 240)
                .keyboardShortcut(.defaultAction)
                .disabled(lock.isAuthenticating)
            }
            .padding(40)
        }
        .background(.background)
        .touchBar { UnlockTouchBarButton() }
        .task { await lock.unlock() }          // ask right away; the button is there if the user cancels
        .accessibilityElement(children: .contain)
    }
}

extension View {
    /// Covers the view with the lock screen while locked and hides it from accessibility.
    func lockGate(_ lock: AppLockController) -> some View {
        ZStack {
            self.opacity(lock.isLocked ? 0 : 1).allowsHitTesting(!lock.isLocked).accessibilityHidden(lock.isLocked)
            if lock.isLocked { LockView() }
        }
    }
}
