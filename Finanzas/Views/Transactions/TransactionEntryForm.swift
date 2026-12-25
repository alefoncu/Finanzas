import SwiftUI
import SwiftData

/// Premium entry layout shared by "new" and "edit": the amount is the hero.
struct TransactionEntryForm: View {
    @Binding var draft: TransactionDraft
    @Environment(\.modelContext) private var context
    @State private var advisor = CategoryAdvisor()
    @State private var knownTags: [String] = []
    @State private var showSplits = false
    @State private var showMore = false
    @FocusState private var amountFocused: Bool


    var body: some View {
        VStack(spacing: 22) {
            Picker(loc("Type"), selection: Binding(get: { draft.type }, set: { draft.setType($0) })) {
                ForEach(TransactionType.allCases) { Text($0.displayName).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if symbolLeads { symbolText }
                TextField("0", text: $draft.amountText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 52, weight: .semibold).monospacedDigit())
                    .multilineTextAlignment(.center)
                    .foregroundStyle(draft.type == .income ? AppTheme.positive : AppTheme.textPrimary)
                    .focused($amountFocused)
                    .accessibilityLabel(loc("Amount"))
                    // Hugs the digits so the currency symbol stays next to the number.
                    .frame(width: min(300, max(72, CGFloat(max(draft.amountText.count, 1)) * 34 + 16)))
                if !symbolLeads { symbolText }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)

            VStack(spacing: 12) {
                field(loc("Merchant or concept")) {
                    TextField(loc("e.g. Mercadona"), text: $draft.merchant).textFieldStyle(.plain)
                }
                field(loc("Date")) {
                    DatePicker("", selection: $draft.date, displayedComponents: .date)
                        .labelsHidden().datePickerStyle(.field)
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text(loc("Category")).eyebrowStyle()
                if let reason = draft.suggestionReason, !draft.categoryIsManual {
                    Label(reason, systemImage: "sparkles").font(.caption).foregroundStyle(AppTheme.accent)
                }
                Picker(loc("Category"), selection: Binding(get: { draft.category }, set: { draft.choose($0) })) {
                    ForEach(FinanceCategory.selectableCategories(for: draft.type)) { category in
                        Label(category.pickerName(for: draft.type), systemImage: category.symbolName).tag(category)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            // The rare cases live here: most movements are amount, merchant, category and date.
            DisclosureGroup(isExpanded: $showMore) {
                VStack(spacing: 16) {
                    currencyRow

                    HStack(spacing: 12) {
                        Text(loc("Transfer between my own accounts")).font(.subheadline)
                        Spacer(minLength: 12)
                        Toggle("", isOn: $draft.isInternalTransfer).toggleStyle(.switch).labelsHidden()
                            .accessibilityLabel(loc("Transfer between my own accounts"))
                            .accessibilityHint(loc("Not counted as income or expense."))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    splitSection

                    VStack(spacing: 12) {
                        if draft.type == .income && !draft.isInternalTransfer {
                            field(loc("Budget month")) {
                                Text(DateFormat.monthYear(draft.accountingDate))
                            }
                            Toggle(loc("Choose budget month"), isOn: Binding(
                                get: { draft.allocationMonth != nil },
                                set: { draft.allocationMonth = $0 ? draft.accountingDate : nil }
                            ))
                            if draft.allocationMonth != nil {
                                DatePicker(loc("Budget month"), selection: Binding(
                                    get: { draft.allocationMonth ?? draft.accountingDate },
                                    set: { draft.allocationMonth = Calendar.current.startOfMonth(for: $0) }
                                ), displayedComponents: .date)
                            }
                        }
                        field(loc("Note (optional)")) {
                            TextField(loc("e.g. Saturday groceries"), text: $draft.note).textFieldStyle(.plain)
                        }
                        field(loc("Tags")) {
                            TextField(loc("e.g. vacation, house"), text: $draft.tagsText).textFieldStyle(.plain)
                        }
                        if !suggestedTags.isEmpty {
                            GlassEffectContainer(spacing: 6) {
                                FlowLayout(spacing: 6) {
                                    ForEach(suggestedTags, id: \.self) { tag in
                                        Button { addTag(tag) } label: {
                                            Text("#\(tag)").font(.caption.weight(.medium))
                                        }
                                        .buttonStyle(.glass)
                                        .buttonBorderShape(.capsule)
                                        .controlSize(.small)
                                        .accessibilityLabel(loc("Add tag %@", tag))
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
                .padding(.top, 12)
            } label: {
                Text(loc("More options")).font(.subheadline.weight(.medium))
            }
            .tint(AppTheme.accent)
        }
        .onAppear {
            amountFocused = true
            advisor = CategoryAdvisor.load(from: context)
            knownTags = TagAnalytics.allTags((try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? [])
            draft.applySuggestion(from: advisor)
            showSplits = !draft.splits.isEmpty
            // Editing a movement that already uses an optional field must show it.
            showMore = !draft.splits.isEmpty || draft.isInternalTransfer || draft.isForeign || draft.allocationMonth != nil
                || !draft.note.isEmpty || !draft.tagsText.isEmpty
        }
        .onChange(of: draft.currencyCode) { prefillRate() }
        .onChange(of: draft.merchant) { draft.applySuggestion(from: advisor) }
        .onChange(of: draft.note) { draft.applySuggestion(from: advisor) }
        .onChange(of: draft.type) { draft.applySuggestion(from: advisor) }
    }

    /// "0 €" in Spanish, "€0" in English.
    private var symbolLeads: Bool { AppPreferences.locale.language.languageCode?.identifier == "en" }

    private var symbolText: some View {
        Text(currencySymbol).font(.system(size: 34, weight: .light)).foregroundStyle(AppTheme.textSecondary)
    }

    private var currencySymbol: String {
        Locale(identifier: Locale.identifier(fromComponents: [NSLocale.Key.currencyCode.rawValue: draft.currencyCode]))
            .currencySymbol ?? draft.currencyCode
    }

    // MARK: Currency

    private var currencyRow: some View {
        VStack(spacing: 8) {
            HStack {
                Text(loc("Currency")).font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                Picker(loc("Currency"), selection: $draft.currencyCode) {
                    ForEach(ExchangeRates.choices(), id: \.self) { Text($0).tag($0) }
                }
                .labelsHidden().fixedSize()
                if draft.isForeign {
                    TextField(loc("Rate"), text: $draft.fxRateText)
                        .textFieldStyle(.roundedBorder).frame(width: 90).multilineTextAlignment(.trailing)
                        .accessibilityLabel(loc("Exchange rate: %@ per 1 %@", draft.baseCurrency, draft.currencyCode))
                    Text(draft.baseCurrency + " / 1 " + draft.currencyCode).font(.caption).foregroundStyle(AppTheme.textSecondary)
                }
                Spacer()
            }
            if draft.isForeign {
                Group {
                    if let converted = draft.parsedAmount {
                        Text(loc("Counted as %@ (you can correct the rate to match your bank).", CurrencyFormatter.shown(converted)))
                    } else {
                        Text(loc("Enter the exchange rate to convert this amount to %@.", draft.baseCurrency))
                    }
                }
                .font(.caption).foregroundStyle(AppTheme.textSecondary).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func prefillRate() {
        guard draft.isForeign, draft.fxRateText.trimmingCharacters(in: .whitespaces).isEmpty,
              let rate = ExchangeRates.rate(for: draft.currencyCode) else { return }
        draft.fxRateText = CurrencyFormatter.editable(rate, maxFractionDigits: 6)
    }

    // MARK: Splits

    private var splitSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showSplits {
                HStack {
                    Text(loc("Split across categories")).eyebrowStyle()
                    Spacer()
                    Button(loc("Remove split")) { draft.splits = []; showSplits = false }.buttonStyle(.borderless).font(.caption)
                }
                Text(loc("The main category above keeps whatever the parts below do not cover.")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                ForEach($draft.splits) { $part in
                    HStack {
                        Picker("", selection: $part.category) {
                            ForEach(FinanceCategory.selectableCategories(for: draft.type)) { Text($0.pickerName(for: draft.type)).tag($0) }
                        }
                        .labelsHidden().frame(maxWidth: 180)
                        TextField(loc("Amount"), text: $part.amountText).textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing)
                        Button { draft.splits.removeAll { $0.id == part.id } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless).accessibilityLabel(loc("Remove part"))
                    }
                }
                HStack {
                    Button { draft.splits.append(TransactionDraft.SplitDraft()) } label: { Label(loc("Add part"), systemImage: "plus") }
                        .buttonStyle(.borderless)
                    Spacer()
                    if let remainder = draft.splitRemainder {
                        Text(loc("%@ stays in %@", CurrencyFormatter.shown(remainder), draft.category.displayName))
                            .font(.caption.monospacedDigit()).foregroundStyle(remainder > 0 ? AppTheme.textSecondary : AppTheme.negative)
                    }
                }
                if let problem = draft.splitProblem { Text(problem).font(.caption).foregroundStyle(AppTheme.negative) }
            } else {
                Button { showSplits = true; if draft.splits.isEmpty { draft.splits = [TransactionDraft.SplitDraft()] } } label: {
                    Label(loc("Split across categories"), systemImage: "square.split.2x1")
                }
                .buttonStyle(.borderless).font(.subheadline)
            }
        }
    }

    // MARK: Tags

    private var suggestedTags: [String] {
        let used = Set(draft.parsedTags)
        return knownTags.filter { !used.contains($0) }.prefix(8).map { $0 }
    }

    private func addTag(_ tag: String) {
        let trimmed = draft.tagsText.trimmingCharacters(in: CharacterSet(charactersIn: ", "))
        draft.tagsText = trimmed.isEmpty ? tag : trimmed + ", " + tag
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack {
            Text(title).font(.subheadline).foregroundStyle(AppTheme.textSecondary)
            Spacer(minLength: 16)
            content().multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 46)
        .background(AppTheme.cardSecondary, in: .rect(cornerRadius: AppTheme.Radius.small, style: .continuous))
    }
}
