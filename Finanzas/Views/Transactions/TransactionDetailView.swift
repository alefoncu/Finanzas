import SwiftUI
import SwiftData

struct TransactionDetailView: View {
    let transaction: FinanceTransaction
    /// Set when the view is the side pane of Movements: it then has its own header and no window toolbar.
    var onClose: (() -> Void)?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showEdit = false
    @State private var confirmDelete = false
    @State private var showTechnical = false

    var body: some View {
        if let onClose {
            VStack(spacing: 0) {
                HStack {
                    Button(action: onClose) { Label(loc("Close"), systemImage: "xmark") }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .keyboardShortcut(.cancelAction)
                        .help(loc("Close"))
                    Spacer()
                    Button(loc("Edit")) { showEdit = true }
                }
                .padding(.horizontal, 16).padding(.top, 14)
                content
            }
            .modifier(dialogs)
        } else {
            page
        }
    }

    private var page: some View {
        content
        .screenBackground()
        .financeTouchBar(context: "transactionDetail", items: [
            .button(TouchBarButton(id: "back", title: "", symbol: "chevron.backward", label: loc("Back"), action: { dismiss() }))
        ], primary: TouchBarButton(id: "edit", title: loc("Edit"), symbol: "pencil", prominent: true,
                                   action: { showEdit = true }), isPresented: showEdit || confirmDelete)
        .navigationTitle(loc("Transaction"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button(loc("Edit")) { showEdit = true } }
        }
        .modifier(dialogs)
    }

    private var dialogs: TransactionDialogs {
        TransactionDialogs(transaction: transaction, showEdit: $showEdit, confirmDelete: $confirmDelete) {
            if let onClose { onClose() } else { dismiss() }
        }
    }

    private var content: some View {
        ScrollView {
            VStack(spacing: 16) {
                FinanceCard {
                    VStack(spacing: 12) {
                        CategoryIcon(category: transaction.category, size: 56)
                        Text(transaction.displayTitle).font(.title3.weight(.semibold)).foregroundStyle(AppTheme.textPrimary)
                        CurrencyText(
                            amount: transaction.signedAmount, signed: true, font: AppTheme.amountFont(.largeTitle),
                            color: transaction.type == .income ? AppTheme.positive : AppTheme.textPrimary
                        )
                    }
                    .frame(maxWidth: .infinity)
                }

                FinanceCard {
                    VStack(spacing: 14) {
                        if transaction.isInternalTransfer { row(loc("Kind"), loc("Transfer between my accounts")) }
                        if transaction.isSplit {
                            ForEach(transaction.categoryParts, id: \.category) { part in
                                row(part.category.displayName, CurrencyFormatter.shown(part.amount))
                            }
                        } else {
                            row(loc("Category"), transaction.category.displayName)
                        }
                        row(loc("Date"), DateFormat.full(transaction.date))
                        if let account = AccountMask.display(transaction.accountIdentifier) { row(loc("Account"), account) }
                        if !transaction.note.isEmpty { row(loc("Note"), transaction.note) }
                        if !transaction.tags.isEmpty { row(loc("Tags"), transaction.tags.map { "#\($0)" }.joined(separator: " ")) }

                        DisclosureGroup(isExpanded: $showTechnical) {
                            VStack(spacing: 14) {
                                if transaction.categoryWasConfirmed && !transaction.isSplit { row(loc("Categorization"), loc("Confirmed by you")) }
                                if transaction.hasForeignCurrency {
                                    row(loc("Original amount"), CurrencyFormatter.shown(transaction.originalAmount, code: transaction.originalCurrencyCode))
                                    row(loc("Exchange rate"), "1 \(transaction.originalCurrencyCode) = \(CurrencyFormatter.editable(transaction.fxRateToBase, maxFractionDigits: 6)) \(AppPreferences.currencyCode)")
                                }
                                if let bank = transaction.bankName { row(loc("Bank"), bank) }
                                if transaction.type == .income && !transaction.isInternalTransfer {
                                    row(loc("Budget month"), DateFormat.monthYear(transaction.accountingDate()))
                                }
                                row(loc("Source"), transaction.source.displayName)
                                if let original = transaction.originalDescription, !original.isEmpty {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(loc("Original bank description")).eyebrowStyle()
                                        Text(original).font(.footnote.monospaced()).foregroundStyle(AppTheme.textPrimary).textSelection(.enabled)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .padding(.top, 12)
                        } label: {
                            Text(loc("Details")).font(.subheadline.weight(.medium))
                        }
                        .tint(AppTheme.accent)
                    }
                }

                Button(role: .destructive) { confirmDelete = true } label: {
                    Label(loc("Delete transaction"), systemImage: "trash")
                }
                .buttonStyle(SecondaryButtonStyle())
            }
            .padding(onClose == nil ? AppTheme.Spacing.screen : 16)
            .contentColumn(maxWidth: 620)
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).foregroundStyle(AppTheme.textSecondary)
            Spacer(minLength: 16)
            Text(value).foregroundStyle(AppTheme.textPrimary).multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }
}

private struct TransactionDialogs: ViewModifier {
    let transaction: FinanceTransaction
    @Binding var showEdit: Bool
    @Binding var confirmDelete: Bool
    let onDeleted: () -> Void
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $showEdit) { EditTransactionView(transaction: transaction) }
            .confirmationDialog(loc("Delete this transaction?"), isPresented: $confirmDelete) {
                Button(loc("Delete"), role: .destructive) {
                    context.delete(transaction)
                    if context.saveOrRollback("transactions") { onDeleted() }
                }
            }
    }
}
