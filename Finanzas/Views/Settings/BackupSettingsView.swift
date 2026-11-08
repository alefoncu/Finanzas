import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Backup section of Settings: automatic copies, folder, status, manual backup and restore.
struct BackupSettingsSection: View {
    @Environment(\.modelContext) private var context
    @AppStorage(BackupPreferences.enabledKey) private var enabled = true
    @AppStorage(BackupPreferences.intervalDaysKey) private var interval = BackupPreferences.defaultIntervalDays
    @AppStorage(BackupPreferences.keepCountKey) private var keep = BackupPreferences.defaultKeepCount
    @AppStorage(BackupPreferences.warnAfterDaysKey) private var warnAfter = BackupPreferences.defaultWarnAfterDays

    @State private var status: BackupStatus = .notNeeded
    @State private var folderLabel = ""
    @State private var isCustomFolder = false
    @State private var message: String?
    @State private var showFolderPicker = false
    @State private var showRestorePicker = false
    @State private var pendingRestore: PendingRestore?

    var body: some View {
        Section(loc("Backups")) {
            Toggle(loc("Automatic backups"), isOn: $enabled)
            if enabled {
                Picker(loc("Back up"), selection: $interval) {
                    Text(loc("Every day")).tag(1)
                    Text(loc("Every week")).tag(7)
                    Text(loc("Every 2 weeks")).tag(14)
                    Text(loc("Every month")).tag(30)
                }
                Stepper(loc("Keep the last %d copies", keep), value: $keep, in: 3...30)
            }
            Picker(loc("Warn me after"), selection: $warnAfter) {
                Text(loc("%d days without a backup", 7)).tag(7)
                Text(loc("%d days without a backup", 14)).tag(14)
                Text(loc("%d days without a backup", 30)).tag(30)
                Text(loc("%d days without a backup", 60)).tag(60)
            }
            statusLine
            LabeledContent(loc("Folder")) {
                Text(folderLabel).font(.caption).foregroundStyle(AppTheme.textSecondary).lineLimit(2).multilineTextAlignment(.trailing).textSelection(.enabled)
            }
            Text(isCustomFolder ? loc("Copies are saved in the folder you chose.") : loc("Copies are saved inside the app. Choose a folder (for example in iCloud Drive or an external disk) so they also survive if this Mac fails."))
                .font(.caption).foregroundStyle(AppTheme.textSecondary)
            HStack {
                Button(loc("Choose folder…")) { showFolderPicker = true }
                if isCustomFolder { Button(loc("Use default")) { BackupFolderStore.clear(); reload() } }
                Button(loc("Show in Finder")) { reveal() }
            }
            HStack {
                Button(loc("Back up now")) { backUpNow() }.buttonStyle(.borderedProminent)
                Button(loc("Restore from file…")) { showRestorePicker = true }
            }
            NavigationLink(loc("All copies…")) { BackupListView(onRestore: { pendingRestore = $0 }) }
            if let message { Text(message).font(.caption).foregroundStyle(AppTheme.textSecondary) }
        }
        .onAppear(perform: reload)
        .fileImporter(isPresented: $showFolderPicker, allowedContentTypes: [.folder]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do { try BackupFolderStore.save(url); message = loc("Backup folder updated."); reload() }
            catch { ErrorLog.shared.record(.error, "backup", "Could not remember the backup folder.", error: error); message = error.localizedDescription }
        }
        .fileImporter(isPresented: $showRestorePicker, allowedContentTypes: [.json]) { result in
            guard case .success(let url) = result else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            prepareRestore(from: url)
        }
        .sheet(item: $pendingRestore) { RestoreSheet(pending: $0) { message = $0; reload() } }
    }

    @ViewBuilder
    private var statusLine: some View {
        switch status {
        case .notNeeded:
            Label(loc("Nothing to back up yet."), systemImage: "checkmark.circle").font(.caption).foregroundStyle(AppTheme.textSecondary)
        case .never:
            Label(loc("No backup yet. Make one now."), systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(AppTheme.warning)
        case .recent(let date):
            Label(loc("Last backup: %@", DateFormat.full(date)), systemImage: "checkmark.circle.fill").font(.caption).foregroundStyle(AppTheme.positive)
        case .stale(let date, let days):
            Label(loc("Last backup %@ (%d days ago)", DateFormat.full(date), days), systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(AppTheme.warning)
        }
    }

    private func reload() {
        status = BackupCoordinator.status(context: context)
        let resolved = BackupFolderStore.resolve()
        folderLabel = resolved.url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
        isCustomFolder = resolved.isCustom
        resolved.stop()
    }

    private func backUpNow() {
        do {
            let file = try BackupCoordinator.withService { try $0.createBackup(from: context, kind: .manual) }
            message = loc("Backup saved (%@).", ByteCountFormatter.string(fromByteCount: Int64(file.size), countStyle: .file))
        } catch {
            ErrorLog.shared.record(.error, "backup", "Manual backup failed.", error: error)
            message = loc("The backup could not be saved: %@", error.localizedDescription)
        }
        reload()
    }

    private func reveal() {
        let resolved = BackupFolderStore.resolve()
        defer { resolved.stop() }
        try? FileManager.default.createDirectory(at: resolved.url, withIntermediateDirectories: true)
        NSWorkspace.shared.activateFileViewerSelecting([resolved.url])
    }

    private func prepareRestore(from url: URL) {
        do {
            let data = try Data(contentsOf: url)
            pendingRestore = PendingRestore(name: url.lastPathComponent, data: data, info: try BackupRestoreService.inspect(data))
        } catch {
            ErrorLog.shared.record(.warning, "backup", "A file chosen for restore was not a valid backup.", error: error)
            message = (error as? LocalizedError)?.errorDescription ?? loc("That file is not a valid Finanzas backup.")
        }
    }
}

struct PendingRestore: Identifiable {
    let id = UUID()
    let name: String
    let data: Data
    let info: BackupInfo
}

/// Shows what a backup contains and asks how to restore it. A safety copy of the current data is always made first.
struct RestoreSheet: View {
    let pending: PendingRestore
    let onFinish: (String) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var mode: RestoreMode = .merge
    @State private var error: String?
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(loc("Restore backup")).eyebrowStyle()
            FinanceCard {
                VStack(alignment: .leading, spacing: 6) {
                    Text(pending.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(loc("Made on %@", DateFormat.full(pending.info.exportedAt))).font(.caption).foregroundStyle(AppTheme.textSecondary)
                    Divider().overlay(AppTheme.separator)
                    line(loc("Transactions"), pending.info.transactions)
                    line(loc("Budgets"), pending.info.budgets)
                    line(loc("Loans"), pending.info.loans)
                    line(loc("Investments"), pending.info.positions)
                    line(loc("Goals"), pending.info.goals)
                    line(loc("Recurring payments"), pending.info.recurring)
                    line(loc("Categorization rules"), pending.info.rules)
                    line(loc("Saved plans"), pending.info.planning)
                }
            }
            Picker("", selection: $mode) {
                Text(loc("Add what is missing")).tag(RestoreMode.merge)
                Text(loc("Replace everything")).tag(RestoreMode.replace)
            }
            .pickerStyle(.segmented).labelsHidden()
            Text(mode == .merge
                 ? loc("Your current data stays as it is. Only records that are not here yet are added.")
                 : loc("All current data is replaced by the backup. A safety copy of what you have now is saved first."))
                .font(.caption).foregroundStyle(mode == .replace ? AppTheme.warning : AppTheme.textSecondary)
            if let error { Text(error).font(.footnote).foregroundStyle(AppTheme.negative) }
            HStack(spacing: 12) {
                Spacer()
                Button(loc("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(mode == .merge ? loc("Add missing data") : loc("Replace and restore"), action: run)
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction).disabled(working)
            }
            .controlSize(.large)
        }
        .padding(24)
        .frame(minWidth: 380, idealWidth: 440, maxWidth: 560)
    }

    private func line(_ title: String, _ count: Int) -> some View {
        HStack { Text(title); Spacer(); Text("\(count)").monospacedDigit() }.font(.subheadline).foregroundStyle(count == 0 ? AppTheme.textSecondary : AppTheme.textPrimary)
    }

    private func run() {
        working = true
        defer { working = false }
        do {
            // Never touch the data without a way back.
            try BackupCoordinator.makeSafetyCopy(context: context)
        } catch {
            ErrorLog.shared.record(.error, "restore", "Safety copy before restore failed; restore cancelled.", error: error)
            self.error = loc("A safety copy of your current data could not be saved, so nothing was changed: %@", error.localizedDescription)
            return
        }
        do {
            let result = try BackupRestoreService.restore(pending.data, into: context, mode: mode)
            dismiss()
            onFinish(mode == .merge
                     ? loc("%d records added, %d already existed.", result.totalAdded, result.skippedExisting)
                     : loc("Backup restored: %d records.", result.totalAdded))
        } catch {
            ErrorLog.shared.record(.error, "restore", "Restore failed.", error: error)
            self.error = loc("The backup could not be restored and your data was not changed: %@", (error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }
}

/// Every copy in the backup folder, with restore and delete.
struct BackupListView: View {
    let onRestore: (PendingRestore) -> Void
    @State private var files: [BackupFile] = []
    @State private var message: String?

    var body: some View {
        List {
            if files.isEmpty { Text(loc("No copies yet.")).foregroundStyle(AppTheme.textSecondary) }
            ForEach(files) { file in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(file.date.formatted(.dateTime.day().month().year().hour().minute().locale(AppPreferences.locale)))
                        Text("\(kindLabel(file.kind)) · \(ByteCountFormatter.string(fromByteCount: Int64(file.size), countStyle: .file))")
                            .font(.caption).foregroundStyle(AppTheme.textSecondary)
                    }
                    Spacer()
                    Button(loc("Restore…")) { restore(file) }
                    Button(role: .destructive) { delete(file) } label: { Image(systemName: "trash") }.buttonStyle(.borderless)
                        .accessibilityLabel(loc("Delete"))
                }
            }
            if let message { Text(message).font(.caption).foregroundStyle(AppTheme.textSecondary) }
        }
        .navigationTitle(loc("Backup copies"))
        .onAppear(perform: load)
    }

    private func kindLabel(_ kind: BackupFile.Kind) -> String {
        switch kind {
        case .automatic: return loc("Automatic")
        case .manual: return loc("Manual")
        case .safety: return loc("Safety copy")
        }
    }

    private func load() { files = BackupCoordinator.withService { $0.files() } }

    private func restore(_ file: BackupFile) {
        do {
            let data = try BackupCoordinator.withService { _ in try Data(contentsOf: file.url) }
            onRestore(PendingRestore(name: file.url.lastPathComponent, data: data, info: try BackupRestoreService.inspect(data)))
        } catch {
            message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func delete(_ file: BackupFile) {
        BackupCoordinator.withService { _ in try? FileManager.default.removeItem(at: file.url) }
        load()
    }
}
