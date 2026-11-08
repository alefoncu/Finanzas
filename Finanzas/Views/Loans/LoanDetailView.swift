import SwiftUI
import SwiftData
import Charts

enum PaymentSheet: Identifiable { case regular, extra; var id: Self { self } }

struct LoanDetailView: View {
    let loan: Loan
    @Query private var allPayments: [LoanPayment]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var paymentSheet: PaymentSheet?
    @State private var extraMonthly = 50.0
    @State private var confirmDelete = false

    private var payments: [LoanPayment] {
        allPayments.filter { $0.loanID == loan.id }.sorted { $0.date > $1.date }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: AppTheme.Spacing.section) {
                overview
                if loan.nextPaymentConfirmed { chart }
                if loan.isActive { simulation }
                history
                Button(role: .destructive) { confirmDelete = true } label: { Label(loc("Delete loan"), systemImage: "trash") }
                    .buttonStyle(SecondaryButtonStyle())
            }
            .padding(AppTheme.Spacing.screen)
            .contentColumn(maxWidth: 860)
        }
        .screenBackground()
        .financeTouchBar(context: "loanDetail", items: [
            .button(TouchBarButton(id: "back", title: "", symbol: "chevron.backward", label: loc("Back"), action: { dismiss() })),
            .button(TouchBarButton(id: "extraPayment", title: loc("Extra repayment"), symbol: "plus.circle",
                                  enabled: loan.isActive, action: { paymentSheet = .extra }))
        ], primary: TouchBarButton(id: "payment", title: loc("Register payment"), symbol: "checkmark.circle",
                                   enabled: loan.isActive, prominent: true, action: { paymentSheet = .regular }),
                         isPresented: paymentSheet != nil || confirmDelete)
        .navigationTitle(loan.name)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button(loc("Register payment")) { paymentSheet = .regular }.disabled(!loan.isActive)
                Button(loc("Extra repayment")) { paymentSheet = .extra }.disabled(!loan.isActive)
            }
        }
        .sheet(item: $paymentSheet) { AddLoanPaymentView(loan: loan, isExtra: $0 == .extra) }
        .confirmationDialog(loc("Delete this loan and its payment history?"), isPresented: $confirmDelete) {
            Button(loc("Delete"), role: .destructive) {
                payments.forEach(context.delete)
                context.delete(loan)
                if context.saveOrRollback("loans") { dismiss() }
            }
        }
    }

    private var overview: some View {
        FinanceCard {
            VStack(spacing: 12) {
                if loan.originalPrincipalKnown {
                stat(loc("Original principal"), CurrencyFormatter.string(loan.originalPrincipal))
                stat(loc("Paid principal"), CurrencyFormatter.string(LoanAnalytics.principalPaid(loan)))
                }
                stat(loc("Outstanding principal"), CurrencyFormatter.string(loan.currentBalance), bold: true)
                Divider().overlay(AppTheme.separator)
                stat(loc("Interest rate"), CurrencyFormatter.percent(loan.annualInterestRate / 100, digits: 2))
                stat(loc("Monthly payment"), CurrencyFormatter.string(loan.monthlyPayment))
                let schedule = LoanAnalytics.amortizationSchedule(balance: loan.currentBalance, annualPercent: loan.annualInterestRate, payment: loan.monthlyPayment, firstPayment: loan.nextPaymentDate)
                if let last = schedule.last, last.balance <= 0.005 {
                    stat(loc("Estimated remaining interest"), CurrencyFormatter.string(schedule.reduce(0) { $0 + $1.interest }))
                    stat(loc("Estimated remaining payments"), String(schedule.count))
                }
                stat(loc("Start date"), loan.startDateConfirmed ? DateFormat.full(loan.startDate) : loc("Pending confirmation"))
                if let maturity = loan.contractualMaturity { stat(loc("Contractual maturity"), DateFormat.full(maturity)) }
                if let apr = loan.annualPercentageRate { stat(loc("Annual percentage rate (APR)"), CurrencyFormatter.percent(apr / 100, digits: 4)) }
                if let review = loan.nextInterestReview { stat(loc("Next interest review"), DateFormat.full(review)) }
                if !loan.notes.isEmpty { Text(loan.notes).font(.caption).foregroundStyle(AppTheme.textSecondary) }
                stat(loc("Interest paid so far"), CurrencyFormatter.string(LoanAnalytics.totalInterestPaid(payments)))
                if loan.nextPaymentConfirmed, let payoff = LoanAnalytics.estimatedPayoffDate(loan) { stat(loc("Estimated payoff"), DateFormat.monthYear(payoff)) }
            }
        }
    }

    private var chart: some View {
        let history = LoanAnalytics.balanceHistory(loan, payments: payments.reversed())
        let schedule = LoanAnalytics.amortizationSchedule(balance: loan.currentBalance, annualPercent: loan.annualInterestRate, payment: loan.monthlyPayment, firstPayment: loan.nextPaymentDate)
        return FinanceCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(loc("Debt reduction")).eyebrowStyle()
                Chart {
                    ForEach(Array(history.enumerated()), id: \.offset) { _, point in
                        LineMark(x: .value(loc("Date"), point.date), y: .value(loc("Balance"), point.balance), series: .value("s", "actual"))
                            .foregroundStyle(AppTheme.accent)
                        AreaMark(x: .value(loc("Date"), point.date), y: .value(loc("Balance"), point.balance))
                            .foregroundStyle(LinearGradient(colors: [AppTheme.accent.opacity(0.25), .clear], startPoint: .top, endPoint: .bottom))
                    }
                    LineMark(x: .value(loc("Date"), Date()), y: .value(loc("Balance"), loan.currentBalance), series: .value("s", "projection"))
                        .foregroundStyle(AppTheme.textSecondary)
                    ForEach(schedule) { row in
                        LineMark(x: .value(loc("Date"), row.date), y: .value(loc("Balance"), row.balance), series: .value("s", "projection"))
                            .foregroundStyle(AppTheme.textSecondary)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    }
                }
                .frame(height: 200)
                .chartYAxis { AxisMarks { value in AxisGridLine().foregroundStyle(AppTheme.separator); AxisValueLabel { if let amount = value.as(Double.self) { Text(CurrencyFormatter.compact(amount)) } }.foregroundStyle(AppTheme.textSecondary) } }
                Text(loc("Dashed line: projection at the current monthly payment."))
                    .font(.caption).foregroundStyle(AppTheme.textSecondary)
            }
        }
    }

    private var simulation: some View {
        let result = LoanAnalytics.simulateExtraMonthly(loan, extraMonthly: extraMonthly)
        return FinanceCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(loc("What-if simulation")).eyebrowStyle()
                Stepper(value: $extraMonthly, in: 10...2000, step: 10) {
                    Text(loc("Extra each month: %@", CurrencyFormatter.string(extraMonthly)))
                }
                if let result {
                    stat(loc("Months saved"), "\(result.monthsSaved)")
                    stat(loc("Interest saved"), CurrencyFormatter.string(result.interestSaved))
                }
                Text(loc("Estimate assumes no new purchases or fees and an unchanged rate and payment."))
                    .font(.caption).foregroundStyle(AppTheme.textSecondary)
                Text(loc("A mathematical simulation, not financial advice."))
                    .font(.caption).foregroundStyle(AppTheme.textSecondary)
            }
        }
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: loc("Payment history"))
            FinanceCard(padding: 8) {
                if payments.isEmpty {
                    Text(loc("No payments registered yet.")).font(.subheadline).foregroundStyle(AppTheme.textSecondary).padding()
                }
                ForEach(payments) { payment in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(payment.isExtraPayment ? loc("Extra repayment") : loc("Regular payment")).font(.subheadline.weight(.medium))
                            Text(DateFormat.full(payment.date)).font(.caption).foregroundStyle(AppTheme.textSecondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(CurrencyFormatter.string(payment.amount)).font(.subheadline.monospacedDigit())
                            Text(loc("Interest %@", CurrencyFormatter.string(payment.interestAmount))).font(.caption).foregroundStyle(AppTheme.textSecondary)
                        }
                    }
                    .padding(10)
                }
            }
        }
    }

    private func stat(_ title: String, _ value: String, bold: Bool = false) -> some View {
        HStack {
            Text(title).foregroundStyle(AppTheme.textSecondary)
            Spacer()
            Text(value).fontWeight(bold ? .semibold : .regular).monospacedDigit().foregroundStyle(AppTheme.textPrimary)
        }
        .font(.subheadline)
    }
}

