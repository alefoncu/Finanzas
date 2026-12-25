import SwiftUI
import SwiftData

/// Subscriptions and other monthly payments: what is confirmed, what is coming up and what the app suspects.
struct RecurringView: View {
    @Query(sort: \RecurringPayment.name) private var confirmed: [RecurringPayment]
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]
    @Environment(\.modelContext) private var context

    @State private var editing: RecurringPayment?
    @State private var showAdd = false
    @State private var reviewing: RecurringCandidate?
    @State private var pendingDelete: RecurringPayment?
    @State private var detected: [RecurringCandidate] = []
    @State private var schedule: [UpcomingCharge] = []
    @State private var forecast: [RecurringForecastCharge] = []
    @State private var amountReviews: [RecurringAmountReview] = []
    @State private var search = ""
    @State private var subscriptionsOnly = false
    /// Suggestions the user discarded (merchant keys), kept locally so they do not come back.
    @AppStorage("dismissedRecurringSuggestions") private var dismissedRaw = ""
    private var dismissedKeys: Set<String> { Set(dismissedRaw.split(separator: "\n").map(String.init)) }

    @State private var refreshDay = Calendar.current.startOfDay(for: Date())

    var body: some View {
        NavigationStack {
            PageScroll {
                if confirmed.isEmpty && detected.isEmpty {
                    EmptyStateView(
                        symbol: "repeat.circle", title: loc("No recurring payments yet."),
                        message: loc("Plan rent, car insurance, bills and subscriptions with their payment frequency and due dates."),
                        actionTitle: loc("Add recurring payment"), action: { showAdd = true }
                    )
                } else {
                    summary
                    if !unresolved.isEmpty || !amountReviews.isEmpty { reviewSection }
                    if !confirmed.isEmpty {
                        AdaptiveColumns(sideMin: 260, sideMax: 320, spacing: AppTheme.Spacing.section, primaryMin: 440) {
                            confirmedSection
                        } secondary: {
                            distributionSection
                        }
                    }
                    if !detected.isEmpty { detectedSection }
                }
            }
            .financeTouchBar(context: "recurring", items: [
                .segments(TouchBarSegments(id: "recurringFilter", label: loc("Fixed expenses"),
                    options: [loc("All"), loc("Subscriptions")].map { TouchBarSegment(title: $0) },
                    selected: subscriptionsOnly ? 1 : 0, select: { subscriptionsOnly = $0 == 1 }))
            ], primary: TouchBarButton(id: "newRecurring", title: loc("Add"), symbol: "plus",
                                       label: loc("Add recurring payment"), prominent: true, action: { showAdd = true }),
                             isPresented: showAdd || reviewing != nil || editing != nil || pendingDelete != nil)
            .navigationTitle(loc("Fixed expenses"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showAdd = true } label: { Label(loc("Add recurring payment"), systemImage: "plus") }
                }
            }
            .refreshOnFinanceSave(id: [dismissedRaw.hashValue, refreshDay.hashValue]) { refresh() }
            .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in refreshDay = Calendar.current.startOfDay(for: Date()) }
            .sheet(isPresented: $showAdd) { RecurringEditorView(payment: nil) }
            .sheet(item: $reviewing) { RecurringEditorView(payment: nil, candidate: $0) }
            .sheet(item: $editing) { RecurringEditorView(payment: $0) }
            .confirmationDialog(loc("Delete this recurring payment?"), isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
                Button(loc("Delete"), role: .destructive) {
                    if let payment = pendingDelete { context.delete(payment); context.saveOrRollback("recurring") }
                    pendingDelete = nil
                }
            } message: { Text(loc("Past movements are not affected.")) }
        }
    }

    private var unresolved: [UpcomingCharge] { schedule.filter(\.isOverdue) }
    private func nextDate(_ payment: RecurringPayment) -> Date {
        schedule.first { $0.payment.id == payment.id }?.date ?? .distantFuture
    }

    /// One list, soonest charge first, so it doubles as the payment agenda.
    private var filteredPayments: [RecurringPayment] {
        confirmed.filter {
            (!subscriptionsOnly || $0.category == .subscriptions) &&
            (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.category.displayName.localizedCaseInsensitiveContains(search))
        }.sorted { (nextDate($0), $0.name) < (nextDate($1), $1.name) }
    }

    private var summary: some View {
        FinanceCard(padding: 24) {
            AdaptiveColumns(sideMin: 220, sideMax: 300, spacing: 32, primaryMin: 300) {
                HeroAmount(label: loc("Your monthly commitment"), amount: RecurringAnalytics.monthlyTotal(confirmed)) {
                    Text((loc("Monthly equivalent · %d confirmed payments", confirmed.count) + " · "
                          + loc("%@ per year", CurrencyFormatter.shown(RecurringAnalytics.annualTotal(confirmed)))).keepingSeparators)
                        .font(.callout).foregroundStyle(AppTheme.textSecondary)
                }
            } secondary: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(loc("Next 30 days")).eyebrowStyle()
                    CurrencyText(amount: forecast.reduce(0) { $0 + $1.payment.amount }, font: AppTheme.amountFont(.title))
                    Text(loc("%d charges expected", forecast.count)).font(.callout).foregroundStyle(AppTheme.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var reviewSection: some View {
        Panel(title: loc("Needs a look")) {
            VStack(alignment: .leading, spacing: 0) {
                if !unresolved.isEmpty {
                    Text(loc("A missing charge may mean the statement is incomplete. Review before changing the plan."))
                        .font(.callout).foregroundStyle(AppTheme.textSecondary).padding(.bottom, 4)
                }
                ForEach(unresolved) { charge in
                    Button { editing = charge.payment } label: {
                        AmountRow(title: charge.payment.name,
                                  detail: loc("Expected on %@", DateFormat.dayMonth(charge.date)),
                                  amount: CurrencyFormatter.shown(charge.payment.amount)) {
                            Image(systemName: "questionmark.circle.fill").foregroundStyle(AppTheme.warning).frame(width: 20)
                        }
                    }
                    .buttonStyle(.plain).hoverHighlight()
                }
                ForEach(amountReviews) { review in
                    Button { editing = review.payment } label: {
                        AmountRow(title: review.payment.name,
                                  detail: loc("Saved %@ · observed %@ on %@", CurrencyFormatter.shown(review.payment.amount), CurrencyFormatter.shown(review.observedAmount), DateFormat.dayMonth(review.observedDate)),
                                  amount: CurrencyFormatter.shown(review.observedAmount)) {
                            Image(systemName: "arrow.up.arrow.down.circle.fill").foregroundStyle(AppTheme.warning).frame(width: 20)
                        }
                    }
                    .buttonStyle(.plain).hoverHighlight()
                }
            }
        }
    }

    private var distributionSection: some View {
        let categories = Dictionary(grouping: confirmed, by: \.category).map { category, payments in
            (category: category, amount: RecurringAnalytics.monthlyTotal(payments))
        }.sorted { $0.amount > $1.amount }
        let total = RecurringAnalytics.monthlyTotal(confirmed)
        return Panel(title: loc("Where it goes")) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(categories, id: \.category) { item in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(item.category.displayName)
                            Spacer()
                            Text(CurrencyFormatter.shown(item.amount)).monospacedDigit()
                        }.font(.callout)
                        ProgressBar(progress: total > 0 ? item.amount / total : 0, tint: item.category.color, height: 6)
                    }
                }
            }
        }
    }

    private var confirmedSection: some View {
        Panel(title: loc("Your recurring payments")) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    TextField(loc("Search payments"), text: $search).textFieldStyle(.roundedBorder)
                    Picker(loc("Show"), selection: $subscriptionsOnly) {
                        Text(loc("All payments")).tag(false)
                        Text(loc("Subscriptions only")).tag(true)
                    }.pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                VStack(spacing: 0) {
                    if filteredPayments.isEmpty {
                        Text(loc("No payments match your filters.")).font(.callout).foregroundStyle(AppTheme.textSecondary).padding(.vertical, 12)
                    }
                    ForEach(filteredPayments) { payment in
                        Button { editing = payment } label: {
                            AmountRow(title: payment.name, detail: detail(payment),
                                      amount: CurrencyFormatter.shown(payment.amount)) {
                                CategoryIcon(category: payment.category, size: 32)
                            }
                        }
                        .buttonStyle(.plain)
                        .hoverHighlight()
                        .accessibilityHint(loc("Opens the editor"))
                        .contextMenu {
                            Button(loc("Edit")) { editing = payment }
                            Button(loc("Delete"), role: .destructive) { pendingDelete = payment }
                        }
                        if payment.id != filteredPayments.last?.id { Divider().overlay(AppTheme.separator).padding(.leading, 44) }
                    }
                }
            }
        }
    }

    private func detail(_ payment: RecurringPayment) -> String {
        let next = nextDate(payment)
        var text = payment.frequencyName
        if next != .distantFuture { text += " · " + loc("next %@", DateFormat.dayMonth(next)) }
        if payment.frequencyMonths > 1 { text += " · " + loc("%@ / month", CurrencyFormatter.shown(payment.monthlyAmount)) }
        return text
    }

    private var detectedSection: some View {
        Panel(title: loc("Detected in your movements")) {
            VStack(alignment: .leading, spacing: 0) {
                Text(loc("Possible fixed expenses. Review the amount and billing frequency before saving."))
                    .font(.callout).foregroundStyle(AppTheme.textSecondary).padding(.bottom, 4)
                ForEach(detected) { candidate in
                    HStack(spacing: 12) {
                        CategoryIcon(category: candidate.category, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(candidate.name).font(.body.weight(.medium)).foregroundStyle(AppTheme.textPrimary)
                            Text((loc("%d payments · latest %@", candidate.occurrences, CurrencyFormatter.shown(candidate.typicalAmount)) + " · " + frequencyName(candidate.intervalMonths)).keepingSeparators)
                                .font(.callout).foregroundStyle(AppTheme.textSecondary)
                        }
                        Spacer()
                        Button(loc("Review")) { reviewing = candidate }.buttonStyle(SecondaryButtonStyle())
                        Button { dismiss(candidate) } label: { Image(systemName: "xmark") }
                            .buttonStyle(.borderless)
                            .help(loc("Dismiss suggestion"))
                            .accessibilityLabel(loc("Dismiss suggestion"))
                    }
                    .padding(.vertical, 7)
                    .contextMenu { Button(loc("Dismiss suggestion")) { dismiss(candidate) } }
                    if candidate.id != detected.last?.id { Divider().overlay(AppTheme.separator).padding(.leading, 44) }
                }
            }
        }
    }

    private func frequencyName(_ interval: Int) -> String {
        switch interval {
        case 3: return loc("Quarterly")
        case 6: return loc("Every six months")
        case 12: return loc("Yearly")
        default: return loc("Monthly")
        }
    }

    // MARK: Actions

    private func refresh() {
        schedule = RecurringAnalytics.schedule(confirmed: confirmed, transactions: transactions)
        forecast = RecurringAnalytics.forecast(confirmed: confirmed, transactions: transactions, within: 30)
        amountReviews = RecurringAnalytics.amountReviews(confirmed: confirmed, transactions: transactions)
        detected = RecurringDetector.detect(transactions, excluding: Set(confirmed.map(\.merchantKey)).union(dismissedKeys))
    }

    private func dismiss(_ candidate: RecurringCandidate) {
        dismissedRaw = (dismissedKeys.union([candidate.key])).sorted().joined(separator: "\n")
    }


}

/// Add or edit a recurring payment by hand.
struct RecurringEditorView: View {
    let payment: RecurringPayment?
    var candidate: RecurringCandidate? = nil
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var amountText = ""
    @State private var intervalMonths = 1
    @State private var monthOfYear = Calendar.current.component(.month, from: Date())
    @State private var day = 1
    @State private var category: FinanceCategory = .subscriptions
    @State private var matchText = ""
    @State private var error: String?

    private var amount: Double? { AmountParser.parse(amountText).map(abs).flatMap { $0 > 0 ? $0 : nil } }
    private var isValid: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && amount != nil }

    var body: some View {
        VStack(spacing: 0) {
            SheetTitle(title: payment == nil ? loc("New recurring payment") : loc("Edit recurring payment"))

            Form {
                TextField(loc("Name"), text: $name, prompt: Text(loc("Rent or car insurance")))
                TextField(loc("Amount per payment"), text: $amountText, prompt: Text("17,99"))
                Picker(loc("Frequency"), selection: $intervalMonths) {
                    Text(loc("Monthly")).tag(1)
                    Text(loc("Quarterly")).tag(3)
                    Text(loc("Every six months")).tag(6)
                    Text(loc("Yearly")).tag(12)
                }
                if intervalMonths > 1 {
                    Picker(loc("Payment month"), selection: $monthOfYear) {
                        ForEach(1...12, id: \.self) { month in
                            Text(Calendar.current.monthSymbols[month - 1].capitalized).tag(month)
                        }
                    }
                    Text(loc("For quarterly or half-yearly expenses, choose one of the payment months.")).font(.caption)
                }
                Stepper(loc("Day of the month: %d", day), value: $day, in: 1...31)
                Picker(loc("Category"), selection: $category) {
                    ForEach(FinanceCategory.expenseCategories) { Text($0.displayName).tag($0) }
                }
                Group {
                    TextField(loc("Matches movements named"), text: $matchText)
                    Text(loc("Use the merchant name from your bank movements to recognise paid expenses. Planning a payment does not create a movement.")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                }
            }
            .formStyle(.grouped).scrollContentBackground(.hidden)

            if let error { Text(error).font(.footnote).foregroundStyle(AppTheme.negative).padding(.horizontal, 24) }
            SheetFooter(confirmTitle: loc("Save"), isDisabled: !isValid, onCancel: { dismiss() }, onConfirm: save)
        }
        .sheetFrame(width: 500, height: 650)
        .sheetActionsTouchBar(confirmTitle: loc("Save"), isDisabled: !isValid, onCancel: { dismiss() }, onConfirm: save)
        .onAppear {
            if let candidate {
                name = candidate.name
                amountText = CurrencyFormatter.editable(candidate.typicalAmount, maxFractionDigits: 2)
                intervalMonths = candidate.intervalMonths
                monthOfYear = Calendar.current.component(.month, from: candidate.lastDate)
                matchText = candidate.key
                day = candidate.dayOfMonth
                category = candidate.category
            }
            guard let payment else { return }
            name = payment.name
            amountText = CurrencyFormatter.editable(payment.amount, maxFractionDigits: 2)
            intervalMonths = payment.frequencyMonths
            monthOfYear = payment.monthOfYear
            day = payment.dayOfMonth
            category = payment.category
            matchText = payment.merchantKey
        }
    }

    private func save() {
        guard let amount else { return }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let key = candidate?.key ?? TransactionFingerprint.normalize(matchText.trimmingCharacters(in: .whitespaces).isEmpty ? trimmed : matchText)
        if let payment {
            payment.intervalMonths = intervalMonths; payment.monthOfYear = monthOfYear
            payment.name = trimmed; payment.amount = amount; payment.dayOfMonth = day; payment.category = category; payment.merchantKey = key
        } else {
            let newPayment = RecurringPayment(merchantKey: key, name: trimmed, amount: amount, category: category, dayOfMonth: day)
            newPayment.intervalMonths = intervalMonths
            newPayment.monthOfYear = monthOfYear
            context.insert(newPayment)
        }
        do { try context.save(); dismiss() } catch { context.rollback(); self.error = loc("Could not save: %@", error.localizedDescription) }
    }
}
