import SwiftUI
import SwiftData

struct ImportPreviewView: View {
    @Bindable var model: ImportViewModel
    @Environment(\.modelContext) private var context
    @State private var editing: ImportedTransaction.ID?
    @State private var showOptions = false
    @State private var always = false
    private let quick: [FinanceCategory] = [.housing, .supermarket, .eatingOut, .transport, .shopping, .leisure, .health, .subscriptions, .other]

    var body: some View {
        let summary = model.summary
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 16) {
                    header(summary)
                    if !model.foreignCurrencies.isEmpty { currencyCard }
                    list
                }
                .padding(24)
            }
            Divider().overlay(AppTheme.separator)
            footer(summary)
        }
        .onAppear { showOptions = model.bankName == nil }
    }

    // MARK: Header

    private func header(_ s: ImportSummary) -> some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(s.fileName).eyebrowStyle().lineLimit(1)
                        Text(loc("%d movements detected", s.detected)).font(.title3.weight(.semibold)).foregroundStyle(AppTheme.textPrimary)
                        if let first = s.firstDate, let last = s.lastDate {
                            Text("\(DateFormat.full(first)) – \(DateFormat.full(last))").font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                        }
                    }
                    Spacer()
                }
                HStack(spacing: 28) {
                    stat(loc("Income"), CurrencyFormatter.string(s.income), AppTheme.positive)
                    stat(loc("Expenses"), CurrencyFormatter.string(s.expenses), AppTheme.textPrimary)
                    if s.internalTransfers > 0 {
                        stat(loc("Between my accounts"), CurrencyFormatter.string(s.transferVolume), AppTheme.textSecondary)
                    }
                }
                DisclosureGroup(isExpanded: $showOptions) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 6) {
                                badge("checkmark.circle", loc("%d categorized automatically", s.autoCategorized), AppTheme.positive)
                                if s.internalTransfers > 0 {
                                    badge("arrow.left.arrow.right", loc("%d transfers between your accounts: not counted as income or expenses", s.internalTransfers), AppTheme.textSecondary)
                                }
                                if s.duplicates > 0 { badge("circle.dashed", loc("%d already exist", s.duplicates), AppTheme.textSecondary) }
                                if model.skippedRows > 0 { badge("minus.circle", loc("%d rows skipped (not movements or unreadable)", model.skippedRows), AppTheme.textSecondary) }
                            }
                            Spacer()
                            bankPicker
                        }
                        HStack {
                            TextField(loc("Account ending (optional)"), text: $model.accountIdentifier).textFieldStyle(.roundedBorder).frame(width: 240)
                            Button(loc("Apply account")) { model.parse() }
                            Spacer()
                        }
                    }
                    .padding(.top, 8)
                } label: {
                    Text(loc("Import details")).font(.subheadline.weight(.medium))
                }
                .tint(AppTheme.accent)
            }
        }
    }

    private var currencyCard: some View {
        FinanceCard(secondary: true) {
            VStack(alignment: .leading, spacing: 10) {
                Label(loc("Movements in other currencies"), systemImage: "eurosign.arrow.circlepath").font(.subheadline.weight(.semibold))
                Text(loc("Enter the exchange rate your bank applied so they count correctly in %@. Without a rate they would be counted at face value.", AppPreferences.currencyCode))
                    .font(.caption).foregroundStyle(AppTheme.textSecondary)
                ForEach(model.foreignCurrencies) { currency in
                    FXRateRow(currency: currency) { model.setRate(currency.code, $0) }
                }
            }
        }
    }

    private var bankPicker: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text(loc("Bank")).eyebrowStyle()
            Picker("", selection: Binding(get: { model.bankName ?? "" }, set: { model.bankName = $0.isEmpty ? nil : $0; model.parse() })) {
                Text(loc("Not specified")).tag("")
                ForEach(ImportViewModel.knownBanks, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden().frame(width: 150)
            Text(loc("Used to detect transfers between your banks.")).font(.caption2).foregroundStyle(AppTheme.textSecondary)
        }
    }

    private func stat(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).eyebrowStyle()
            Text(value).font(AppTheme.amountFont(.title3)).foregroundStyle(color)
        }
    }

    private func badge(_ symbol: String, _ text: String, _ color: Color) -> some View {
        Label(text, systemImage: symbol).font(.subheadline).foregroundStyle(color)
    }

    // MARK: Rows

    private var list: some View {
        let queue = model.reviewQueue
        let queueIDs = Set(queue.map(\.id))
        let rest = model.transactions.filter { !queueIDs.contains($0.id) }
        return VStack(alignment: .leading, spacing: 16) {
            if !queue.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label(loc("%d need review", queue.count), systemImage: "exclamationmark.triangle.fill")
                            .font(.headline).foregroundStyle(AppTheme.warning)
                        Spacer()
                        Toggle(loc("Always classify similar movements this way"), isOn: $always).toggleStyle(.checkbox).font(.subheadline)
                    }
                    FinanceCard(padding: 6) { rows(queue, review: true) }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                if !queue.isEmpty { Text(loc("Everything else")).font(.headline) }
                FinanceCard(padding: 6) { rows(rest, review: false) }
            }
        }
    }

    private func rows(_ items: [ImportedTransaction], review: Bool) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(items) { tx in
                row(tx, review: review)
                if tx.id != items.last?.id { Divider().overlay(AppTheme.separator).padding(.leading, 48) }
            }
        }
    }

    /// Quick fix for an uncertain movement, right in its row.
    private func reviewActions(_ tx: ImportedTransaction) -> some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(tx.amount > 0 ? FinanceCategory.incomeCategories : quick) { category in
                    Button { model.setCategory(tx.id, category, always: always) } label: { Label(category.displayName, systemImage: category.symbolName) }
                }
                if tx.amount > 0 {
                    Menu(loc("It's a refund of a purchase…")) {
                        ForEach(FinanceCategory.refundCategories) { category in
                            Button { model.setCategory(tx.id, category, always: always) } label: { Label(category.displayName, systemImage: category.symbolName) }
                        }
                    }
                }
                Divider()
                Button { model.setTransfer(tx.id, true) } label: { Label(loc("It's a transfer between my own accounts"), systemImage: "arrow.left.arrow.right") }
            } label: { Text(loc("What is this?")) }
            .menuStyle(.button).fixedSize()
            Button(loc("Keep as is")) { model.markReviewed(tx.id) }.buttonStyle(.borderless).fixedSize()
        }
    }

    private func row(_ tx: ImportedTransaction, review: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            mainRow(tx, review: review)
            if review { reviewActions(tx).padding(.leading, 44) }
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .opacity(tx.shouldImport ? 1 : 0.55)
        .accessibilityElement(children: .combine)
    }

    private func mainRow(_ tx: ImportedTransaction, review: Bool) -> some View {
        HStack(spacing: 12) {
            Button { model.toggleImport(tx.id) } label: {
                Image(systemName: tx.shouldImport ? "checkmark.circle.fill" : "circle")
                    .font(.title3).foregroundStyle(tx.shouldImport ? AppTheme.accent : AppTheme.textSecondary)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tx.shouldImport ? loc("Selected for import") : loc("Not selected"))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    statusIcon(tx)
                    Text(tx.merchantName).font(.subheadline.weight(.medium)).foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                }
                Group {
                    if tx.isDuplicate {
                        Text(loc("Already imported"))
                    } else if tx.isInternalTransfer {
                        Text(tx.transferReason ?? loc("Transfer between my accounts"))
                    } else {
                        Text("\(tx.category.displayName)\(tx.needsReview ? " · " + loc("Needs review") : "")")
                        if tx.categorySource == .learned, let reason = tx.categoryReason { Text(reason) }
                    }
                }
                .font(.caption).foregroundStyle(tx.needsReview ? AppTheme.warning : AppTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            if tx.type == .income && !tx.isInternalTransfer && !review {
                Text(loc("Budget month: %@", DateFormat.monthYear(tx.accountingDate())))
                    .font(.caption).foregroundStyle(AppTheme.accent)
            }
            Text(DateFormat.dayMonth(tx.date)).font(.caption).foregroundStyle(AppTheme.textSecondary)
            VStack(alignment: .trailing, spacing: 1) {
                Text(CurrencyFormatter.string(tx.amount, signed: true))
                if let code = tx.originalCurrencyCode, let original = tx.originalAmount {
                    Text(CurrencyFormatter.string(original, code: code, signed: true)).font(.caption2).foregroundStyle(tx.needsFXRate ? AppTheme.warning : AppTheme.textSecondary)
                }
            }
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(tx.isInternalTransfer ? AppTheme.textSecondary : (tx.amount > 0 ? AppTheme.positive : AppTheme.textPrimary))
                .fixedSize()
                .frame(minWidth: 110, alignment: .trailing)
            Button { editing = tx.id } label: { Image(systemName: "slider.horizontal.3") }
                .buttonStyle(.borderless).help(loc("Edit"))
                .popover(isPresented: Binding(get: { editing == tx.id }, set: { if !$0 { editing = nil } })) {
                    EditImportedRow(model: model, id: tx.id)
                }
        }
    }

    @ViewBuilder private func statusIcon(_ tx: ImportedTransaction) -> some View {
        if tx.isDuplicate { Image(systemName: "circle.dashed").foregroundStyle(AppTheme.textSecondary) }
        else if tx.isInternalTransfer { Image(systemName: "arrow.left.arrow.right").foregroundStyle(AppTheme.textSecondary) }
        else if tx.needsReview { Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(AppTheme.warning) }
        else { Image(systemName: "checkmark").foregroundStyle(AppTheme.positive) }
    }

    // MARK: Footer

    private func footer(_ s: ImportSummary) -> some View {
        HStack(spacing: 12) {
            if model.pendingRateCount > 0 {
                Label(loc("%d movements need an exchange rate", model.pendingRateCount), systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote).foregroundStyle(AppTheme.warning)
            }
            if let message = model.errorMessage { Text(message).font(.footnote).foregroundStyle(AppTheme.negative).fixedSize(horizontal: false, vertical: true) }
            Spacer()
            Button(loc("Select all")) { model.selectAll(true) }.buttonStyle(.borderless)
            Button(loc("Import %d movements", s.selected)) { model.commit(context: context) }
                
                .buttonStyle(CompactPrimaryButtonStyle()).keyboardShortcut(.defaultAction)
                .disabled(s.selected == 0 || model.pendingRateCount > 0)
                .help(model.pendingRateCount > 0 ? loc("Enter the exchange rate for the foreign-currency movements first.") : "")
        }
        .padding(16)
    }
}

/// Popover to correct one row. The amount is locked until the user explicitly unlocks it.
struct EditImportedRow: View {
    @Bindable var model: ImportViewModel
    let id: UUID
    @State private var always = false
    @State private var amountUnlocked = false
    @State private var amountText = ""

    private var tx: ImportedTransaction? { model.transactions.first { $0.id == id } }

    var body: some View {
        if let tx {
            VStack(alignment: .leading, spacing: 14) {
                Text(loc("Edit movement")).eyebrowStyle()
                Text(tx.originalDescription).font(.caption.monospaced()).foregroundStyle(AppTheme.textSecondary)
                    .textSelection(.enabled).frame(maxWidth: 320, alignment: .leading)

                TextField(loc("Name"), text: Binding(get: { tx.merchantName }, set: { v in model.update(id) { $0.merchantName = v } }))
                    .textFieldStyle(.roundedBorder)

                Picker(loc("Category"), selection: Binding(get: { tx.category }, set: { model.setCategory(id, $0, always: always) })) {
                    ForEach(FinanceCategory.allCases) { Label($0.displayName, systemImage: $0.symbolName).tag($0) }
                }
                Toggle(loc("Always categorize similar movements this way"), isOn: $always).toggleStyle(.checkbox)

                DatePicker(loc("Date"), selection: Binding(get: { tx.date }, set: { v in model.update(id) { $0.date = v } }), displayedComponents: .date)

                if tx.type == .income && !tx.isInternalTransfer {
                    Text(loc("Budget month: %@", DateFormat.monthYear(tx.accountingDate())))
                    Toggle(loc("Choose budget month"), isOn: Binding(
                        get: { tx.allocationMonth != nil },
                        set: { enabled in model.update(id) { $0.allocationMonth = enabled ? tx.accountingDate() : nil } }
                    ))
                    if tx.allocationMonth != nil {
                        DatePicker(loc("Budget month"), selection: Binding(
                            get: { tx.allocationMonth ?? tx.accountingDate() },
                            set: { v in model.update(id) { $0.allocationMonth = Calendar.current.startOfMonth(for: v) } }
                        ), displayedComponents: .date)
                    }
                }

                Toggle(loc("Transfer between my own accounts"), isOn: Binding(get: { tx.isInternalTransfer }, set: { model.setTransfer(id, $0) }))
                    .toggleStyle(.checkbox)

                if amountUnlocked {
                    TextField(loc("Amount"), text: $amountText).textFieldStyle(.roundedBorder)
                        .onSubmit { if let v = AmountParser.parse(amountText), v != 0 { model.update(id) { $0.amount = v } } }
                    Text(loc("Press Return to apply. Negative = expense.")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                } else {
                    Button(loc("Edit amount…")) { amountText = CurrencyFormatter.editable(tx.amount); amountUnlocked = true }.buttonStyle(.borderless)
                }
            }
            .padding(18).frame(width: 360)
        }
    }
}


/// One currency of the statement with its rate field.
private struct FXRateRow: View {
    let currency: ImportViewModel.ForeignCurrency
    let apply: (Double) -> Void
    @State private var text = ""

    var body: some View {
        HStack {
            Text(loc("%d movements in %@", currency.count, currency.code)).font(.subheadline)
            Spacer()
            Text("1 \(currency.code) =").font(.subheadline).foregroundStyle(AppTheme.textSecondary)
            TextField(loc("Rate"), text: $text)
                .textFieldStyle(.roundedBorder).frame(width: 90).multilineTextAlignment(.trailing)
                .onSubmit(commit)
                .accessibilityLabel(loc("Exchange rate for %@", currency.code))
            Text(AppPreferences.currencyCode).font(.subheadline).foregroundStyle(AppTheme.textSecondary)
            Button(loc("Apply"), action: commit).buttonStyle(SecondaryButtonStyle()).disabled(parsed == nil)
        }
        .onAppear { if let rate = currency.rate { text = CurrencyFormatter.editable(rate, maxFractionDigits: 6) } }
    }

    private var parsed: Double? { AmountParser.parse(text).flatMap { $0 > 0 ? $0 : nil } }
    private func commit() { if let parsed { apply(parsed) } }
}
