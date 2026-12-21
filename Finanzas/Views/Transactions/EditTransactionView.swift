import SwiftUI
import SwiftData

struct EditTransactionView: View {
    let transaction: FinanceTransaction
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: TransactionDraft
    @State private var saveError: String?

    init(transaction: FinanceTransaction) {
        self.transaction = transaction
        _draft = State(initialValue: TransactionDraft(transaction))
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetTitle(title: loc("Edit transaction"))

            ScrollView {
                TransactionEntryForm(draft: $draft).padding(.horizontal, 24).padding(.bottom, 12)
            }

            if let saveError { Text(saveError).font(.footnote).foregroundStyle(AppTheme.negative).padding(.horizontal, 24) }
            SheetFooter(confirmTitle: loc("Save changes"), isDisabled: !draft.isValid, onCancel: { dismiss() }, onConfirm: save)
        }
        .sheetFrame(width: 520, height: 540)
        .sheetActionsTouchBar(confirmTitle: loc("Save changes"), isDisabled: !draft.isValid,
                              items: transactionTouchBarItems(draft: $draft), onCancel: { dismiss() }, onConfirm: save)
        .background(AppTheme.background)
        
    }

    private func save() {
        draft.apply(to: transaction)
        do {
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            saveError = loc("Could not save: %@", error.localizedDescription)
        }
    }
}
