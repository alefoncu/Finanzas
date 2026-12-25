import Foundation
import Testing
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

struct UpcomingAnalyticsTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Madrid")!
        return calendar
    }

    private func day(_ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!
    }

    @Test func mergesRecurringPaymentsByDateWithinTheWindow() {
        let rent = RecurringPayment(merchantKey: "alquiler", name: "Alquiler", amount: 650, category: .housing, dayOfMonth: 2)
        let gym = RecurringPayment(merchantKey: "gimnasio", name: "Gimnasio", amount: 35, category: .health, dayOfMonth: 28)
        let later = RecurringPayment(merchantKey: "icloud", name: "iCloud", amount: 3, category: .subscriptions, dayOfMonth: 20)
        let items = UpcomingAnalytics.items(recurring: [rent, gym, later], loans: [], transactions: [],
                                            within: 14, now: day(12, 25), calendar: calendar)
        #expect(items.map(\.title) == ["Gimnasio", "Alquiler"])
        #expect(items.allSatisfy { $0.kind == .recurring && !$0.isOverdue })
    }

    @Test func nothingToListGivesAnEmptyAgenda() {
        #expect(UpcomingAnalytics.items(recurring: [], loans: [], transactions: [], within: 14, now: day(12, 25), calendar: calendar).isEmpty)
    }
}
