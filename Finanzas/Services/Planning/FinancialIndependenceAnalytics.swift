import Foundation

struct PercentageBudget {
    var needs: Double
    var wants: Double
    var saving: Double
}

struct ObservedPercentageBudget {
    var needs: Double = 0
    var wants: Double = 0
    var savingEntries: Double = 0
    var unclassified: Double = 0
    var income: Double = 0
    var movements: [FinanceTransaction] = []
}

struct IndependencePoint: Identifiable {
    var month: Int
    var capital: Double
    var realCapital: Double
    var investedContributions: Double
    var emergencyBalance: Double
    var id: Int { month }
}

struct IndependenceProjection {
    var targetCapital: Double
    var points: [IndependencePoint]
    var reachedMonth: Int?
    var error: String?
}

struct BankBenefitResult {
    var grossInterest: Double
    var estimatedInterestTax: Double
    var accountFees: Double
    var netInterestAfterFees: Double
    /// Kept separate: eligibility, tax treatment and reinvestment depend on the contract.
    var grossCashback: Double
    var requiredInvestment: Double
}

enum FinancialIndependenceAnalytics {
    static func budget(_ plan: FinancialIndependencePlan) -> PercentageBudget {
        let income = (plan.monthlyIncome * 100).rounded() / 100
        let needs = min(income, (plan.monthlyIncome * plan.needsPercent).rounded() / 100)
        let wants = min(max(0, income - needs), (plan.monthlyIncome * plan.wantsPercent).rounded() / 100)
        // Allocate the final cent to savings so the three rounded amounts still equal income.
        let saving = max(0, income - needs - wants)
        return PercentageBudget(needs: needs, wants: wants, saving: saving)
    }

    static func targetCapital(monthlyIncome: Double, withdrawalPercent: Double) -> Double? {
        guard monthlyIncome.isFinite, monthlyIncome >= 0, withdrawalPercent.isFinite,
              withdrawalPercent > 0, withdrawalPercent <= 100 else { return nil }
        let target = monthlyIncome * 12 / (withdrawalPercent / 100)
        return target.isFinite && target <= 1e18 ? target : nil
    }

    static func observed(_ transactions: [FinanceTransaction], plan: FinancialIndependencePlan,
                         month: Date, now: Date = Date(), calendar: Calendar = .current) -> ObservedPercentageBudget {
        let rows = transactions.filter { $0.countsInFlow && $0.date <= now && calendar.isDate($0.accountingDate(calendar: calendar), inSameMonthAs: month) }
        var result = ObservedPercentageBudget()
        result.income = rows.reduce(0) { $0 + $1.incomeAmount }
        result.movements = rows.filter { $0.expenseAmount != 0 }.sorted { $0.date > $1.date }
        for part in rows.flatMap(\.expenseParts) {
            if part.category == .savings { result.savingEntries += part.amount }
            else if part.category == .transfers || part.category == .other { result.unclassified += part.amount }
            else if plan.needsCategories.contains(part.category.rawValue) { result.needs += part.amount }
            else { result.wants += part.amount }
        }
        return result
    }

    /// Constant nominal end-of-month contributions and returns. Emergency and investment capital
    /// are separate balances. Targets are in today's purchasing power, with inflation applied monthly.
    static func project(_ plan: FinancialIndependencePlan, startDelayYears: Int = 0) -> IndependenceProjection {
        guard (try? plan.validate()) != nil, (0...100).contains(startDelayYears),
              plan.monthlyIncome > 0, plan.targetIncome > 0,
              let target = targetCapital(monthlyIncome: plan.targetIncome, withdrawalPercent: plan.withdrawalPercent) else {
            return IndependenceProjection(targetCapital: 0, points: [], error: loc("Confirm your income and a positive target before projecting."))
        }
        let growth = pow((1 + plan.annualReturnPercent / 100) * (1 - plan.annualFeePercent / 100), 1.0 / 12)
        let inflationGrowth = pow(1 + plan.inflationPercent / 100, 1.0 / 12)
        var capital = plan.investedCapital
        var emergency = plan.emergencySaved
        var investedContributions = plan.investedCapital
        var inflationFactor = 1.0
        var result = IndependenceProjection(targetCapital: target,
            points: [IndependencePoint(month: 0, capital: capital, realCapital: capital, investedContributions: investedContributions, emergencyBalance: emergency)],
            reachedMonth: capital >= target ? 0 : nil)
        for month in 1...(plan.horizonYears * 12) {
            capital *= growth
            inflationFactor *= inflationGrowth
            if month > startDelayYears * 12 {
                var contribution = budget(plan).saving
                if plan.emergencyFirst {
                    let reserve = min(contribution, max(0, plan.emergencyTarget - emergency))
                    emergency += reserve
                    contribution -= reserve
                }
                capital += contribution
                investedContributions += contribution
            }
            let realCapital = capital / inflationFactor
            guard [capital, realCapital, emergency, investedContributions, inflationFactor].allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= 1e18 }), inflationFactor > 0 else {
                result.error = loc("The scenario exceeds the calculation limits. Shorten the horizon or review the rates.")
                return result
            }
            if result.reachedMonth == nil, realCapital >= target { result.reachedMonth = month }
            if month % 12 == 0 {
                result.points.append(IndependencePoint(month: month, capital: capital, realCapital: realCapital,
                    investedContributions: investedContributions, emergencyBalance: emergency))
            }
        }
        return result
    }

    /// General contract scenario, not current product pricing. Monthly interest is reinvested;
    /// the cap applies to each month's opening balance. Tax and fees are estimated separately.
    static func bankBenefits(_ input: BankBenefitAssumptions) -> BankBenefitResult? {
        guard (try? input.validate()) != nil, input.conditionsConfirmed else { return nil }
        let monthlyRate = input.effectiveAnnualRate ? pow(1 + input.annualRatePercent / 100, 1.0 / 12) - 1 : input.annualRatePercent / 1200
        var balance = input.balance
        var gross = 0.0
        for _ in 0..<input.months {
            let interest = min(balance, input.remuneratedCap ?? balance) * monthlyRate
            balance += interest; gross += interest
        }
        let tax = gross * input.estimatedInterestTaxPercent / 100
        let fees = input.monthlyAccountFee * Double(input.months)
        let cashback = min(input.eligibleMonthlyPurchases * input.cashbackPercent / 100, input.monthlyCashbackCap ?? .greatestFiniteMagnitude) * Double(input.months)
        guard [gross, tax, fees, cashback, balance].allSatisfy({ $0.isFinite }) else { return nil }
        return BankBenefitResult(grossInterest: gross, estimatedInterestTax: tax, accountFees: fees,
            netInterestAfterFees: gross - tax - fees, grossCashback: cashback,
            requiredInvestment: input.requiredMonthlyInvestment * Double(input.months))
    }
}
