import Foundation

/// Budget month is independent from the bank booking date and the import fingerprint.
enum IncomeAllocation {
    static func date(booked: Date, type: TransactionType, category: FinanceCategory,
                     isTransfer: Bool, description: String = "", override: Date? = nil,
                     calendar: Calendar = .current) -> Date {
        guard type == .income, !isTransfer else { return booked }
        if let override { return calendar.startOfMonth(for: override) }
        guard category == .salary, calendar.component(.day, from: booked) >= 25 else { return booked }
        // The salary category also contains pensions and freelance income; leave those on their bank date.
        let tokens = Set(TransactionFingerprint.normalize(description).split(separator: " ").map(String.init))
        if !tokens.isDisjoint(with: ["PENSION", "SEPE", "HONORARIOS", "FREELANCE", "DESEMPLEO"]) { return booked }
        return calendar.addingMonths(1, to: calendar.startOfMonth(for: booked))
    }
}
