import SwiftUI
import SwiftData

struct AddLoanView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var lender = ""
    @State private var principal = ""
    @State private var balance = ""
    @State private var rate = ""
    @State private var payment = ""
    @State private var term = ""
    @State private var startDate = Date()
    @State private var nextPayment = Calendar.current.date(byAdding: .month, value: 1, to: Date()) ?? Date()
    @State private var error: String?

    private var parsed: (principal: Double, balance: Double, rate: Double, payment: Double, term: Int)? {
        guard let p = AmountParser.parse(principal), p > 0,
              let b = AmountParser.parse(balance.isEmpty ? principal : balance), b >= 0, b <= p,
              let r = AmountParser.parse(rate.isEmpty ? "0" : rate), r >= 0, r < 100,
              let pay = AmountParser.parse(payment), pay > 0,
              let t = Int(term), t > 0 else { return nil }
        return (p, b, r, pay, t)
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetTitle(title: loc("New loan"))
            Form {
                Section {
                    TextField(loc("Name"), text: $name, prompt: Text(loc("e.g. Car loan")))
                    TextField(loc("Lender"), text: $lender, prompt: Text(loc("e.g. %@", "BBVA")))
                }
                Section(loc("Amounts")) {
                    TextField(loc("Original principal"), text: $principal, prompt: Text(loc("e.g. %@", CurrencyFormatter.editable(12000))))
                    TextField(loc("Current balance"), text: $balance, prompt: Text(loc("Same as original")))
                    TextField(loc("Annual interest rate (%)"), text: $rate, prompt: Text(loc("e.g. %@", CurrencyFormatter.editable(4.5))))
                    TextField(loc("Monthly payment"), text: $payment, prompt: Text(loc("e.g. %@", CurrencyFormatter.editable(250))))
                }
                Section(loc("Schedule")) {
                    TextField(loc("Term (months)"), text: $term, prompt: Text(loc("e.g. %@", "48")))
                    DatePicker(loc("Start date"), selection: $startDate, displayedComponents: .date)
                    DatePicker(loc("Next payment"), selection: $nextPayment, displayedComponents: .date)
                }
            }
            .multilineTextAlignment(.trailing)
            .formStyle(.grouped).scrollContentBackground(.hidden)
            if let error { Text(error).font(.footnote).foregroundStyle(AppTheme.negative) }
            else if !name.isEmpty && parsed == nil {
                Text(loc("Enter the principal, monthly payment and term to continue. The balance cannot exceed the principal."))
                    .font(.footnote).foregroundStyle(AppTheme.textSecondary).padding(.horizontal, 20)
            }
            SheetFooter(confirmTitle: loc("Save loan"), isDisabled: name.trimmingCharacters(in: .whitespaces).isEmpty || parsed == nil, onCancel: { dismiss() }, onConfirm: save)
        }
        .sheetFrame(width: 520, height: 680)
        .sheetActionsTouchBar(confirmTitle: loc("Save loan"), isDisabled: name.trimmingCharacters(in: .whitespaces).isEmpty || parsed == nil, onCancel: { dismiss() }, onConfirm: save)
        .background(AppTheme.background)
    }

    private func save() {
        guard let values = parsed else { return }
        if LoanAnalytics.estimatedMonthsRemaining(balance: values.balance, annualPercent: values.rate, payment: values.payment) == nil, values.balance > 0 {
            error = loc("The monthly payment does not cover the interest, so this loan would never be repaid.")
            return
        }
        context.insert(Loan(
            name: name.trimmingCharacters(in: .whitespaces), lender: lender.trimmingCharacters(in: .whitespaces),
            originalPrincipal: values.principal, currentBalance: values.balance, annualInterestRate: values.rate,
            monthlyPayment: values.payment, startDate: startDate, termMonths: values.term, nextPaymentDate: nextPayment
        ))
        if context.saveOrRollback("loans") { dismiss() }
    }
}
