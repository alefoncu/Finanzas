import Foundation

enum DebtStrategy: String, CaseIterable, Identifiable {
    case snowball, avalanche, hybrid
    var id: String { rawValue }
    var title: String {
        switch self {
        case .snowball: return loc("Snowball")
        case .avalanche: return loc("Avalanche")
        case .hybrid: return loc("Hybrid")
        }
    }
}

struct DebtPlanMonth: Identifiable {
    var index: Int
    var date: Date
    var paid: Double
    var interest: Double
    var fees: Double
    var balance: Double
    var payments: [UUID: Double]
    var cleared: [UUID]
    var id: Int { index }
}

struct DebtPlanResult: Identifiable {
    var strategy: DebtStrategy
    var rows: [DebtPlanMonth] = []
    var payoffOrder: [UUID] = []
    var error: String?
    var id: DebtStrategy { strategy }
    var isComplete: Bool { error == nil && rows.last?.balance == 0 }
    var interest: Double { rows.reduce(0) { $0 + $1.interest } }
    var fees: Double { rows.reduce(0) { $0 + $1.fees } }
    var totalCost: Double { interest + fees }
}

/// Equal monthly budget across strategies, including fees. Cent arithmetic and bounded simulations.
/// Current balances, constant nominal rates and minimum payments, no new borrowing.
enum DebtPayoffPlanner {
    static func simulate(_ loans: [Loan], settings: DebtPlanSettings, strategy: DebtStrategy,
                         now: Date = Date(), calendar: Calendar = .current, maxMonths: Int = 1200) -> DebtPlanResult {
        var result = DebtPlanResult(strategy: strategy)
        let active = loans.filter { $0.isActive && !settings.excludedIDs.contains($0.id) }
        guard (try? settings.validate()) != nil, !active.isEmpty, Set(active.map(\.id)).count == active.count,
              active.allSatisfy({ [$0.currentBalance, $0.monthlyPayment, $0.annualInterestRate].allSatisfy { $0.isFinite && $0 >= 0 && $0 <= 1e12 } && $0.monthlyPayment > 0 }),
              active.reduce(settings.extraMonthly, { $0 + $1.monthlyPayment }) <= 1e12,
              active.reduce(0, { $0 + $1.currentBalance }) <= 1e12 else {
            result.error = loc("Select debts with valid balances, rates and positive payments."); return result
        }
        guard settings.assumptionsConfirmed else {
            result.error = loc("Confirm constant rates, fixed payments and no new borrowing to compare plans."); return result
        }
        func cents(_ value: Double) -> Int64 { Int64((value * 100).rounded()) }
        let budget = cents(active.reduce(settings.extraMonthly) { $0 + $1.monthlyPayment })
        let feeRate = settings.extraFeePercent / 100
        var balances = Dictionary(uniqueKeysWithValues: active.map { ($0.id, cents($0.currentBalance)) })
        let firstMonth = calendar.addingMonths(1, to: calendar.startOfMonth(for: now))
        let hybridFirst = active.filter { $0.currentBalance <= settings.hybridThreshold }
            .sorted { ($0.currentBalance, $0.id.uuidString) < ($1.currentBalance, $1.id.uuidString) }.first?.id
        for index in 0..<max(0, min(maxMonths, 1200)) {
            let opening = balances.values.reduce(0, +)
            var interest: Int64 = 0
            var fees: Int64 = 0
            var remaining = budget
            var payments: [UUID: Double] = [:]
            var cleared: [UUID] = []
            for loan in active where balances[loan.id, default: 0] > 0 {
                let charge = Double(balances[loan.id, default: 0]) * loan.annualInterestRate / 1200
                guard charge.isFinite, charge < 1e15 else { result.error = loc("The simulation exceeds its calculation limits."); return result }
                let dueInterest = Int64(charge.rounded())
                interest += dueInterest
                balances[loan.id, default: 0] += dueInterest
                let paid = min(balances[loan.id, default: 0], cents(loan.monthlyPayment), remaining)
                remaining -= paid; balances[loan.id, default: 0] -= paid
                payments[loan.id] = Double(paid) / 100
                if balances[loan.id] == 0 { cleared.append(loan.id) }
            }
            let ordered = active.filter { balances[$0.id, default: 0] > 0 }.sorted { a, b in
                if a.id == b.id { return false }
                if strategy == .hybrid, a.id == hybridFirst || b.id == hybridFirst { return a.id == hybridFirst }
                if strategy == .snowball {
                    let x = balances[a.id, default: 0], y = balances[b.id, default: 0]
                    if x != y { return x < y }
                } else if a.annualInterestRate != b.annualInterestRate { return a.annualInterestRate > b.annualInterestRate }
                return a.id.uuidString < b.id.uuidString
            }
            for loan in ordered where remaining > 0 {
                // The fee is charged only on the amount above that debt's regular payment.
                var extra = min(balances[loan.id, default: 0], Int64((Double(remaining) / (1 + feeRate)).rounded(.down)))
                var fee = Int64((Double(extra) * feeRate).rounded())
                if extra + fee > remaining { extra -= 1; fee = Int64((Double(extra) * feeRate).rounded()) }
                balances[loan.id, default: 0] -= extra
                remaining -= extra + fee; fees += fee
                payments[loan.id, default: 0] += Double(extra) / 100
                if balances[loan.id] == 0 { cleared.append(loan.id) }
            }
            let balance = balances.values.reduce(0, +)
            result.payoffOrder.append(contentsOf: cleared)
            result.rows.append(DebtPlanMonth(index: index + 1, date: calendar.addingMonths(index, to: firstMonth),
                paid: Double(budget - remaining) / 100, interest: Double(interest) / 100, fees: Double(fees) / 100,
                balance: Double(balance) / 100, payments: payments, cleared: cleared))
            if balance == 0 { return result }
            if balance >= opening {
                result.error = loc("The monthly budget does not reduce total debt. Increase it or review the payments."); return result
            }
        }
        result.error = loc("The debts are not cleared within the simulation limit.")
        return result
    }
}
