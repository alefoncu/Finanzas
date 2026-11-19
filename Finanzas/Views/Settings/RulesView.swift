import SwiftUI
import SwiftData

/// Categorisation rules: by merchant text, amount range, account or bank, each with a preview of its impact.
struct CategorizationRulesView: View {
    @Query(sort: \MerchantCategoryRule.createdAt, order: .reverse) private var rules: [MerchantCategoryRule]
    @Environment(\.modelContext) private var context
    @State private var editing: MerchantCategoryRule?
    @State private var showAdd = false
    @State private var pendingDelete: MerchantCategoryRule?

    var body: some View {
        List {
            if rules.isEmpty {
                Text(loc("No rules yet. Create one, or correct a category while importing and ask the app to remember it."))
                    .foregroundStyle(AppTheme.textSecondary)
            }
            ForEach(rules) { rule in
                HStack {
                    Button { editing = rule } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(title(rule)).foregroundStyle(rule.isEnabled ? AppTheme.textPrimary : AppTheme.textSecondary)
                            Text(conditions(rule)).font(.caption).foregroundStyle(AppTheme.textSecondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(loc("Opens the editor"))
                    Spacer()
                    Label(rule.category.displayName, systemImage: rule.category.symbolName).font(.caption).foregroundStyle(rule.category.labelColor)
                    Toggle("", isOn: Binding(get: { rule.isEnabled }, set: { rule.isEnabled = $0; context.saveOrRollback("rules") })).labelsHidden()
                        .accessibilityLabel(loc("Enabled"))
                    Button(role: .destructive) { pendingDelete = rule } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless).accessibilityLabel(loc("Delete"))
                }
            }
        }
        .navigationTitle(loc("Categorization rules"))
        .toolbar { ToolbarItem(placement: .primaryAction) { Button { showAdd = true } label: { Label(loc("Add rule"), systemImage: "plus") } } }
        .sheet(isPresented: $showAdd) { RuleEditorView(rule: nil) }
        .sheet(item: $editing) { RuleEditorView(rule: $0) }
        .confirmationDialog(loc("Delete this rule?"), isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button(loc("Delete"), role: .destructive) {
                if let rule = pendingDelete { context.delete(rule); context.saveOrRollback("rules") }
                pendingDelete = nil
            }
        } message: { Text(loc("Movements already categorized keep their category.")) }
    }

    private func title(_ rule: MerchantCategoryRule) -> String {
        rule.merchantPattern.isEmpty ? loc("Any text") : rule.merchantPattern.capitalized
    }

    private func conditions(_ rule: MerchantCategoryRule) -> String {
        var parts: [String] = []
        if !rule.merchantPattern.isEmpty { parts.append(rule.matchMode.displayName.lowercased()) }
        if rule.minAmount > 0 && rule.maxAmount > 0 { parts.append("\(CurrencyFormatter.shownCompact(rule.minAmount))–\(CurrencyFormatter.shownCompact(rule.maxAmount))") }
        else if rule.minAmount > 0 { parts.append("≥ \(CurrencyFormatter.shownCompact(rule.minAmount))") }
        else if rule.maxAmount > 0 { parts.append("≤ \(CurrencyFormatter.shownCompact(rule.maxAmount))") }
        if !rule.accountDigits.isEmpty { parts.append("•••• \(rule.accountDigits)") }
        if !rule.bankName.isEmpty { parts.append(rule.bankName) }
        return parts.isEmpty ? " " : parts.joined(separator: " · ")
    }
}

struct RuleEditorView: View {
    let rule: MerchantCategoryRule?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var transactions: [FinanceTransaction]

    @State private var pattern = ""
    @State private var mode: RuleMatchMode = .contains
    @State private var minText = ""
    @State private var maxText = ""
    @State private var account = ""
    @State private var bank = ""
    @State private var category: FinanceCategory = .other
    @State private var applyNow = true
    @State private var error: String?

    private var draftRule: CategoryRule {
        CategoryRule(
            pattern: TransactionFingerprint.normalize(pattern), category: category, matchMode: mode,
            minAmount: AmountParser.parse(minText).flatMap { $0 > 0 ? $0 : nil }, maxAmount: AmountParser.parse(maxText).flatMap { $0 > 0 ? $0 : nil },
            accountDigits: account.trimmingCharacters(in: .whitespaces).isEmpty ? nil : account.trimmingCharacters(in: .whitespaces),
            bankName: bank.isEmpty ? nil : bank
        )
    }

    var body: some View {
        let draft = draftRule
        let impact = RuleImpact.evaluate(draft, in: transactions)
        VStack(spacing: 0) {
            SheetTitle(title: rule == nil ? loc("New rule") : loc("Edit rule"))

            Form {
                Section(loc("When the movement…")) {
                    TextField(loc("Merchant or description"), text: $pattern, prompt: Text("Amazon"))
                    Picker(loc("Text"), selection: $mode) { ForEach(RuleMatchMode.allCases) { Text($0.displayName).tag($0) } }
                    TextField(loc("Amount from"), text: $minText, prompt: Text(loc("no minimum")))
                    TextField(loc("Amount up to"), text: $maxText, prompt: Text(loc("no maximum")))
                    TextField(loc("Account ends in"), text: $account, prompt: Text(loc("any account")))
                    Picker(loc("Bank"), selection: $bank) {
                        Text(loc("Any bank")).tag("")
                        ForEach(ImportViewModel.knownBanks, id: \.self) { Text($0).tag($0) }
                    }
                }
                Section(loc("…categorise it as")) {
                    Picker(loc("Category"), selection: $category) { ForEach(FinanceCategory.allCases) { Text($0.displayName).tag($0) } }
                }
                Section(loc("Impact")) {
                    if !draft.hasConditions {
                        Text(loc("Add at least one condition.")).foregroundStyle(AppTheme.textSecondary)
                    } else {
                        Text(loc("Matches %d existing movements; %d would change category.", impact.matching, impact.wouldChange))
                        if !impact.examples.isEmpty { Text(impact.examples.joined(separator: ", ")).font(.caption).foregroundStyle(AppTheme.textSecondary) }
                        if impact.wouldChange > 0 { Toggle(loc("Apply to existing movements now"), isOn: $applyNow) }
                    }
                }
            }
            .formStyle(.grouped).scrollContentBackground(.hidden)

            if let error { Text(error).font(.footnote).foregroundStyle(AppTheme.negative).padding(.horizontal, 24) }
            SheetFooter(confirmTitle: loc("Save rule"), isDisabled: !draft.hasConditions, onCancel: { dismiss() }, onConfirm: { save(draft) })
        }
        .sheetFrame(width: 520, height: 640)
        .sheetActionsTouchBar(confirmTitle: loc("Save rule"), isDisabled: !draft.hasConditions, onCancel: { dismiss() }, onConfirm: { save(draft) })
        .onAppear {
            guard let rule else { return }
            pattern = rule.merchantPattern.capitalized; mode = rule.matchMode; category = rule.category
            minText = rule.minAmount > 0 ? CurrencyFormatter.editable(rule.minAmount, maxFractionDigits: 2) : ""
            maxText = rule.maxAmount > 0 ? CurrencyFormatter.editable(rule.maxAmount, maxFractionDigits: 2) : ""
            account = rule.accountDigits; bank = rule.bankName
        }
    }

    private func save(_ draft: CategoryRule) {
        let target = rule ?? MerchantCategoryRule(merchantPattern: pattern, category: category)
        target.merchantPattern = draft.pattern
        target.matchMode = mode
        target.category = category
        target.minAmount = draft.minAmount ?? 0
        target.maxAmount = draft.maxAmount ?? 0
        target.accountDigits = draft.accountDigits ?? ""
        target.bankName = draft.bankName ?? ""
        if rule == nil { context.insert(target) }
        if applyNow { RuleImpact.apply(draft, to: transactions) }
        do { try context.save(); dismiss() } catch { context.rollback(); self.error = loc("Could not save: %@", error.localizedDescription) }
    }
}
