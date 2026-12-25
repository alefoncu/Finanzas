import SwiftUI

/// The dashboard's one hero: what can be spent today, and next to it the subtraction that produces it.
struct SafeToSpendCard: View {
    let result: SafeToSpendResult
    let income: Double
    let expenses: Double

    var body: some View {
        FinanceCard(padding: 24) {
            AdaptiveColumns(sideMin: 270, sideMax: 320, spacing: 32, primaryMin: 330) {
                answer
            } secondary: {
                breakdown
            }
        }
    }

    // MARK: The answer

    private var answer: some View {
        HeroAmount(label: loc("You can spend today"), amount: result.perDay) {
            StatusChip(text: status.text, kind: status.kind)
            Text(explanation)
                .font(.body).foregroundStyle(AppTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 6)
            timeline
        }
    }

    private var status: (text: String, kind: StatusChip.Kind) {
        if result.isOverCommitted { return (loc("No spending room"), .bad) }
        if result.projectedEndBalance < 0 { return (loc("Spending faster than you can afford"), .warning) }
        return (loc("On track this month"), .good)
    }

    private var explanation: String {
        if result.isOverCommitted {
            return loc("Your known commitments for this month exceed what is left, so there is no safe daily amount.")
        }
        let amount = CurrencyFormatter.shown(abs(result.projectedEndBalance), fractionDigits: 0...0)
        return result.projectedEndBalance >= 0
            ? loc("At your current pace, you would end the month with approximately %@.", amount)
            : loc("At your current pace, you could end the month approximately %@ short.", amount)
    }

    /// Money spent against income, with a mark for how far into the month we are.
    private var timeline: some View {
        let calendar = Calendar.current
        let day = calendar.component(.day, from: result.input.today)
        let days = calendar.daysInMonth(of: result.input.today)
        let elapsed = BudgetPace.elapsedFraction(now: result.input.today)
        let used = income > 0 ? expenses / income : 0
        return VStack(alignment: .leading, spacing: 8) {
            ProgressBar(progress: income > 0 ? used : elapsed,
                        tint: used > elapsed + 0.1 ? AppTheme.warningFill : AppTheme.accent,
                        height: 7, marker: income > 0 ? elapsed : nil)
            HStack {
                if income > 0 {
                    Text(loc("%@ of this month's income spent", CurrencyFormatter.percent(used, digits: 0)))
                }
                Spacer(minLength: 8)
                Text(loc("Day %d of %d", day, days))
            }
            .font(.callout).foregroundStyle(AppTheme.textSecondary)
        }
        .frame(maxWidth: 460)
    }

    // MARK: Where it comes from

    private var breakdown: some View {
        let input = result.input
        return VStack(alignment: .leading, spacing: 0) {
            Text(loc("Where it comes from")).font(.system(size: 15, weight: .semibold)).padding(.bottom, 6)
            line(loc("Income this month"), income)
            line(loc("Expenses this month"), -expenses)
            if input.upcomingRecurring > 0 { line(loc("Recurring payments still expected"), -input.upcomingRecurring) }
            if input.upcomingDebtPayments > 0 { line(loc("Loan payments still due"), -input.upcomingDebtPayments) }
            if result.remainingSavingsTarget > 0 { line(loc("Savings target left"), -result.remainingSavingsTarget) }
            Divider().overlay(AppTheme.separator).padding(.vertical, 4)
            line(result.spendablePool < 0 ? loc("Shortfall until month end") : loc("Free until month end"),
                 result.spendablePool, bold: true)
            Text(loc("Divided by the %d days left, today included.", result.remainingDays))
                .font(.caption).foregroundStyle(AppTheme.textSecondary).padding(.top, 2)
        }
        .padding(16)
        .background(AppTheme.cardSecondary.opacity(0.6), in: .rect(cornerRadius: AppTheme.Radius.card - 4, style: .continuous))
    }

    private func line(_ title: String, _ amount: Double, bold: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).foregroundStyle(bold ? AppTheme.textPrimary : AppTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text(CurrencyFormatter.shown(amount, signed: !bold))
                .monospacedDigit().foregroundStyle(amount < 0 && bold ? AppTheme.negative : AppTheme.textPrimary)
                .fixedSize()
        }
        .font(bold ? .body.weight(.semibold) : .callout)
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
