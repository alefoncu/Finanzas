import SwiftUI
import SwiftData

// Hallmark · native workbench · agenda and review rail · existing AppTheme tokens
// Pre-emit critique: P4 H5 E4 S5 R4 V4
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
    @State private var sortByName = false
    /// Suggestions the user discarded (merchant keys), kept locally so they do not come back.
    @AppStorage("dismissedRecurringSuggestions") private var dismissedRaw = ""
    private var dismissedKeys: Set<String> { Set(dismissedRaw.split(separator: "\n").map(String.init)) }

    @State private var refreshDay = Calendar.current.startOfDay(for: Date())

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: AppTheme.Spacing.section) {
                    if confirmed.isEmpty && detected.isEmpty {
                        EmptyStateView(
                            symbol: "repeat.circle", title: loc("No recurring payments yet."),
                            message: loc("Plan rent, car insurance, bills and subscriptions with their payment frequency and due dates."),
                            actionTitle: loc("Add recurring payment"), action: { showAdd = true }
                        )
                    } else {
                        summary
                        AdaptiveColumns(sideMin: 280, sideMax: 340, spacing: 20, primaryMin: 430) {
                            VStack(alignment: .leading, spacing: 24) {
                                upcomingSection
                                if !confirmed.isEmpty { confirmedSection }
                            }
                        } secondary: {
                            VStack(alignment: .leading, spacing: 24) {
                                reviewSection
                                distributionSection
                                PlanningLink(tab: .opportunities)
                            }
                        }
                        if !detected.isEmpty { detectedSection }
                    }
                }
                .padding(AppTheme.Spacing.screen)
                .contentColumn(maxWidth: 1200)
            }
            .screenBackground()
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
            .settingsToolbar()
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
    private var filteredPayments: [RecurringPayment] {
        confirmed.filter {
            (!subscriptionsOnly || $0.category == .subscriptions) &&
            (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.category.displayName.localizedCaseInsensitiveContains(search))
        }.sorted { sortByName ? $0.name.localizedStandardCompare($1.name) == .orderedAscending : $0.monthlyAmount > $1.monthlyAmount }
    }

    private var summary: some View {
        FinanceCard(padding: 24) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 32) {
                    monthlySummary.frame(maxWidth: .infinity, alignment: .leading)
                    summaryDetails.frame(maxWidth: .infinity, alignment: .leading)
                }
                VStack(alignment: .leading, spacing: 24) { monthlySummary; summaryDetails }
            }
        }
    }

    private var monthlySummary: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(loc("Your monthly commitment"), systemImage: "repeat").eyebrowStyle()
            FittingCurrencyText(amount: RecurringAnalytics.monthlyTotal(confirmed), sizes: (38, 30, 24))
            Text(loc("Monthly equivalent · %d confirmed payments", confirmed.count))
                .font(.subheadline).foregroundStyle(AppTheme.textSecondary)
            Text(loc("%@ per year", CurrencyFormatter.string(RecurringAnalytics.annualTotal(confirmed))))
                .font(.subheadline.weight(.medium)).foregroundStyle(AppTheme.textSecondary)
        }
    }

    private var summaryDetails: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(loc("Next 30 days")).eyebrowStyle()
            CurrencyText(amount: forecast.reduce(0) { $0 + $1.payment.amount }, font: AppTheme.amountFont(.title))
            Text(loc("%d charges expected", forecast.count)).font(.subheadline).foregroundStyle(AppTheme.textSecondary)
            Divider()
            Text(loc("Future estimates use your saved amounts. Unmatched past charges are shown separately."))
                .font(.caption).foregroundStyle(AppTheme.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var upcomingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                SectionTitle(loc("Payment agenda"))
                Spacer()
                Text(loc("Next 30 days")).eyebrowStyle()
            }
            FinanceCard(padding: 8) {
                if forecast.isEmpty {
                    Label(loc("No payments expected in the next 30 days."), systemImage: "calendar.badge.checkmark")
                        .font(.subheadline).foregroundStyle(AppTheme.textSecondary).padding(12)
                } else {
                    VStack(spacing: 0) {
                        ForEach(forecast) { charge in
                            Button { editing = charge.payment } label: {
                                HStack(spacing: 14) {
                                    VStack(spacing: 2) {
                                        Text(charge.date, format: .dateTime.day()).font(.title3.weight(.semibold).monospacedDigit())
                                        Text(charge.date, format: .dateTime.month(.abbreviated)).font(.caption)
                                    }
                                    .foregroundStyle(AppTheme.accent).frame(width: 48, height: 48)
                                    .background(AppTheme.cardSecondary, in: RoundedRectangle(cornerRadius: 10))
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(charge.payment.name).font(.subheadline.weight(.semibold)).foregroundStyle(AppTheme.textPrimary)
                                        Text(DateFormat.weekdayDayMonth(charge.date)).font(.caption).foregroundStyle(AppTheme.textSecondary)
                                    }
                                    Spacer(minLength: 8)
                                    CurrencyText(amount: charge.payment.amount, font: .subheadline.weight(.semibold).monospacedDigit())
                                }.padding(10).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityHint(loc("Opens the editor"))
                            if charge.id != forecast.last?.id { Divider().padding(.leading, 72) }
                        }
                    }
                }
            }
        }
    }

    private var reviewSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(loc("Needs a look"))
            FinanceCard {
                VStack(alignment: .leading, spacing: 16) {
                    if unresolved.isEmpty && amountReviews.isEmpty {
                        Label(loc("No review signals"), systemImage: "checkmark.circle").foregroundStyle(AppTheme.positive)
                        Text(loc("No discrepancies found in available movements. Checks depend on the history you have added."))
                            .font(.caption).foregroundStyle(AppTheme.textSecondary)
                    }
                    if !unresolved.isEmpty {
                        Label(loc("%d charges not found", unresolved.count), systemImage: "questionmark.circle").font(.subheadline.weight(.semibold)).foregroundStyle(AppTheme.warning)
                        Text(loc("A missing charge may mean the statement is incomplete. Review before changing the plan."))
                            .font(.caption).foregroundStyle(AppTheme.textSecondary)
                        ForEach(unresolved) { charge in
                            Button { editing = charge.payment } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack { Text(charge.payment.name); Spacer(); Text(CurrencyFormatter.string(charge.payment.amount)) }
                                    Text(loc("Expected on %@", DateFormat.dayMonth(charge.date))).font(.caption).foregroundStyle(AppTheme.textSecondary)
                                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                    ForEach(amountReviews) { review in
                        Divider()
                        Label(loc("Amount differs from your plan"), systemImage: "arrow.up.arrow.down").font(.subheadline.weight(.semibold))
                        Text(review.payment.name).font(.subheadline.weight(.medium))
                        Text(loc("Saved %@ · observed %@ on %@", CurrencyFormatter.string(review.payment.amount), CurrencyFormatter.string(review.observedAmount), DateFormat.dayMonth(review.observedDate)))
                            .font(.caption).foregroundStyle(AppTheme.textSecondary)
                        Button(loc("Review amount")) { editing = review.payment }.buttonStyle(SecondaryButtonStyle())
                    }
                }.font(.subheadline).foregroundStyle(AppTheme.textPrimary)
            }
        }
    }

    private var distributionSection: some View {
        let categories = Dictionary(grouping: confirmed, by: \.category).map { category, payments in
            (category: category, amount: RecurringAnalytics.monthlyTotal(payments))
        }.sorted { $0.amount > $1.amount }
        let total = RecurringAnalytics.monthlyTotal(confirmed)
        return VStack(alignment: .leading, spacing: 12) {
            SectionTitle(loc("Where it goes"))
            FinanceCard {
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(categories, id: \.category) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(item.category.displayName)
                                Spacer()
                                Text(CurrencyFormatter.string(item.amount)).monospacedDigit()
                            }.font(.caption.weight(.medium))
                            ProgressView(value: item.amount, total: max(total, 0.01)).tint(item.category.labelColor)
                        }
                    }
                    Text(loc("Monthly equivalents, including non-monthly bills.")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                    Divider()
                    Text(loc("Subscriptions only")).eyebrowStyle()
                    CurrencyText(amount: RecurringAnalytics.monthlyTotal(confirmed.filter { $0.category == .subscriptions }), font: AppTheme.amountFont(.title3))
                    Text(loc("per month")).font(.caption).foregroundStyle(AppTheme.textSecondary)
                }
            }
        }
    }

    private var confirmedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(loc("Your recurring payments"))
            TextField(loc("Search payments"), text: $search).textFieldStyle(.roundedBorder)
            ViewThatFits(in: .horizontal) {
                HStack { paymentFilter; paymentSort }
                VStack(alignment: .leading) { paymentFilter; paymentSort }
            }
            FinanceCard(padding: 6) {
                VStack(spacing: 0) {
                    if filteredPayments.isEmpty {
                        Text(loc("No payments match your filters.")).font(.subheadline).foregroundStyle(AppTheme.textSecondary).padding(16)
                    }
                    ForEach(filteredPayments) { payment in
                        Button { editing = payment } label: {
                            HStack(spacing: 12) {
                                CategoryIcon(category: payment.category, size: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(payment.name).font(.subheadline.weight(.medium)).foregroundStyle(AppTheme.textPrimary)
                                    Text(loc("%@ · day %d", payment.frequencyName, payment.dayOfMonth)).font(.caption).foregroundStyle(AppTheme.textSecondary)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    CurrencyText(amount: payment.amount, font: .subheadline.weight(.semibold).monospacedDigit())
                                        .fixedSize(horizontal: true, vertical: false)
                                    Text(loc("%@ / month", CurrencyFormatter.string(payment.monthlyAmount))).font(.caption).foregroundStyle(AppTheme.textSecondary)
                                }
                            }
                            .padding(10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                        .accessibilityHint(loc("Opens the editor"))
                        .contextMenu {
                            Button(loc("Edit")) { editing = payment }
                            Button(loc("Delete"), role: .destructive) { pendingDelete = payment }
                        }
                        if payment.id != filteredPayments.last?.id { Divider().overlay(AppTheme.separator).padding(.leading, 56) }
                    }
                }
            }
        }
    }

    private var paymentFilter: some View {
        Picker(loc("Show"), selection: $subscriptionsOnly) {
            Text(loc("All payments")).tag(false)
            Text(loc("Subscriptions only")).tag(true)
        }.pickerStyle(.segmented).labelsHidden()
    }

    private var paymentSort: some View {
        Picker(loc("Sort by"), selection: $sortByName) {
            Text(loc("Monthly cost")).tag(false)
            Text(loc("Name")).tag(true)
        }.frame(maxWidth: 230)
    }

    private var detectedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: loc("Detected in your movements"))
            Text(loc("Possible fixed expenses. Review the amount and billing frequency before saving."))
                .font(.footnote).foregroundStyle(AppTheme.textSecondary)
            FinanceCard(padding: 6) {
                VStack(spacing: 0) {
                    ForEach(detected) { candidate in
                        HStack(spacing: 12) {
                            CategoryIcon(category: candidate.category, size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(candidate.name).font(.subheadline.weight(.medium)).foregroundStyle(AppTheme.textPrimary)
                                Text(loc("%d payments · latest %@", candidate.occurrences, CurrencyFormatter.string(candidate.typicalAmount)) + " · " + frequencyName(candidate.intervalMonths))
                                    .font(.caption).foregroundStyle(AppTheme.textSecondary)
                                Text(loc("Last updated") + " · " + DateFormat.full(candidate.lastDate))
                                    .font(.caption).foregroundStyle(AppTheme.textSecondary)
                            }
                            Spacer()
                            Button(loc("Review")) { reviewing = candidate }.buttonStyle(SecondaryButtonStyle())
                            Button { dismiss(candidate) } label: { Image(systemName: "xmark") }
                                .buttonStyle(SecondaryButtonStyle())
                                .help(loc("Dismiss suggestion"))
                                .accessibilityLabel(loc("Dismiss suggestion"))
                        }
                        .padding(10)
                        .contextMenu { Button(loc("Dismiss suggestion")) { dismiss(candidate) } }
                        if candidate.id != detected.last?.id { Divider().overlay(AppTheme.separator).padding(.leading, 56) }
                    }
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
