import SwiftUI

/// Short first-run guide: privacy, your accounts (needed to spot transfers), importing, and protecting the data.
struct OnboardingView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppLockController.self) private var lock
    @AppStorage(AppPreferences.onboardingDoneKey) private var done = false
    @AppStorage(OwnAccountsConfig.ownNamesKey) private var ownNames = ""
    @AppStorage(BackupPreferences.enabledKey) private var autoBackup = true
    @AppStorage(NotificationPreferences.enabledKey) private var notifications = false
    @State private var page = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lockMessage: String?

    private let lastPage = 1

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                switch page {
                case 0: welcome
                default: protect
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 36).padding(.top, 28)
            .id(page)
            .transition(reduceMotion ? .identity : AppTheme.Motion.reveal)

            HStack(spacing: 8) {
                ForEach(0...lastPage, id: \.self) { index in
                    Circle().fill(index == page ? AppTheme.accent : AppTheme.separator).frame(width: 7, height: 7)
                }
            }
            .accessibilityElement().accessibilityLabel(loc("Step %d of %d", page + 1, lastPage + 1))
            .padding(.bottom, 14)

            HStack {
                if page > 0 { Button(loc("Back")) { go(page - 1) }.buttonStyle(SecondaryButtonStyle()) }
                Spacer()
                if page < lastPage {
                    Button(loc("Skip")) { finish() }.buttonStyle(.plain).foregroundStyle(AppTheme.textSecondary)
                    Button(loc("Continue")) { go(page + 1) }.buttonStyle(CompactPrimaryButtonStyle()).keyboardShortcut(.defaultAction)
                } else {
                    Button(loc("Start using Finanzas")) { finish() }.buttonStyle(CompactPrimaryButtonStyle()).keyboardShortcut(.defaultAction)
                }
            }
            .padding(.horizontal, 28).padding(.bottom, 24)
        }
        .sheetFrame(width: 560, height: 400)
        .background(AmbientBackground())
    }

    private func go(_ target: Int) {
        withAnimation(reduceMotion ? nil : AppTheme.Motion.layout) { page = target }
    }
    private func finish() { done = true; dismiss() }

    // MARK: Pages

    private func header(_ symbol: String, _ title: String, _ subtitle: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 40, weight: .light)).foregroundStyle(AppTheme.accent).accessibilityHidden(true)
            Text(title).font(.title.weight(.semibold)).foregroundStyle(AppTheme.textPrimary).multilineTextAlignment(.center)
            Text(subtitle).font(.body).foregroundStyle(AppTheme.textSecondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var welcome: some View {
        VStack(spacing: 22) {
            header("chart.pie.fill", loc("Welcome to Finanzas"), loc("Your money, clear and private. Everything stays on this Mac."))
            FinanceCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text(loc("My name(s) in transfers")).eyebrowStyle()
                    TextField("", text: $ownNames, prompt: Text(loc("e.g. First Last"))).textFieldStyle(.roundedBorder)
                    Text(loc("So transfers between your own accounts are not counted as income or expenses. You can change this later in Settings.")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                }
            }
            Spacer()
        }
    }

    private var protect: some View {
        VStack(spacing: 18) {
            header("lock.shield.fill", loc("Protect your data"), loc("Two optional safeguards. You can change them any time in Settings."))
            FinanceCard {
                VStack(alignment: .leading, spacing: 14) {
                    Toggle(isOn: $autoBackup) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(loc("Automatic backups")).font(.subheadline.weight(.medium))
                            Text(loc("A copy of your data is saved every week; you will be warned if it gets old.")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Toggle(isOn: Binding(get: { lock.isEnabled }, set: { value in Task { await setLock(value) } })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(loc("Lock with Touch ID or password")).font(.subheadline.weight(.medium))
                            Text(lockMessage ?? loc("Ask to unlock when you open the app or after a while away.")).font(.caption)
                                .foregroundStyle(lockMessage == nil ? AppTheme.textSecondary : AppTheme.warning)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .toggleStyle(.switch)
            }
            Spacer()
        }
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        Label { Text(text).foregroundStyle(AppTheme.textPrimary).fixedSize(horizontal: false, vertical: true) } icon: { Image(systemName: symbol).foregroundStyle(AppTheme.accent) }
            .font(.subheadline)
    }

    private func step(_ number: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)").font(.subheadline.weight(.bold)).foregroundStyle(AppTheme.onAccent)
                .frame(width: 24, height: 24).background(AppTheme.accent, in: .circle).accessibilityHidden(true)
            Text(text).font(.subheadline).foregroundStyle(AppTheme.textPrimary).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func setLock(_ on: Bool) async {
        if await lock.setEnabled(on) { lockMessage = nil } else {
            lockMessage = lock.canAuthenticate ? loc("It was not turned on: authentication did not succeed.") : loc("This Mac cannot authenticate (no password or Touch ID set up).")
        }
    }

    private func setNotifications(_ on: Bool) async {
        guard on else { notifications = false; await NotificationService.shared.removeAll(); return }
        notifications = await NotificationService.shared.requestAuthorization()
    }
}
