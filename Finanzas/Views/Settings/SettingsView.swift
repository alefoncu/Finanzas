import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct JSONDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct ExcelDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.spreadsheet] }
    static var writableContentTypes: [UTType] { [.xlsx] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

extension UTType {
    static let xlsx = UTType(filenameExtension: "xlsx", conformingTo: .spreadsheet) ?? .spreadsheet
}

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(AppPreferences.currencyKey) private var currency = AppPreferences.defaultCurrency
    @AppStorage(AppPreferences.appearanceKey) private var appearance = AppAppearance.system.rawValue
    @AppStorage(AppPreferences.languageKey) private var language = AppLanguage.system.rawValue
    @AppStorage(AppPreferences.openingBalanceKey) private var openingBalance = 0.0
    @AppStorage(AppPreferences.savingsTargetKey) private var savingsTarget = 0.0
    @AppStorage(OwnAccountsConfig.ownNamesKey) private var ownNames = ""
    @AppStorage(AppLockController.timeoutKey) private var lockTimeout = 60
    @AppStorage(NotificationPreferences.enabledKey) private var notifications = false
    @AppStorage(NotificationPreferences.budgetsKey) private var notifyBudgets = true
    @AppStorage(NotificationPreferences.paymentsKey) private var notifyPayments = true
    @Environment(AppLockController.self) private var lock

    @State private var exportDocument: JSONDocument?
    @State private var exportName = "finanzas.json"
    @State private var showExporter = false
    @State private var excelDocument: ExcelDocument?
    @State private var showExcelExporter = false
    @State private var showImporter = false
    @State private var confirmDelete = false
    @State private var message: String?
    @State private var securityMessage: String?
    @State private var showReport = false
    @State private var showWelcome = false

    var body: some View {
        Form {
            Section(loc("General")) {
                Picker(loc("Currency"), selection: $currency) {
                    ForEach(AppPreferences.supportedCurrencies, id: \.self) { Text($0).tag($0) }
                }
                Text(loc("Only changes the currency symbol; amounts are not converted.")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                Picker(loc("Appearance"), selection: $appearance) {
                    Text(loc("System")).tag(AppAppearance.system.rawValue)
                    Text(loc("Dark")).tag(AppAppearance.dark.rawValue)
                    Text(loc("Light")).tag(AppAppearance.light.rawValue)
                }
                Picker(loc("App language"), selection: $language) {
                    Text(loc("System")).tag(AppLanguage.system.rawValue)
                    Text("Español").tag(AppLanguage.es.rawValue)
                    Text("English").tag(AppLanguage.en.rawValue)
                }
            }

            Section(loc("Your money")) {
                LabeledContent(loc("Opening balance")) {
                    TextField("", value: $openingBalance, format: .number.precision(.fractionLength(0...2)).locale(AppPreferences.locale))
                        .multilineTextAlignment(.trailing).frame(width: 140)
                }
                Text(loc("Cash you already had before your first recorded movement. Used for net worth.")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                LabeledContent(loc("Monthly savings target")) {
                    TextField("", value: $savingsTarget, format: .number.precision(.fractionLength(0...2)).locale(AppPreferences.locale))
                        .multilineTextAlignment(.trailing).frame(width: 140)
                }
            }

            Section(loc("My accounts")) {
                LabeledContent(loc("Banks")) { Text(OwnAccountsConfig.defaultBanks.map(\.name).joined(separator: ", ")).foregroundStyle(AppTheme.textSecondary) }
                TextField(loc("My name(s) in transfers"), text: $ownNames, prompt: Text("Alejandro Foncubierta"))
                Text(loc("Separate several names with commas. Transfers between your own accounts are detected and never counted as income or expenses.")).font(.caption).foregroundStyle(AppTheme.textSecondary)
            }

            Section(loc("Security")) {
                Toggle(isOn: Binding(get: { lock.isEnabled }, set: { value in Task { await setLock(value) } })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(loc("Lock with Touch ID or password"))
                        Text(loc("Finanzas asks to unlock when it opens and after you have been away.")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                    }
                }
                .accessibilityLabel(loc("Lock with Touch ID or password"))
                .accessibilityHint(loc("Finanzas asks to unlock when it opens and after you have been away."))
                if lock.isEnabled {
                    Picker(loc("Lock after leaving the app"), selection: $lockTimeout) {
                        Text(loc("Immediately")).tag(0)
                        Text(loc("After 1 minute")).tag(60)
                        Text(loc("After 5 minutes")).tag(300)
                        Text(loc("After 15 minutes")).tag(900)
                    }
                    Text(loc("It also locks when the screen locks or the display sleeps.")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                }
                if let securityMessage { Text(securityMessage).font(.caption).foregroundStyle(AppTheme.warning) }
            }

            Section(loc("Reminders")) {
                Toggle(loc("Notifications"), isOn: Binding(get: { notifications }, set: { value in Task { await setNotifications(value) } }))
                if notifications {
                    Toggle(loc("Budget alerts (80% and over the limit)"), isOn: $notifyBudgets)
                    Toggle(loc("Upcoming loan and subscription payments"), isOn: $notifyPayments)
                }
                Text(loc("Notifications are created on this Mac and never include amounts.")).font(.caption).foregroundStyle(AppTheme.textSecondary)
            }

            Section(loc("Categorization")) {
                NavigationLink(loc("Categorization rules")) { CategorizationRulesView() }
                Button(loc("Re-categorize “Other” movements")) { recategorize() }
                Text(loc("Uses known merchants, your rules and what you categorised before. Only movements in “Other” change."))
                    .font(.caption).foregroundStyle(AppTheme.textSecondary)
            }

            BackupSettingsSection()

            Section(loc("Reports")) {
                Button(loc("Export PDF report…")) { showReport = true }
                Text(loc("A printable monthly or annual summary, generated on this Mac.")).font(.caption).foregroundStyle(AppTheme.textSecondary)
            }

            Section(loc("Data management")) {
                Button(loc("Export to Excel…")) { exportExcel() }
                Button(loc("Export all data (JSON)…")) { export(all: true) }
                Button(loc("Export settings…")) { export(all: false) }
                Button(loc("Import settings…")) { showImporter = true }
                Button(loc("Delete all local data…"), role: .destructive) { confirmDelete = true }.foregroundStyle(AppTheme.negative)
                if let message { Text(message).font(.caption).foregroundStyle(AppTheme.textSecondary) }
            }

            Section(loc("Privacy")) {
                Text(loc("Your financial records stay on this Mac. Bank statements are processed locally and are never uploaded. Configured market quotes are requested from Yahoo Finance using public instrument and currency symbols, without sending your holdings, amounts or transactions."))
                    .font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                Text(loc("Only the last four digits of an account are kept.")).font(.subheadline).foregroundStyle(AppTheme.textSecondary)
            }

            Section(loc("Help")) {
                Button(loc("Show welcome guide")) { showWelcome = true }
                NavigationLink(loc("Diagnostic log")) { DiagnosticsView() }
            }

            Section(loc("About")) {
                LabeledContent(loc("Version"), value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                Text(loc("Finanzas tracks your finances. It is not a broker and does not give financial advice."))
                    .font(.caption).foregroundStyle(AppTheme.textSecondary)
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(AppTheme.background)
        
        .navigationTitle(loc("Settings"))
        .fileExporter(isPresented: $showExporter, document: exportDocument, contentType: .json, defaultFilename: exportName) { result in
            if case .failure(let error) = result { message = error.localizedDescription } else { message = loc("Exported.") }
        }
        .fileExporter(isPresented: $showExcelExporter, document: excelDocument, contentType: .xlsx, defaultFilename: loc("Finanzas report")) { result in
            if case .failure(let error) = result { message = error.localizedDescription } else { message = loc("Exported.") }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.json]) { result in importSettings(result) }
        .sheet(isPresented: $showReport) { ReportExportView() }
        .sheet(isPresented: $showWelcome) { OnboardingView() }
        .confirmationDialog(loc("Delete all local data?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(loc("Delete everything"), role: .destructive) { deleteAll() }
        } message: {
            Text(loc("Transactions, budgets, loans, investments, goals and rules will be permanently deleted. A safety copy is saved first, so you can still restore it."))
        }
    }

    private func export(all: Bool) {
        do {
            exportDocument = JSONDocument(data: all ? try DataExportService.exportAll(from: context) : try DataExportService.exportSettings(from: context))
            exportName = all ? "finanzas-data.json" : "finanzas-settings.json"
            showExporter = true
        } catch { message = error.localizedDescription }
    }

    private func exportExcel() {
        do {
            excelDocument = ExcelDocument(data: try DataExportService.exportExcel(from: context))
            showExcelExporter = true
        } catch { message = error.localizedDescription }
    }

    private func importSettings(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let added = try DataExportService.importSettings(Data(contentsOf: url), into: context)
            message = loc("Settings imported. %d new rules added.", added)
        } catch { message = loc("That file is not a valid settings export.") }
    }

    private func recategorize() {
        do {
            let changed = try CategoryAdvisor.recategorizeOther(in: context)
            message = changed == 0 ? loc("No movements could be categorized with confidence.") : loc("%d movements were re-categorized.", changed)
        } catch { message = error.localizedDescription }
    }

    private func deleteAll() {
        do {
            // Deleting everything is the one action with no undo, so a safety copy always comes first.
            try BackupCoordinator.makeSafetyCopy(context: context)
        } catch {
            ErrorLog.shared.record(.error, "delete", "Safety copy failed; nothing was deleted.", error: error)
            message = loc("A safety copy could not be saved, so nothing was deleted: %@", error.localizedDescription)
            return
        }
        do { try DataExportService.deleteAllData(in: context); message = loc("All local data was deleted. The safety copy is in the backup list.") }
        catch { ErrorLog.shared.record(.error, "delete", "Delete all failed.", error: error); message = error.localizedDescription }
    }

    private func setLock(_ on: Bool) async {
        if await lock.setEnabled(on) { securityMessage = nil } else {
            securityMessage = lock.canAuthenticate ? loc("The lock was not changed: authentication did not succeed.") : loc("This Mac cannot authenticate: set a login password or Touch ID first.")
        }
    }

    private func setNotifications(_ on: Bool) async {
        guard on else { notifications = false; await NotificationService.shared.removeAll(); return }
        let granted = await NotificationService.shared.requestAuthorization()
        notifications = granted
        securityMessage = granted ? nil : loc("Notifications are blocked. Allow them for Finanzas in System Settings ▸ Notifications.")
    }
}
