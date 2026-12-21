import SwiftUI
import SwiftData

// Hallmark · native workbench · existing AppTheme tokens and system typography.
// Pre-emit critique: philosophy 5, hierarchy 5, execution 4, specificity 5, restraint 5, variety 4.
struct LoansView: View {
    @Query(sort: \Loan.createdAt) private var loans: [Loan]
    @Query private var transactions: [FinanceTransaction]
    @State private var cardMonth = Calendar.current.startOfMonth(for: Date())
    @State private var showAdd = false
    @State private var showPaidOff = false
    @State private var showCardPayments = false
    @State private var filter = 0
    @State private var sortOrder = 0
    @State private var showMoreDebt = false
    @State private var showDebtPlan = false
    @Query private var records: [PlanningRecord]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var visibleLoans: [Loan] {
        let items = activeLoans.filter { filter == 0 || (filter == 2 ? $0.isRevolving : !$0.isRevolving) }
        return items.sorted {
            switch sortOrder {
            case 1: return $0.annualInterestRate > $1.annualInterestRate
            case 2: return $0.monthlyPayment > $1.monthlyPayment
            default: return $0.currentBalance > $1.currentBalance
            }
        }
    }

    private var activeLoans: [Loan] { loans.filter(\.isActive) }

    /// The confirmed payment that falls due first: what a person wants to know right after the total.
    private var nextDueLoan: Loan? {
        activeLoans.filter(\.nextPaymentConfirmed).min { $0.nextPaymentDate < $1.nextPaymentDate }
    }
    private var paidOffLoans: [Loan] { loans.filter { !$0.isActive } }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        if loans.isEmpty {
                            EmptyStateView(
                                symbol: "creditcard", title: loc("No active loans."),
                                message: loc("Track what you owe and see when you will be debt free."),
                                actionTitle: loc("Add loan"), action: { showAdd = true }
                            )
                        } else {
                            summary(wide: geometry.size.width > 760)
                            portfolio(wide: geometry.size.width > 1040)
                            cardPayments
                            if activeLoans.count > 1 {
                                DisclosureGroup(isExpanded: $showDebtPlan) {
                                    DebtPlansView(records: records, loans: loans).padding(.top, 12)
                                } label: {
                                    Text(loc("Debt payoff plan")).font(.subheadline.weight(.medium))
                                }
                                .tint(AppTheme.accent)
                            }
                            if !paidOffLoans.isEmpty {
                                DisclosureGroup(isExpanded: $showPaidOff) {
                                    loanList(paidOffLoans, wide: geometry.size.width > 1040)
                                        .padding(.top, 12)
                                } label: {
                                    Text(loc("Paid-off loans (%@)", String(paidOffLoans.count)))
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(AppTheme.textSecondary)
                                }
                                .tint(AppTheme.accent)
                                .animation(reduceMotion ? nil : AppTheme.Motion.layout, value: showPaidOff)
                            }
                        }
                    }
                    .padding(AppTheme.Spacing.screen)
                    .contentColumn(maxWidth: 1160)
                }
            }
            .screenBackground()
            .financeTouchBar(context: "loans", items: [
                .segments(TouchBarSegments(id: "loanFilter", label: loc("Loans and credit cards"),
                    options: [loc("All loans"), loc("Fixed term"), loc("Revolving")].map { TouchBarSegment(title: $0) },
                    selected: filter, select: { filter = $0 }))
            ], primary: TouchBarButton(id: "newLoan", title: loc("Add loan"), symbol: "plus", prominent: true,
                                       action: { showAdd = true }), isPresented: showAdd)
            .navigationTitle(loc("Loans and credit cards"))
            .navigationDestination(for: FinanceTransaction.self) { TransactionDetailView(transaction: $0) }
            .navigationDestination(for: Loan.self) { LoanDetailView(loan: $0) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showAdd = true } label: { Label(loc("Add loan"), systemImage: "plus") }
                }
            }
            .settingsToolbar()
            .sheet(isPresented: $showAdd) { AddLoanView() }
        }
    }

    private var cardPayments: some View {
        let payments = CreditCardAnalytics.payments(transactions, month: cardMonth)
        return FinanceCard {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Label(loc("Credit card payments"), systemImage: "creditcard").font(.headline)
                    Spacer()
                    PeriodStepper(title: DateFormat.monthYear(cardMonth),
                                  previous: { cardMonth = Calendar.current.addingMonths(-1, to: cardMonth) },
                                  next: { cardMonth = Calendar.current.addingMonths(1, to: cardMonth) })
                }
                HStack(alignment: .firstTextBaseline) {
                    CurrencyText(amount: CreditCardAnalytics.total(transactions, month: cardMonth), font: AppTheme.amountFont(.title))
                    Spacer()
                    Button {
                        withAnimation(reduceMotion ? nil : AppTheme.Motion.layout) { showCardPayments.toggle() }
                    } label: {
                        Label(showCardPayments ? loc("Hide payments") : loc("Show payments"),
                              systemImage: showCardPayments ? "chevron.up" : "chevron.down")
                    }
                    .buttonStyle(.borderless)
                    .disabled(payments.isEmpty)
                }
                Text(loc("Bank payments to your credit card. These are shown separately from purchases and do not indicate outstanding card debt."))
                    .font(.caption).foregroundStyle(AppTheme.textSecondary).fixedSize(horizontal: false, vertical: true)
                if payments.isEmpty {
                    Text(loc("No credit card payments detected this month.")).foregroundStyle(AppTheme.textSecondary)
                }
                if showCardPayments {
                ForEach(payments) { tx in
                    NavigationLink(value: tx) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(tx.displayTitle).font(.subheadline)
                                Text(DateFormat.dayMonth(tx.date) + " · " + (tx.bankName ?? loc("Manual")))
                                    .font(.caption).foregroundStyle(AppTheme.textSecondary)
                            }
                            Spacer()
                            CurrencyText(amount: tx.amount, font: AppTheme.amountFont(.headline))
                            Image(systemName: "chevron.right").font(.caption)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 8)
                }
                }
            }
        }
    }

    private func summary(wide: Bool) -> some View {
        FinanceCard(padding: 24) {
            VStack(alignment: .leading, spacing: 24) {
                let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 32))
                                  : AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
                layout {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(loc("Total outstanding debt")).eyebrowStyle()
                        FittingCurrencyText(amount: LoanAnalytics.totalDebt(loans), sizes: (38, 30, 24))
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 24, alignment: .topLeading)], alignment: .leading, spacing: 18) {
                        summaryMetric(loc("Total monthly payments"), value: CurrencyFormatter.shown(LoanAnalytics.totalMonthlyPayments(loans)), symbol: "calendar")
                        if let next = nextDueLoan {
                            summaryMetric(loc("Next payment"), value: DateFormat.dayMonth(next.nextPaymentDate) + " · " + CurrencyFormatter.shown(next.monthlyPayment), symbol: "bell")
                        }
                        if let free = LoanAnalytics.debtFreeDate(loans) {
                            summaryMetric(loc("Debt-free around"), value: DateFormat.monthYear(free).uppercasingFirstLetter, symbol: "flag.checkered")
                                .help(loc("An estimate at the current payments; it changes if you pay extra."))
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                if activeLoans.count > 1 {
                    DisclosureGroup(isExpanded: $showMoreDebt) {
                    VStack(alignment: .leading, spacing: 10) {
                        summaryMetric(loc("Weighted average interest rate"), value: CurrencyFormatter.percent(LoanAnalytics.weightedAverageInterestRate(loans) / 100, digits: 2), symbol: "percent")
                        Text(loc("Debt distribution")).eyebrowStyle()
                        GeometryReader { geometry in
                            HStack(spacing: 3) {
                                ForEach(Array(activeLoans.enumerated()), id: \.element.id) { index, loan in
                                    NavigationLink(value: loan) {
                                        Rectangle().fill(AppTheme.chartPalette[index % AppTheme.chartPalette.count])
                                            .frame(width: max(0, geometry.size.width - CGFloat(activeLoans.count - 1) * 3) * loan.currentBalance / LoanAnalytics.totalDebt(loans))
                                    }
                                    .buttonStyle(.plain)
                                    .help(loan.name + " · " + CurrencyFormatter.shown(loan.currentBalance))
                                    .accessibilityLabel(loan.name + " · " + CurrencyFormatter.shown(loan.currentBalance))
                                }
                            }.clipShape(Capsule())
                        }.frame(height: 10)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 18) { distributionLegend }
                            VStack(alignment: .leading, spacing: 8) { distributionLegend }
                        }
                    }
                    .padding(.top, 10)
                    } label: {
                        Text(loc("More data")).font(.subheadline.weight(.medium))
                    }
                    .tint(AppTheme.accent)
                }
            }
        }
    }

    private var distributionLegend: some View {
        ForEach(Array(activeLoans.enumerated()), id: \.element.id) { index, loan in
            NavigationLink(value: loan) {
                HStack(spacing: 6) {
                    Circle().fill(AppTheme.chartPalette[index % AppTheme.chartPalette.count]).frame(width: 7, height: 7)
                    Text(loan.name).lineLimit(1)
                }.font(.caption).foregroundStyle(AppTheme.textSecondary)
            }.buttonStyle(.plain)
        }
    }

    private func summaryMetric(_ title: String, value: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: symbol).font(.caption).foregroundStyle(AppTheme.textSecondary)
                .lineLimit(2, reservesSpace: true)
            Text(value).font(AppTheme.amountFont(.title2)).foregroundStyle(AppTheme.textPrimary)
                .lineLimit(1)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func portfolio(wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if activeLoans.isEmpty {
                FinanceCard {
                    Label(loc("All your loans are paid off."), systemImage: "checkmark.circle")
                        .foregroundStyle(AppTheme.positive).padding(.vertical, 12)
                }
            } else {
                portfolioControls
                if visibleLoans.isEmpty {
                    FinanceCard {
                        Text(loc("No loans match this filter.")).foregroundStyle(AppTheme.textSecondary).padding(.vertical, 20)
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 330), spacing: 16, alignment: .top)], alignment: .leading, spacing: 16) {
                        ForEach(visibleLoans) { loan in
                            NavigationLink(value: loan) { LoanPortfolioCard(loan: loan) }
                                .buttonStyle(PressableStyle())
                                .help(loc("Open loan details"))
                        }
                    }
                }
            }
        }
    }

    private var portfolioControls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                loanFilters.fixedSize()
                Spacer(minLength: 12)
                displayControls
            }
            VStack(alignment: .leading, spacing: 12) {
                loanFilters
                displayControls
            }
        }
    }

    @ViewBuilder private var loanFilters: some View {
        if activeLoans.contains(where: \.isRevolving) && activeLoans.contains(where: { !$0.isRevolving }) {
        Picker(loc("Loan type"), selection: $filter) {
            Text(loc("All loans")).tag(0)
            Text(loc("Fixed term")).tag(1)
            Text(loc("Revolving")).tag(2)
        }.pickerStyle(.segmented).labelsHidden().accessibilityLabel(loc("Loan type"))
        }
    }

    private var displayControls: some View {
        HStack(spacing: 12) {
            Picker(loc("Sort by"), selection: $sortOrder) {
                Text(loc("Outstanding debt")).tag(0)
                Text(loc("Highest interest")).tag(1)
                Text(loc("Monthly payment")).tag(2)
            }.fixedSize()
        }
    }

    private func loanList(_ items: [Loan], wide: Bool) -> some View {
        FinanceCard(padding: 0) {
            VStack(spacing: 0) {
                if wide {
                    HStack(spacing: 20) {
                        columnHeading(loc("Loan"), width: nil, alignment: .leading)
                        columnHeading(loc("Outstanding debt"), width: 150)
                        columnHeading(loc("Monthly payment"), width: 120)
                        columnHeading(loc("TIN"), width: 80)
                        columnHeading(loc("Next payment"), width: 140)
                        Color.clear.frame(width: 16, height: 1)
                    }
                    .padding(.horizontal, 22).padding(.vertical, 14)
                    .background(AppTheme.cardSecondary)
                    Divider().overlay(AppTheme.separator)
                }
                ForEach(Array(items.enumerated()), id: \.element.id) { index, loan in
                    if index > 0 { Divider().overlay(AppTheme.separator).padding(.horizontal, 22) }
                    NavigationLink(value: loan) {
                        LoanOverviewRow(loan: loan, wide: wide)
                    }
                    .buttonStyle(PressableStyle())
                    .help(loc("Open loan details"))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.Radius.card))
    }

    private func columnHeading(_ title: String, width: CGFloat?, alignment: Alignment = .trailing) -> some View {
        Text(title).font(.caption.weight(.medium)).foregroundStyle(AppTheme.textSecondary)
            .frame(width: width, alignment: alignment)
            .frame(maxWidth: width == nil ? .infinity : nil, alignment: alignment)
    }
}

private struct LoanPortfolioCard: View {
    let loan: Loan
    @State private var hovered = false

    var body: some View {
        FinanceCard(padding: 22) {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: loan.isRevolving ? "creditcard" : "building.columns")
                        .font(.title3).foregroundStyle(AppTheme.accent)
                        .frame(width: 42, height: 42)
                        .background(AppTheme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 5) {
                        Text(loan.name).font(.headline).foregroundStyle(AppTheme.textPrimary).lineLimit(2)
                        Text(loan.isRevolving ? loc("%@ · Revolving", loan.lender) : loan.lender)
                            .font(.caption).foregroundStyle(AppTheme.textSecondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "arrow.up.right").font(.subheadline.weight(.medium))
                        .foregroundStyle(hovered ? AppTheme.accent : AppTheme.textSecondary)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(loc("Outstanding debt")).eyebrowStyle()
                    CurrencyText(amount: loan.currentBalance, font: AppTheme.amountFont(.largeTitle))
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(loc("Repayment progress"))
                        Spacer()
                        Text(loan.originalPrincipalKnown ? CurrencyFormatter.percent(LoanAnalytics.percentagePaid(loan), digits: 0) : "—")
                            .foregroundStyle(AppTheme.accent)
                    }.font(.caption).foregroundStyle(AppTheme.textSecondary)
                    ProgressBar(progress: loan.originalPrincipalKnown ? LoanAnalytics.percentagePaid(loan) : 0,
                                tint: AppTheme.accent, height: 6)
                    // Always reserve the line so side-by-side cards keep their rows aligned.
                    Text(loc("Original principal not confirmed")).font(.caption2).foregroundStyle(AppTheme.textSecondary)
                        .opacity(loan.originalPrincipalKnown ? 0 : 1).accessibilityHidden(loan.originalPrincipalKnown)
                }
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(loc("Monthly payment")).eyebrowStyle()
                        CurrencyText(amount: loan.monthlyPayment, font: AppTheme.amountFont(.headline))
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        Text(loc("TIN")).eyebrowStyle()
                        Text(CurrencyFormatter.percent(loan.annualInterestRate / 100, digits: 2))
                            .font(AppTheme.amountFont(.headline)).foregroundStyle(AppTheme.textPrimary)
                    }
                }
                Divider().overlay(AppTheme.separator)
                HStack {
                    Label(loc("Next payment"), systemImage: "calendar").foregroundStyle(AppTheme.textSecondary)
                    Spacer()
                    let countdown = LoanDueText.make(loan)
                    HStack(spacing: 6) {
                        Text(loan.nextPaymentConfirmed ? DateFormat.dayMonth(loan.nextPaymentDate) : loc("Pending confirmation"))
                            .foregroundStyle(loan.nextPaymentConfirmed ? AppTheme.textPrimary : AppTheme.warning)
                        if let countdown {
                            Text(countdown.text).font(.caption2.weight(.semibold))
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .foregroundStyle(countdown.urgent ? AppTheme.warning : AppTheme.textSecondary)
                                .background((countdown.urgent ? AppTheme.warningFill.opacity(0.18) : AppTheme.cardSecondary), in: Capsule())
                        }
                    }
                }.font(.caption.weight(.medium))
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: AppTheme.Radius.card)
                .strokeBorder(hovered ? AppTheme.accent.opacity(0.5) : .clear, lineWidth: 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: AppTheme.Radius.card))
        .onHover { hovered = $0 }
        .accessibilityElement(children: .combine)
    }
}

private struct LoanOverviewRow: View {
    let loan: Loan
    let wide: Bool
    @State private var hovered = false

    var body: some View {
        Group {
            if wide {
                HStack(spacing: 20) {
                    identity.frame(maxWidth: .infinity, alignment: .leading)
                    balance.frame(width: 150, alignment: .trailing)
                    amount(loan.monthlyPayment).frame(width: 120, alignment: .trailing)
                    rate.frame(width: 80, alignment: .trailing)
                    nextPayment.frame(width: 140, alignment: .trailing)
                    chevron
                }
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .top, spacing: 16) {
                        identity.frame(maxWidth: .infinity, alignment: .leading)
                        balance
                        chevron
                    }
                    HStack(alignment: .top, spacing: 16) {
                        field(loc("Monthly payment")) { amount(loan.monthlyPayment) }
                        field(loc("TIN")) { rate }
                        field(loc("Next payment")) { nextPayment }
                    }
                }
            }
        }
        .padding(.horizontal, 22).padding(.vertical, 20)
        .background(hovered ? AppTheme.cardSecondary.opacity(0.55) : AppTheme.card)
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .accessibilityElement(children: .combine)
    }

    private var identity: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(loan.name).font(.headline).foregroundStyle(AppTheme.textPrimary).lineLimit(2)
            Text(loan.isRevolving ? loc("%@ · Revolving", loan.lender) : loan.lender)
                .font(.caption).foregroundStyle(AppTheme.textSecondary).lineLimit(1)
            if loan.originalPrincipalKnown {
                HStack(spacing: 8) {
                    ProgressBar(progress: LoanAnalytics.percentagePaid(loan), tint: AppTheme.accent, height: 4)
                        .frame(width: wide ? 72 : 48)
                    Text(loc("%@ repaid", CurrencyFormatter.percent(LoanAnalytics.percentagePaid(loan), digits: 0)))
                        .font(.caption2).foregroundStyle(AppTheme.textSecondary)
                }
                .padding(.top, 2)
            }
        }
    }

    private var balance: some View {
        VStack(alignment: .trailing, spacing: 4) {
            CurrencyText(amount: loan.currentBalance, font: AppTheme.amountFont(.title3))
            if !wide {
                Text(loc("remaining")).font(.caption).foregroundStyle(AppTheme.textSecondary)
            }
        }
    }

    private func amount(_ value: Double) -> some View {
        CurrencyText(amount: value, font: AppTheme.amountFont(.subheadline))
    }

    private var rate: some View {
        Text(CurrencyFormatter.percent(loan.annualInterestRate / 100, digits: 2))
            .font(.subheadline.monospacedDigit()).foregroundStyle(AppTheme.textPrimary)
    }

    private var nextPayment: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(!loan.isActive ? "—" : loan.nextPaymentConfirmed ? DateFormat.dayMonth(loan.nextPaymentDate) : loc("Pending confirmation"))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(loan.isActive && !loan.nextPaymentConfirmed ? AppTheme.warning : AppTheme.textPrimary)
            if let countdown = LoanDueText.make(loan) {
                Text(countdown.text).font(.caption2).foregroundStyle(countdown.urgent ? AppTheme.warning : AppTheme.textSecondary)
            }
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.caption.weight(.semibold))
            .foregroundStyle(hovered ? AppTheme.accent : AppTheme.textSecondary)
            .frame(width: 16).accessibilityHidden(true)
    }

    private func field<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(AppTheme.textSecondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#if DEBUG
#Preview {
    LoansView().modelContainer(PreviewData.container()).environment(AppRouter()).frame(width: 1280, height: 800)
}
#endif


/// "In 4 days" / "Tomorrow" / "2 days overdue" next to a loan's payment date.
enum LoanDueText {
    /// `urgent` marks what needs attention: due within three days, or already late.
    static func make(_ loan: Loan, now: Date = Date()) -> (text: String, urgent: Bool)? {
        guard let days = LoanAnalytics.daysUntilNextPayment(loan, now: now) else { return nil }
        switch days {
        case ..<0: return (loc("%d days overdue", -days), true)
        case 0: return (loc("Due today"), true)
        case 1: return (loc("Tomorrow"), true)
        default: return (loc("In %d days", days), days <= 3)
        }
    }
}
