import SwiftUI

struct SafeToSpendCard: View {
    let result: SafeToSpendResult
    var prominent = false
    /// Month totals shown as one quiet line under the hero figure.
    var monthSummary: MonthSummary? = nil

    struct MonthSummary {
        let income: Double
        let expenses: Double
        let available: Double
    }

    private var primaryText: Color { prominent ? AppTheme.spotlightText : AppTheme.textPrimary }
    private var secondaryText: Color { prominent ? AppTheme.spotlightSecondary : AppTheme.textSecondary }
    private var actionColor: Color { prominent ? AppTheme.spotlightText : AppTheme.accent }
    @State private var showDetails = false

    var body: some View {
        content
            .padding(prominent ? 24 : AppTheme.Spacing.card)
            .frame(maxWidth: .infinity, minHeight: prominent ? 240 : nil, maxHeight: prominent ? .infinity : nil, alignment: .topLeading)
            .background { heroBackground }
            .sheet(isPresented: $showDetails) {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        Text(loc("How is this calculated?")).font(.title2.weight(.semibold))
                        Spacer()
                        Button(loc("Close")) { showDetails = false }.keyboardShortcut(.cancelAction)
                    }
                    ScrollView { details }
                }
                .padding(24)
                .sheetFrame(width: 540, height: 380)
                .screenBackground()
            }

    }

    /// One accent surface marks the primary amount without decorative overlays.
    private var heroBackground: some View {
        RoundedRectangle(cornerRadius: AppTheme.Radius.card, style: .continuous)
            .fill(prominent ? AppTheme.spotlight : AppTheme.card)
    }

    private var content: some View {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Label(loc("You can spend today"), systemImage: "sun.max.fill")
                        .font(.headline).foregroundStyle(primaryText)
                    Spacer(minLength: 8)
                    if result.isOverCommitted {
                        Label(loc("No spending room"), systemImage: "exclamationmark.circle.fill")
                            .font(.caption.weight(.semibold)).foregroundStyle(prominent ? AppTheme.spotlightWarning : AppTheme.negative)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(primaryText.opacity(0.08), in: Capsule())
                    }
                }
                if prominent {
                    FittingCurrencyText(amount: result.perDay, sizes: (56, 44, 34), weight: .medium, color: AppTheme.spotlightText, tracking: -1.2)
                } else {
                    CurrencyText(amount: result.perDay, font: AppTheme.amountFont(.largeTitle), color: AppTheme.accent).lineLimit(1)
                }

                if result.isOverCommitted {
                    Text(loc("Your known commitments for this month exceed what is left, so there is no safe daily amount."))
                        .font(.subheadline).foregroundStyle(prominent ? AppTheme.spotlightWarning : AppTheme.negative)
                } else {
                    Text(forecastText)
                        .font(.subheadline).foregroundStyle(secondaryText)
                }

                if prominent { monthTimeline }
                Rectangle().fill(secondaryText.opacity(0.25)).frame(height: 0.5)
                if prominent { keyFigures }
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 16) {
                        calculationButton
                        Spacer(minLength: 8)
                        if !prominent { remainingDays }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        calculationButton
                        if !prominent { remainingDays }
                    }
                }

            }
    }

    // MARK: Month timeline and key figures (hero only)

    private var dayOfMonth: Int { Calendar.current.component(.day, from: result.input.today) }
    private var daysInMonth: Int { Calendar.current.daysInMonth(of: result.input.today) }

    /// Where we are in the month: the number that frames everything else on the card.
    private var monthTimeline: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(loc("Day %d of %d", dayOfMonth, daysInMonth)).font(.caption.weight(.semibold))
                Spacer()
                Text(loc("%d days left", result.remainingDays)).font(.caption)
            }
            .foregroundStyle(secondaryText)
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(primaryText.opacity(0.16))
                    Capsule().fill(primaryText.opacity(0.85))
                        .frame(width: max(6, proxy.size.width * BudgetPace.elapsedFraction(now: result.input.today)))
                }
            }
            .frame(height: 5)
            .accessibilityHidden(true)
        }
    }

    private var keyFigures: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 28) { figures }
            VStack(alignment: .leading, spacing: 12) { figures }
        }
    }

    @ViewBuilder private var figures: some View {
        if let summary = monthSummary {
            figure(loc("Income this month"), summary.income)
            figure(loc("Expenses this month"), summary.expenses)
            figure(loc("Available this month"), summary.available)
        }
    }

    private func figure(_ title: String, _ amount: Double) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption).foregroundStyle(secondaryText)
            CurrencyText(amount: amount, font: .system(size: 17, weight: .semibold).monospacedDigit(),
                         color: amount < 0 ? AppTheme.spotlightWarning : primaryText)
        }
        .accessibilityElement(children: .combine)
    }

    private var calculationButton: some View {
        Button {
            showDetails = true
        } label: {
            HStack(spacing: 6) {
                Text(loc("How is this calculated?"))
                Image(systemName: "info.circle")
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(actionColor)
            .frame(minHeight: prominent ? 28 : 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var remainingDays: some View {
        Label(loc("Days left (today included)") + ": " + String(result.remainingDays), systemImage: "calendar")
            .font(.caption).foregroundStyle(secondaryText)
    }

    private var forecastText: String {
        let amount = CurrencyFormatter.shown(abs(result.projectedEndBalance), fractionDigits: 0...0)
        if result.projectedEndBalance >= 0 {
            return loc("At your current pace, you would end the month with approximately %@.", amount)
        }
        return loc("At your current pace, you could end the month approximately %@ short.", amount)
    }

    private var details: some View {
        let input = result.input
        return VStack(spacing: 8) {
            row(loc("Available this month"), input.availableThisMonth)
            if input.upcomingRecurring > 0 { row(loc("Recurring payments still expected"), -input.upcomingRecurring) }
            if input.upcomingDebtPayments > 0 { row(loc("Loan payments still due"), -input.upcomingDebtPayments) }
            if result.remainingSavingsTarget > 0 { row(loc("Savings target left"), -result.remainingSavingsTarget) }
            Divider().overlay(AppTheme.separator)
            row(loc("Spendable until month end"), result.spendablePool, bold: true)
            HStack {
                Text(loc("Days left (today included)")).foregroundStyle(AppTheme.textSecondary)
                Spacer()
                Text("\(result.remainingDays)").monospacedDigit().foregroundStyle(AppTheme.textPrimary)
            }
            .font(.footnote)
            Text(loc("An estimate based on your recorded data, not a guarantee."))
                .font(.caption).foregroundStyle(AppTheme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func row(_ title: String, _ amount: Double, bold: Bool = false) -> some View {
        HStack {
            Text(title).foregroundStyle(AppTheme.textSecondary)
            Spacer()
            CurrencyText(amount: amount, signed: !bold, font: .footnote.weight(bold ? .semibold : .regular).monospacedDigit(), color: AppTheme.textPrimary)
        }
        .font(.footnote)
    }
}
