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
    @State private var showContract = false
    @State private var showSimulation = false
    @State private var showAllPayments = false

    private var payments: [LoanPayment] {
        allPayments.filter { $0.loanID == loan.id }.sorted { $0.date > $1.date }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: AppTheme.Spacing.section) {
                overview
                if loan.nextPaymentConfirmed { chart }
                history
                if loan.isActive {
                    DisclosureGroup(isExpanded: $showSimulation) { simulation.padding(.top, 10) } label: {
                        Text(loc("What if I pay more?")).font(.subheadline.weight(.medium))
                    }.tint(AppTheme.accent)
                }
                DisclosureGroup(isExpanded: $showContract) { contractDetails.padding(.top, 10) } label: {
                    Text(loc("Contract details")).font(.subheadline.weight(.medium))
                }.tint(AppTheme.accent)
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
                Menu {
                    Button(loc("Delete loan"), role: .destructive) { confirmDelete = true }
                } label: { Label(loc("More"), systemImage: "ellipsis.circle") }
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

    /// What a person asks first: how much is left, what it costs each month and when it ends.
    private var overview: some View {
        let paidFraction = loan.originalPrincipalKnown && loan.originalPrincipal > 0
            ? min(max(LoanAnalytics.principalPaid(loan) / loan.originalPrincipal, 0), 1) : nil
        return FinanceCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(loc("Outstanding principal")).eyebrowStyle()
                FittingCurrencyText(amount: loan.currentBalance, sizes: (44, 36, 28))
                HStack(spacing: 16) {
                    Text(loc("%@ per month", CurrencyFormatter.shown(loan.monthlyPayment)))
                    if loan.nextPaymentConfirmed, let payoff = LoanAnalytics.estimatedPayoffDate(loan) {
                        Text(loc("Ends %@", DateFormat.monthYear(payoff)))
                    }
                }
                .font(.subheadline.weight(.medium)).foregroundStyle(AppTheme.textSecondary)
                if let paidFraction {
                    ProgressBar(progress: paidFraction)
                    Text(loc("%@ paid", CurrencyFormatter.percent(paidFraction, digits: 0)))
                        .font(.caption).foregroundStyle(AppTheme.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var contractDetails: some View {
        FinanceCard {
            VStack(spacing: 12) {
                if loan.originalPrincipalKnown {
                    stat(loc("Original principal"), CurrencyFormatter.shown(loan.originalPrincipal))
                    stat(loc("Paid principal"), CurrencyFormatter.shown(LoanAnalytics.principalPaid(loan)))
                }
                stat(loc("Interest rate"), CurrencyFormatter.percent(loan.annualInterestRate / 100, digits: 2))
                let schedule = LoanAnalytics.amortizationSchedule(balance: loan.currentBalance, annualPercent: loan.annualInterestRate, payment: loan.monthlyPayment, firstPayment: loan.nextPaymentDate)
                if let last = schedule.last, last.balance <= 0.005 {
                    stat(loc("Estimated remaining interest"), CurrencyFormatter.shown(schedule.reduce(0) { $0 + $1.interest }))
                }
                stat(loc("Interest paid so far"), CurrencyFormatter.shown(LoanAnalytics.totalInterestPaid(payments)))
                stat(loc("Start date"), loan.startDateConfirmed ? DateFormat.full(loan.startDate) : loc("Pending confirmation"))
                if let maturity = loan.contractualMaturity { stat(loc("Contractual maturity"), DateFormat.full(maturity)) }
                if let apr = loan.annualPercentageRate { stat(loc("Annual percentage rate (APR)"), CurrencyFormatter.percent(apr / 100, digits: 4)) }
                if let review = loan.nextInterestReview { stat(loc("Next interest review"), DateFormat.full(review)) }
                if !loan.notes.isEmpty { Text(loan.notes).font(.caption).foregroundStyle(AppTheme.textSecondary) }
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
                    // Today closes the recorded line and opens the projected one, so they meet.
                    LineMark(x: .value(loc("Date"), Date()), y: .value(loc("Balance"), loan.currentBalance), series: .value("s", "actual"))
                        .foregroundStyle(AppTheme.accent)
                    LineMark(x: .value(loc("Date"), Date()), y: .value(loc("Balance"), loan.currentBalance), series: .value("s", "projection"))
                        .foregroundStyle(AppTheme.textSecondary)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    ForEach(schedule) { row in
                        LineMark(x: .value(loc("Date"), row.date), y: .value(loc("Balance"), row.balance), series: .value("s", "projection"))
                            .foregroundStyle(AppTheme.textSecondary)
                            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    }
                }
                .frame(height: 140)
                .chartYAxis { AxisMarks { value in AxisGridLine().foregroundStyle(AppTheme.separator); AxisValueLabel { if let amount = value.as(Double.self) { Text(CurrencyFormatter.shownCompact(amount)) } }.foregroundStyle(AppTheme.textSecondary) } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(loc("Debt reduction"))
                .accessibilityValue(loc("Current balance: %@", CurrencyFormatter.shown(loan.currentBalance)))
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
                    Text(loc("Extra each month: %@", CurrencyFormatter.shown(extraMonthly)))
                }
                if let result {
                    stat(loc("Months saved"), "\(result.monthsSaved)")
                    stat(loc("Interest saved"), CurrencyFormatter.shown(result.interestSaved))
                }
                Text(loc("Estimate assumes no new purchases or fees and an unchanged rate and payment."))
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
                ForEach(showAllPayments ? payments : Array(payments.prefix(5))) { payment in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(payment.isExtraPayment ? loc("Extra repayment") : loc("Regular payment")).font(.subheadline.weight(.medium))
                            Text(DateFormat.full(payment.date)).font(.caption).foregroundStyle(AppTheme.textSecondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(CurrencyFormatter.shown(payment.amount)).font(.subheadline.monospacedDigit())
                            Text(loc("Interest %@", CurrencyFormatter.shown(payment.interestAmount))).font(.caption).foregroundStyle(AppTheme.textSecondary)
                        }
                    }
                    .padding(10)
                }
                if payments.count > 5 {
                    Button(showAllPayments ? loc("Show fewer") : loc("Show all %d", payments.count)) { showAllPayments.toggle() }
                        .buttonStyle(.borderless).padding(10)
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

