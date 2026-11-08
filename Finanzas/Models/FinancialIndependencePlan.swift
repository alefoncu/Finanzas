import Foundation

/// Local assumptions, never bank instructions or a promise of sustainable investment income.
struct FinancialIndependencePlan: PlanningDocument {
    static let kind = "independence"
    var monthlyIncome: Double = 0
    var desiredMonthlyIncome: Double = 0
    var useSalaryAsTarget: Bool = true
    var needsPercent: Double = 50
    var wantsPercent: Double = 30
    var savingPercent: Double = 20
    var needsCategories: [String] = ["housing", "supermarket", "transport", "health", "insurance", "loans", "taxes", "education"]
    var emergencyMonths: Int = 3
    var essentialMonthlyExpenses: Double = 0
    var emergencyBasedOnSalary: Bool = true
    var emergencySaved: Double = 0
    var emergencyFirst: Bool = true
    var investedCapital: Double = 0
    /// The ×300 rule is annual spending / 4%, not a guaranteed 4% yield.
    var withdrawalPercent: Double = 4
    var annualReturnPercent: Double = 0
    var annualFeePercent: Double = 0
    var inflationPercent: Double = 0
    var horizonYears: Int = 30
    var bank = BankBenefitAssumptions()

    var targetIncome: Double { useSalaryAsTarget ? monthlyIncome : desiredMonthlyIncome }
    var monthlySaving: Double { monthlyIncome * savingPercent / 100 }
    var emergencyTarget: Double { (emergencyBasedOnSalary ? monthlyIncome : essentialMonthlyExpenses) * Double(emergencyMonths) }

    func validate() throws {
        guard [monthlyIncome, desiredMonthlyIncome, essentialMonthlyExpenses, emergencySaved, investedCapital].allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= 1e12 }),
              [needsPercent, wantsPercent, savingPercent].allSatisfy({ $0.isFinite && (0...100).contains($0) }),
              abs(needsPercent + wantsPercent + savingPercent - 100) < 0.0001,
              withdrawalPercent.isFinite, withdrawalPercent > 0, withdrawalPercent <= 100,
              annualReturnPercent.isFinite, (-99...100).contains(annualReturnPercent),
              annualFeePercent.isFinite, (0...99).contains(annualFeePercent),
              inflationPercent.isFinite, (-99...100).contains(inflationPercent),
              (1...100).contains(horizonYears), (1...24).contains(emergencyMonths),
              Set(needsCategories).count == needsCategories.count,
              needsCategories.allSatisfy({ FinanceCategory.expenseCategories.map(\.rawValue).contains($0) && !["savings", "transfers", "other"].contains($0) }),
              monthlyIncome == 0 || (targetIncome > 0 && targetIncome * 1200 / withdrawalPercent <= 1e18) else { throw PlanningError.invalid }
        try bank.validate()
    }
}

struct BankBenefitAssumptions: Codable {
    var balance: Double = 0
    var annualRatePercent: Double = 0
    /// Effective annual rate (TAE) or nominal annual rate (TIN), paid and reinvested monthly.
    var effectiveAnnualRate: Bool = true
    var remuneratedCap: Double? = nil
    var months: Int = 12
    var estimatedInterestTaxPercent: Double = 0
    var monthlyAccountFee: Double = 0
    var eligibleMonthlyPurchases: Double = 0
    var cashbackPercent: Double = 0
    var monthlyCashbackCap: Double? = nil
    var requiredMonthlyInvestment: Double = 0
    var conditionsConfirmed: Bool = false

    func validate() throws {
        guard [balance, monthlyAccountFee, eligibleMonthlyPurchases, requiredMonthlyInvestment].allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= 1e12 }),
              [remuneratedCap, monthlyCashbackCap].compactMap({ $0 }).allSatisfy({ $0.isFinite && $0 >= 0 && $0 <= 1e12 }),
              [annualRatePercent, estimatedInterestTaxPercent, cashbackPercent].allSatisfy({ $0.isFinite && (0...100).contains($0) }),
              (1...120).contains(months) else { throw PlanningError.invalid }
    }
}
