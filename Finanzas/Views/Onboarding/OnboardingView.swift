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

    private let lastPage = 3

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                switch page {
                case 0: welcome
                case 1: accounts
                case 2: importing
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
        .sheetFrame(width: 560, height: 520)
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
            header("chart.pie.fill", loc("Welcome to Finanzas"), loc("Your money, clear and private. Track spending, budgets, loans, investments and savings goals in one place."))
            VStack(alignment: .leading, spacing: 12) {
                point("lock.shield", loc("Everything stays on this Mac. No account, no servers, no tracking."))
                point("doc.text.magnifyingglass", loc("Bank statements are read locally and never uploaded or stored."))
                point("hand.raised", loc("Finanzas tracks your finances. It is not a broker and gives no financial advice."))
            }
            Spacer()
        }
    }

    private var accounts: some View {
        VStack(spacing: 18) {
            header("arrow.left.arrow.right.circle", loc("Tell it which accounts are yours"), loc("Money you move between your own accounts (for example BBVA ↔ Revolut) is not income or an expense. To spot those transfers, Finanzas needs your name as it appears in transfers."))
            FinanceCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text(loc("My name(s) in transfers")).eyebrowStyle()
                    TextField("", text: $ownNames, prompt: Text("Alejandro Foncubierta")).textFieldStyle(.roundedBorder)
                    Text(loc("Separate several names with commas. You can change this later in Settings.")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                    Text(loc("Banks recognised: %@", OwnAccountsConfig.defaultBanks.map(\.name).joined(separator: ", "))).font(.caption).foregroundStyle(AppTheme.textSecondary)
                }
            }
            Spacer()
        }
    }

    private var importing: some View {
        VStack(spacing: 20) {
            header("square.and.arrow.down", loc("Import a statement in three steps"), loc("Nothing is saved until you have reviewed it."))
            VStack(alignment: .leading, spacing: 14) {
                step(1, loc("Download the movements from your bank as CSV or Excel."))
                step(2, loc("Press ⌘I (File ▸ Import bank statement) and choose the file."))
                step(3, loc("Check the preview: categories are suggested, duplicates and transfers between your accounts are flagged. Then import."))
            }
            Text(loc("Importing the same period twice is safe: repeated movements are detected and skipped.")).font(.footnote).foregroundStyle(AppTheme.textSecondary).multilineTextAlignment(.center)
            Spacer()
        }
    }

    private var protect: some View {
        VStack(spacing: 18) {
            header("lock.shield.fill", loc("Protect your data"), loc("Three optional safeguards. You can change them any time in Settings."))
            FinanceCard {
                VStack(alignment: .leading, spacing: 14) {
                    Toggle(isOn: $autoBackup) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(loc("Automatic backups")).font(.subheadline.weight(.medium))
                            Text(loc("A copy of your data is saved every week; you will be warned if it gets old.")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                        }
                    }
                    Toggle(isOn: Binding(get: { lock.isEnabled }, set: { value in Task { await setLock(value) } })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(loc("Lock with Touch ID or password")).font(.subheadline.weight(.medium))
                            Text(lockMessage ?? loc("Ask to unlock when you open the app or after a while away.")).font(.caption)
                                .foregroundStyle(lockMessage == nil ? AppTheme.textSecondary : AppTheme.warning)
                        }
                    }
                    Toggle(isOn: Binding(get: { notifications }, set: { value in Task { await setNotifications(value) } })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(loc("Reminders")).font(.subheadline.weight(.medium))
                            Text(loc("Budget alerts and upcoming loan or subscription payments.")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                        }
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
