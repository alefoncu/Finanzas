import Foundation

struct AmortizationRow: Identifiable, Equatable {
    let index: Int
    let date: Date
    let payment: Double
    let interest: Double
    let principal: Double
    let balance: Double
    var id: Int { index }
}

struct ExtraPaymentSimulation: Equatable {
    let baselineMonths: Int
    let baselineInterest: Double
    let newMonths: Int
    let newInterest: Double
    var monthsSaved: Int { baselineMonths - newMonths }
    var interestSaved: Double { baselineInterest - newInterest }
}

/// Pure mathematics; never financial advice.
enum LoanAnalytics {

    static func totalDebt(_ loans: [Loan]) -> Double {
        loans.filter(\.isActive).reduce(0) { $0 + $1.currentBalance }
    }

    static func totalMonthlyPayments(_ loans: [Loan]) -> Double {
        loans.filter(\.isActive).reduce(0) { $0 + $1.monthlyPayment }
    }

    /// Balance-weighted nominal annual rate, in percent.
    static func weightedAverageInterestRate(_ loans: [Loan]) -> Double {
        let active = loans.filter(\.isActive)
        let debt = active.reduce(0) { $0 + $1.currentBalance }
        guard debt > 0 else { return 0 }
        return active.reduce(0) { $0 + $1.currentBalance * $1.annualInterestRate } / debt
    }

    static func principalPaid(_ loan: Loan) -> Double {
        max(0, loan.originalPrincipal - loan.currentBalance)
    }

    /// Fraction repaid (0…1).
    static func percentagePaid(_ loan: Loan) -> Double {
        guard loan.originalPrincipal > 0 else { return 0 }
        return min(1, max(0, principalPaid(loan) / loan.originalPrincipal))
    }

    static func monthlyRate(annualPercent: Double) -> Double { annualPercent / 100 / 12 }

    /// Interest / principal split of one regular payment on the current balance.
    static func splitPayment(balance: Double, annualPercent: Double, payment: Double) -> (interest: Double, principal: Double) {
        // Never charge more interest than was actually paid (payment below the monthly interest).
        let interest = min(max(0, balance * monthlyRate(annualPercent: annualPercent)), max(0, payment))
        let principal = min(max(0, payment - interest), balance)
        return (interest, principal)
    }

    /// Number of monthly payments needed to clear `balance`; `nil` if the payment never covers the interest.
    static func estimatedMonthsRemaining(balance: Double, annualPercent: Double, payment: Double) -> Int? {
        guard balance.isFinite, annualPercent.isFinite, payment.isFinite,
              balance >= 0, annualPercent >= 0 else { return nil }
        guard balance > 0.005 else { return 0 }
        guard payment > 0 else { return nil }
        let r = monthlyRate(annualPercent: annualPercent)
        // The small tolerance stops float noise (120.0000000001) from adding a phantom extra month.
        let n: Double
        if r == 0 { n = balance / payment }
        else {
            guard payment > balance * r else { return nil }
            n = -log1p(-balance * r / payment) / log1p(r)
        }
        let months = max(1, (n - 1e-9).rounded(.up))
        guard months.isFinite, months < Double(Int.max) else { return nil }
        return Int(months)
    }

    static func estimatedMonthsRemaining(_ loan: Loan) -> Int? {
        estimatedMonthsRemaining(balance: loan.currentBalance, annualPercent: loan.annualInterestRate, payment: loan.monthlyPayment)
    }

    /// Next due date after paying the instalment of `due`, keeping the original day of the month:
    /// a loan due on the 31st goes Feb 28 → Mar 31, not Feb 28 → Mar 28.
    static func nextDueDate(after due: Date, startDate: Date, calendar: Calendar = .current) -> Date {
        let dueDay = calendar.component(.day, from: due)
        let startDay = calendar.component(.day, from: startDate)
        // The start day is the anchor only if the current date is consistent with it (possibly clamped).
        let anchor = dueDay == min(startDay, calendar.daysInMonth(of: due)) ? startDay : dueDay
        guard let next = calendar.date(byAdding: .month, value: 1, to: due) else { return due }
        var comps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: next)
        comps.day = min(anchor, calendar.daysInMonth(of: next))
        return calendar.date(from: comps) ?? next
    }

    /// What the next regular instalment will cost: the payment, or less when it clears the loan.
    static func nextInstalment(_ loan: Loan) -> Double {
        let interest = max(0, loan.currentBalance * monthlyRate(annualPercent: loan.annualInterestRate))
        return max(0, min(loan.monthlyPayment, loan.currentBalance + interest))
    }

    /// Whether `amount` looks like this loan's instalment (bank rounding and small rate changes tolerated).
    static func isInstalmentAmount(_ amount: Double, of loan: Loan) -> Bool {
        let expected = nextInstalment(loan)
        guard expected > 0 else { return false }
        return abs(amount - expected) <= max(2, expected * 0.05) || abs(amount - loan.monthlyPayment) <= max(2, loan.monthlyPayment * 0.05)
    }

    /// Loans due by the end of `month` whose instalment already left the account this month as an
    /// expense (typically a bank import) without being registered as a loan payment.
    /// Each charge settles at most one loan; a charge naming the loan or lender is preferred.
    static func chargedInstalments(
        _ loans: [Loan], transactions: [FinanceTransaction], month: Date, calendar: Calendar = .current
    ) -> Set<UUID> {
        let monthEnd = calendar.monthInterval(for: month).end
        let due = loans.filter { $0.isActive && $0.monthlyPayment > 0 && $0.nextPaymentDate < monthEnd }
        guard !due.isEmpty else { return [] }
        // Expenses created when registering a payment carry the loan's name; those loans already moved on.
        let registered = Set(loans.filter { !due.map(\.id).contains($0.id) }.map { TransactionFingerprint.normalize($0.name) })
        func text(_ tx: FinanceTransaction) -> String {
            MerchantCatalog.tokenized([tx.merchantName, tx.originalDescription, tx.note].compactMap { $0 }.joined(separator: " "))
        }
        func mentions(_ tx: FinanceTransaction, _ loan: Loan) -> Bool {
            let body = text(tx)
            return [loan.name, loan.lender].contains { name in
                let key = MerchantCatalog.tokenized(name)
                return key.count >= 3 && MerchantCatalog.matches(body, pattern: key)
            }
        }
        var pool = transactions.filter { tx in
            tx.countsInFlow && tx.type == .expense && calendar.isDate(tx.date, inSameMonthAs: month)
                && !registered.contains(TransactionFingerprint.normalize(tx.merchantName ?? ""))
        }
        var charged = Set<UUID>()
        // First charges that name the loan or lender, then loan-category charges matched on amount alone.
        for byName in [true, false] {
            for loan in due.sorted(by: { $0.monthlyPayment > $1.monthlyPayment }) where !charged.contains(loan.id) {
                guard let pick = pool.firstIndex(where: { tx in
                    isInstalmentAmount(tx.amount, of: loan) && (byName ? mentions(tx, loan) : tx.category == .loans)
                }) else { continue }
                charged.insert(loan.id)
                pool.remove(at: pick)
            }
        }
        return charged
    }

    static func estimatedPayoffDate(_ loan: Loan, calendar: Calendar = .current) -> Date? {
        guard let months = estimatedMonthsRemaining(loan), months > 0 else { return nil }
        return calendar.date(byAdding: .month, value: months - 1, to: loan.nextPaymentDate)
    }

    static func totalInterestPaid(_ payments: [LoanPayment]) -> Double {
        payments.reduce(0) { $0 + $1.interestAmount }
    }

    /// Month-by-month schedule from the current balance. Capped to avoid runaway loops.
    static func amortizationSchedule(
        balance: Double, annualPercent: Double, payment: Double, firstPayment: Date,
        extraMonthly: Double = 0, calendar: Calendar = .current, maxMonths: Int = 1200
    ) -> [AmortizationRow] {
        var rows: [AmortizationRow] = []
        var remaining = balance
        let r = monthlyRate(annualPercent: annualPercent)
        guard balance.isFinite, annualPercent.isFinite, payment.isFinite, extraMonthly.isFinite,
              annualPercent >= 0, payment + extraMonthly > 0,
              (payment + extraMonthly).isFinite, remaining > 0.005 else { return rows }
        if r > 0, payment + extraMonthly <= remaining * r { return rows }
        var index = 0
        while remaining > 0.005, index < maxMonths {
            let interest = remaining * r
            let due = min(payment + extraMonthly, remaining + interest)
            let principal = due - interest
            remaining = max(0, remaining - principal)
            let date = calendar.date(byAdding: .month, value: index, to: firstPayment) ?? firstPayment
            rows.append(AmortizationRow(index: index + 1, date: date, payment: due, interest: interest, principal: principal, balance: remaining))
            index += 1
        }
        return rows
    }

    /// Compares the baseline schedule with one where `extraMonthly` more is paid every month.
    static func simulateExtraMonthly(_ loan: Loan, extraMonthly: Double, calendar: Calendar = .current) -> ExtraPaymentSimulation? {
        let base = amortizationSchedule(balance: loan.currentBalance, annualPercent: loan.annualInterestRate, payment: loan.monthlyPayment, firstPayment: loan.nextPaymentDate, calendar: calendar)
        let faster = amortizationSchedule(balance: loan.currentBalance, annualPercent: loan.annualInterestRate, payment: loan.monthlyPayment, firstPayment: loan.nextPaymentDate, extraMonthly: extraMonthly, calendar: calendar)
        guard let baseLast = base.last, let fasterLast = faster.last,
              baseLast.balance <= 0.005, fasterLast.balance <= 0.005 else { return nil }
        return ExtraPaymentSimulation(
            baselineMonths: base.count, baselineInterest: base.reduce(0) { $0 + $1.interest },
            newMonths: faster.count, newInterest: faster.reduce(0) { $0 + $1.interest }
        )
    }

    /// Debt owed over time: origin, every recorded payment, and the present balance.
    static func balanceHistory(_ loan: Loan, payments: [LoanPayment]) -> [(date: Date, balance: Double)] {
        var points: [(Date, Double)] = loan.startDateConfirmed && loan.originalPrincipalKnown ? [(loan.startDate, loan.originalPrincipal)] : []
        for payment in payments.sorted(by: { $0.date < $1.date }) {
            points.append((payment.date, payment.balanceAfter))
        }
        return points.map { (date: $0.0, balance: $0.1) }
    }

    /// Principal repaid across all loans in the given month (used by insights).
    static func principalPaid(in month: Date, payments: [LoanPayment], calendar: Calendar = .current) -> Double {
        payments.filter { calendar.isDate($0.date, inSameMonthAs: month) }.reduce(0) { $0 + $1.principalAmount }
    }
}

extension LoanAnalytics {
    /// When the last active loan would be repaid at the current payments; `nil` when there is nothing to repay
    /// or any active loan has no payoff estimate (a payment that does not cover its interest), since the
    /// whole date would then be a guess.
    static func debtFreeDate(_ loans: [Loan], calendar: Calendar = .current) -> Date? {
        let active = loans.filter(\.isActive)
        guard !active.isEmpty else { return nil }
        var latest: Date?
        for loan in active {
            guard let date = estimatedPayoffDate(loan, calendar: calendar) else { return nil }
            if latest == nil || date > latest! { latest = date }
        }
        return latest
    }

    /// Whole calendar days from `now` to the next payment (negative when it is overdue); `nil` if not confirmed or paid off.
    static func daysUntilNextPayment(_ loan: Loan, now: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard loan.isActive, loan.nextPaymentConfirmed else { return nil }
        let from = calendar.startOfDay(for: now)
        let to = calendar.startOfDay(for: loan.nextPaymentDate)
        return calendar.dateComponents([.day], from: from, to: to).day
    }
}
