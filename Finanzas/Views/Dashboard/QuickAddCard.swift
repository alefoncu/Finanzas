import SwiftUI
import SwiftData

/// "Load movement" card: add an expense or income without leaving the dashboard.
struct QuickAddCard: View {
    @Environment(\.modelContext) private var context
    @State private var draft = TransactionDraft()
    @State private var error: String?
    @State private var advisor = CategoryAdvisor()
    @FocusState private var amountFocused: Bool

    var body: some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 14) {
                Text(loc("New transaction")).eyebrowStyle()

                Picker(loc("Type"), selection: Binding(get: { draft.type }, set: { draft.setType($0) })) {
                    ForEach(TransactionType.allCases) { Text($0.displayName).tag($0) }
                }
                .pickerStyle(.segmented)

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(Locale(identifier: Locale.identifier(fromComponents: [NSLocale.Key.currencyCode.rawValue: AppPreferences.currencyCode])).currencySymbol ?? "")
                        .font(.title2).foregroundStyle(AppTheme.textSecondary)
                    TextField("0", text: $draft.amountText)
                        .textFieldStyle(.plain).font(.system(size: 28, weight: .semibold).monospacedDigit())
                        .focused($amountFocused).accessibilityLabel(loc("Amount"))
                }
                .padding(.vertical, 4)
                Divider().overlay(AppTheme.separator)

                Picker(loc("Category"), selection: Binding(get: { draft.category }, set: { draft.choose($0) })) {
                    ForEach(FinanceCategory.selectableCategories(for: draft.type)) { Text($0.pickerName(for: draft.type)).tag($0) }
                }
                .pickerStyle(.menu)
                if let reason = draft.suggestionReason, !draft.categoryIsManual {
                    Label(reason, systemImage: "sparkles").font(.caption).foregroundStyle(AppTheme.accent)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(loc("Date")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                    DatePicker("", selection: $draft.date, displayedComponents: .date).labelsHidden().datePickerStyle(.field)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(loc("Merchant or concept")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                    TextField(loc("e.g. Mercadona"), text: $draft.merchant).textFieldStyle(.roundedBorder)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(loc("Note (optional)")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                    TextField(loc("e.g. Saturday groceries"), text: $draft.note).textFieldStyle(.roundedBorder)
                }
                Toggle(loc("Between my own accounts"), isOn: $draft.isInternalTransfer).toggleStyle(.checkbox).font(.caption)

                if let error { Text(error).font(.caption).foregroundStyle(AppTheme.negative) }
                Button(loc("Add"), action: save).buttonStyle(PrimaryButtonStyle()).disabled(!draft.isValid)
            }
        }
        .onAppear { advisor = CategoryAdvisor.load(from: context) }
        .onChange(of: draft.merchant) { draft.applySuggestion(from: advisor) }
        .onChange(of: draft.note) { draft.applySuggestion(from: advisor) }
        .onChange(of: draft.type) { draft.applySuggestion(from: advisor) }
    }

    private func save() {
        guard let transaction = draft.makeTransaction() else { return }
        context.insert(transaction)
        do {
            try context.save()
            let type = draft.type
            draft = TransactionDraft()
            draft.setType(type)
            advisor = CategoryAdvisor.load(from: context)
            error = nil
            amountFocused = true
        } catch {
            context.rollback()
            self.error = loc("Could not save: %@", error.localizedDescription)
        }
    }
}
