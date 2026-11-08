import Foundation
import SwiftData

@Model
final class Budget {
    var id: UUID = UUID()
    var categoryRawValue: String = FinanceCategory.other.rawValue
    var monthlyLimit: Double = 0
    /// First instant of the month the limit applies from (it carries over to later months).
    var month: Date = Date()
    var createdAt: Date = Date()
    /// Unspent money at the end of a month is added to the next month's limit.
    var carriesOver: Bool = false

    init(category: FinanceCategory, monthlyLimit: Double, month: Date, carriesOver: Bool = false) {
        self.carriesOver = carriesOver
        self.id = UUID()
        self.categoryRawValue = category.rawValue
        self.monthlyLimit = monthlyLimit
        self.month = month
        self.createdAt = Date()
    }

    var category: FinanceCategory {
        get { FinanceCategory(rawValue: categoryRawValue) ?? .other }
        set { categoryRawValue = newValue.rawValue }
    }
}
