import Foundation
import SwiftData

/// A user-created "always categorise this merchant as…" rule. Highest priority in the categoriser.
@Model
final class MerchantCategoryRule {
    var id: UUID = UUID()
    var merchantPattern: String = ""
    var categoryRawValue: String = FinanceCategory.other.rawValue
    var createdAt: Date = Date()
    var lastUsedAt: Date?
    /// How `merchantPattern` is compared with the text (see `RuleMatchMode`).
    var matchModeRawValue: String = RuleMatchMode.contains.rawValue
    /// Amount range (of the absolute amount) the rule applies to; 0 means "no limit".
    var minAmount: Double = 0
    var maxAmount: Double = 0
    /// Last digits of the account / bank the rule is restricted to; empty means any.
    var accountDigits: String = ""
    var bankName: String = ""
    var isEnabled: Bool = true

    init(merchantPattern: String, category: FinanceCategory) {
        self.id = UUID()
        self.merchantPattern = TransactionFingerprint.normalize(merchantPattern)
        self.categoryRawValue = category.rawValue
        self.createdAt = Date()
    }

    var matchMode: RuleMatchMode {
        get { RuleMatchMode(rawValue: matchModeRawValue) ?? .contains }
        set { matchModeRawValue = newValue.rawValue }
    }

    /// The value the categoriser works with (nil while disabled).
    var asCategoryRule: CategoryRule? {
        guard isEnabled else { return nil }
        return CategoryRule(
            pattern: merchantPattern, category: category, matchMode: matchMode,
            minAmount: minAmount > 0 ? minAmount : nil, maxAmount: maxAmount > 0 ? maxAmount : nil,
            accountDigits: accountDigits.isEmpty ? nil : accountDigits, bankName: bankName.isEmpty ? nil : bankName
        )
    }

    var category: FinanceCategory {
        get { FinanceCategory(rawValue: categoryRawValue) ?? .other }
        set { categoryRawValue = newValue.rawValue }
    }
}

/// A recurring payment the user explicitly confirmed (never created automatically).
@Model
final class RecurringPayment {
    var id: UUID = UUID()
    var merchantKey: String = ""
    var name: String = ""
    var amount: Double = 0
    var categoryRawValue: String = FinanceCategory.subscriptions.rawValue
    /// Day of the month the payment usually lands on.
    var dayOfMonth: Int = 1
    var intervalMonths: Int = 1
    var monthOfYear: Int = 1
    var createdAt: Date = Date()

    var frequencyMonths: Int { [1, 3, 6, 12].contains(intervalMonths) ? intervalMonths : 1 }
    var monthlyAmount: Double { amount / Double(frequencyMonths) }
    var annualAmount: Double { monthlyAmount * 12 }
    var frequencyName: String {
        switch frequencyMonths {
        case 3: return loc("Quarterly")
        case 6: return loc("Every six months")
        case 12: return loc("Yearly")
        default: return loc("Monthly")
        }
    }

    init(merchantKey: String, name: String, amount: Double, category: FinanceCategory, dayOfMonth: Int) {
        self.id = UUID()
        self.merchantKey = merchantKey
        self.name = name
        self.amount = amount
        self.categoryRawValue = category.rawValue
        self.dayOfMonth = dayOfMonth
        self.createdAt = Date()
    }

    var category: FinanceCategory {
        get { FinanceCategory(rawValue: categoryRawValue) ?? .other }
        set { categoryRawValue = newValue.rawValue }
    }
}
