import Foundation

extension Calendar {
    func startOfMonth(for date: Date) -> Date {
        let comps = dateComponents([.year, .month], from: date)
        return self.date(from: comps) ?? startOfDay(for: date)
    }

    func monthInterval(for date: Date) -> DateInterval {
        dateInterval(of: .month, for: date) ?? DateInterval(start: startOfDay(for: date), duration: 86_400 * 30)
    }

    func addingMonths(_ months: Int, to date: Date) -> Date {
        self.date(byAdding: .month, value: months, to: date) ?? date
    }

    func isDate(_ date: Date, inSameMonthAs other: Date) -> Bool {
        isDate(date, equalTo: other, toGranularity: .month)
    }

    func daysInMonth(of date: Date) -> Int {
        range(of: .day, in: .month, for: date)?.count ?? 30
    }

    /// Days left in the month counting `date` itself (the last day of the month returns 1).
    func remainingDaysInMonth(from date: Date) -> Int {
        max(1, daysInMonth(of: date) - component(.day, from: date) + 1)
    }
}

enum DateFormat {
    static func monthYear(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).year().locale(AppPreferences.locale))
    }

    static func shortMonth(_ date: Date) -> String {
        date.formatted(.dateTime.month(.abbreviated).locale(AppPreferences.locale))
    }

    static func dayMonth(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).locale(AppPreferences.locale))
    }

    static func full(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year().locale(AppPreferences.locale))
    }

    static func weekdayDayMonth(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppPreferences.locale))
    }
}

extension String {
    /// Upper-cases only the first letter ("octubre de 2026" → "Octubre de 2026"); `capitalized` would give "Octubre De 2026".
    var uppercasingFirstLetter: String { prefix(1).uppercased() + dropFirst() }
}
