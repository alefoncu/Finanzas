import SwiftUI
import SwiftData

struct AddLoanPaymentView: View {
    let loan: Loan
    let isExtra: Bool
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var amountText = ""
    @State private var date = Date()
    @State private var recordAsExpense = false
    @State private var error: String?

    private var amount: Double? { AmountParser.parse(amountText).flatMap { $0 > 0 ? $0 : nil } }

    var body: some View {
        VStack(spacing: 0) {
            SheetTitle(title: isExtra ? loc("Extra principal repayment") : loc("Register payment"))
            Text(loan.name).font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24)
            Form {
                TextField(loc("Amount"), text: $amountText)
                DatePicker(loc("Date"), selection: $date, displayedComponents: .date)
                Toggle(loc("Also record as an expense"), isOn: $recordAsExpense)
            }
            .formStyle(.grouped).scrollContentBackground(.hidden).multilineTextAlignment(.trailing)
            VStack(alignment: .leading, spacing: 6) {
                Text(loc("Leave it off if the payment already appears in an imported bank statement."))
                    .font(.footnote).foregroundStyle(AppTheme.textSecondary)
                if let amount, !isExtra {
                    let split = LoanAnalytics.splitPayment(balance: loan.currentBalance, annualPercent: loan.annualInterestRate, payment: amount)
                    Text(loc("Interest %@ · Principal %@", CurrencyFormatter.string(split.interest), CurrencyFormatter.string(split.principal)))
                        .font(.footnote.monospacedDigit()).foregroundStyle(AppTheme.textSecondary)
                }
                if let error { Text(error).font(.footnote).foregroundStyle(AppTheme.negative) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24)
            SheetFooter(confirmTitle: loc("Save"), isDisabled: amount == nil, onCancel: { dismiss() }, onConfirm: save)
        }
        .sheetFrame(width: 440, height: 420)
        .sheetActionsTouchBar(confirmTitle: loc("Save"), isDisabled: amount == nil, onCancel: { dismiss() }, onConfirm: save)
        .background(AppTheme.background)
        .onAppear { if !isExtra { amountText = CurrencyFormatter.editable(loan.monthlyPayment) } }
    }

    private func save() {
        guard let amount else { return }
        do {
            try LoanPaymentService.register(loan: loan, amount: amount, date: date, isExtra: isExtra, recordAsExpense: recordAsExpense, context: context)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
