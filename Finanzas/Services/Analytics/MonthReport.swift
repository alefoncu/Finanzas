import Foundation

/// Which month the end-of-month summary opens on and which day it is measured up to.
enum MonthReport {
    /// In the first days of a month the useful summary is the one that just closed.
    static let freshMonthDays = 5

    static func defaultMonth(today: Date, calendar: Calendar = .current) -> Date {
        let start = calendar.startOfMonth(for: today)
        guard calendar.component(.day, from: today) <= freshMonthDays,
              let previous = calendar.date(byAdding: .month, value: -1, to: start) else { return start }
        return previous
    }

    /// The current month is measured up to today; a past month, up to its last day (so it is complete).
    static func referenceDate(for month: Date, today: Date, calendar: Calendar = .current) -> Date {
        let start = calendar.startOfMonth(for: month)
        if calendar.isDate(start, equalTo: today, toGranularity: .month) { return today }
        guard let next = calendar.date(byAdding: .month, value: 1, to: start),
              let last = calendar.date(byAdding: .day, value: -1, to: next),
              let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: last) else { return start }
        return noon
    }

    /// Months after the current one have nothing to summarise.
    static func canAdvance(from month: Date, today: Date, calendar: Calendar = .current) -> Bool {
        calendar.startOfMonth(for: month) < calendar.startOfMonth(for: today)
    }
}
