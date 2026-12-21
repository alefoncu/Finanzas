import SwiftUI
import SwiftData

struct AddTransactionView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft = TransactionDraft()
    @State private var saveError: String?

    var body: some View {
        VStack(spacing: 0) {
            SheetTitle(title: loc("New transaction"))

            ScrollView {
                TransactionEntryForm(draft: $draft)
                    .padding(.horizontal, 24).padding(.bottom, 12)
            }

            if let saveError { Text(saveError).font(.footnote).foregroundStyle(AppTheme.negative).padding(.horizontal, 24) }
            SheetFooter(confirmTitle: loc("Save transaction"), isDisabled: !draft.isValid, onCancel: { dismiss() }, onConfirm: save)
        }
        .sheetFrame(width: 520, height: 540)
        .sheetActionsTouchBar(confirmTitle: loc("Save transaction"), isDisabled: !draft.isValid,
                              items: transactionTouchBarItems(draft: $draft), onCancel: { dismiss() }, onConfirm: save)
        .background(AppTheme.background)
        #if DEBUG
        // `-demoDraftCurrency USD` opens the form already in a foreign currency (no pop-up menu to drive in UI reviews).
        .onAppear { if let code = UserDefaults.standard.string(forKey: "demoDraftCurrency") { draft.currencyCode = code } }
        #endif
        
    }

    private func save() {
        guard let transaction = draft.makeTransaction() else { return }
        context.insert(transaction)
        do {
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            saveError = loc("Could not save: %@", error.localizedDescription)
        }
    }
}

#if DEBUG
#Preview {
    AddTransactionView().modelContainer(PreviewData.container(populated: false))
}
#endif
