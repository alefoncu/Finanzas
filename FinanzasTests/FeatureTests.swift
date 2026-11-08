import Testing
import Foundation
import SwiftData
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

// MARK: - Savings goals

@Suite("Savings goals")
struct SavingsGoalTests {
    let now = TestSupport.date(2026, 10, 5)

    private func goal(target: Double = 1_200, deadline: Date? = TestSupport.date(2027, 4, 5), start: Double = 0, created: Date = TestSupport.date(2026, 7, 1)) -> SavingsGoal {
        let g = SavingsGoal(name: "Trip", targetAmount: target, targetDate: deadline, startingAmount: start)
        g.createdAt = created
        return g
    }

    private func put(_ goal: SavingsGoal, _ amount: Double, _ y: Int, _ m: Int, _ d: Int) -> GoalContribution {
        GoalContribution(goalID: goal.id, amount: amount, date: TestSupport.date(y, m, d))
    }

    @Test func savedIncludesTheStartingAmountAndWithdrawals() {
        let g = goal(start: 100)
        let all = [put(g, 200, 2026, 9, 1), put(g, -50, 2026, 9, 10), GoalContribution(goalID: UUID(), amount: 999)]
        #expect(SavingsGoalAnalytics.saved(g, contributions: all) == 250)
        let p = SavingsGoalAnalytics.progress(g, contributions: all, now: now)
        #expect(p.saved == 250 && p.remaining == 950 && abs(p.fraction - 250 / 1_200) < 1e-9)
    }

    @Test func requiredMonthlyAndOnTrackStatus() {
        let g = goal()
        // 900 saved of 1200 leaves 300 for the 6 months to the deadline: 50 per month. Saving 300/month is on track.
        let fast = [put(g, 300, 2026, 8, 3), put(g, 300, 2026, 9, 3), put(g, 300, 2026, 10, 3)]
        let p = SavingsGoalAnalytics.progress(g, contributions: fast, now: now)
        #expect(p.monthsLeft == 6)
        #expect(abs((p.requiredMonthly ?? 0) - 50) < 1e-9)
        #expect(abs(p.averageMonthly - 300) < 1e-9)
        #expect(p.status == .onTrack)
    }

    @Test func behindWhenThePaceIsTooLow() {
        let g = goal(target: 5_000)
        let slow = [put(g, 100, 2026, 9, 3), put(g, 100, 2026, 10, 3)]
        let p = SavingsGoalAnalytics.progress(g, contributions: slow, now: now)
        #expect(p.status == .behind)
        #expect((p.requiredMonthly ?? 0) > p.averageMonthly)
        #expect(p.projectedCompletion != nil)
    }

    @Test func completedOverdueAndNoDeadline() {
        let done = goal(target: 100)
        #expect(SavingsGoalAnalytics.progress(done, contributions: [put(done, 100, 2026, 9, 1)], now: now).status == .completed)

        let late = goal(deadline: TestSupport.date(2026, 9, 1))
        let p = SavingsGoalAnalytics.progress(late, contributions: [], now: now)
        #expect(p.status == .overdue && p.monthsLeft == 0)

        let open = goal(deadline: nil)
        let q = SavingsGoalAnalytics.progress(open, contributions: [put(open, 100, 2026, 10, 1)], now: now)
        #expect(q.status == .noDeadline && q.requiredMonthly == nil && q.projectedCompletion != nil)
    }

    @Test func noPaceMeansNoProjection() {
        let g = goal()
        let p = SavingsGoalAnalytics.progress(g, contributions: [], now: now)
        #expect(p.averageMonthly == 0 && p.projectedCompletion == nil && p.status == .behind)
    }

    @Test func monthsBetweenRoundsUp() {
        let c = TestSupport.calendar
        #expect(SavingsGoalAnalytics.monthsBetween(TestSupport.date(2026, 10, 5), TestSupport.date(2026, 10, 5), calendar: c) == 0)
        #expect(SavingsGoalAnalytics.monthsBetween(TestSupport.date(2026, 10, 5), TestSupport.date(2026, 10, 20), calendar: c) == 1)
        #expect(SavingsGoalAnalytics.monthsBetween(TestSupport.date(2026, 10, 5), TestSupport.date(2027, 1, 5), calendar: c) == 3)
        #expect(SavingsGoalAnalytics.monthsBetween(TestSupport.date(2026, 10, 5), TestSupport.date(2026, 9, 5), calendar: c) == 0)
    }

    @Test func activeGoalsComeFirst() {
        let soon = goal(deadline: TestSupport.date(2026, 12, 1)); soon.name = "soon"
        let later = goal(deadline: TestSupport.date(2027, 6, 1)); later.name = "later"
        let done = goal(target: 10); done.name = "done"
        let archived = goal(); archived.name = "archived"; archived.isArchived = true
        let contributions = [put(done, 10, 2026, 9, 1)]
        let order = SavingsGoalAnalytics.sorted([archived, done, later, soon], contributions: contributions, now: now).map(\.name)
        #expect(order == ["soon", "later", "done", "archived"])
    }
}

// MARK: - Recurring payments

@Suite("Recurring payments")
struct RecurringTests {
    let c = TestSupport.calendar

    @Test func dayIsClampedToTheLengthOfTheMonth() {
        #expect(c.component(.day, from: RecurringAnalytics.date(day: 31, inMonthOf: TestSupport.date(2027, 2, 10))) == 28)
        #expect(c.component(.day, from: RecurringAnalytics.date(day: 31, inMonthOf: TestSupport.date(2028, 2, 10))) == 29)
        #expect(c.component(.day, from: RecurringAnalytics.date(day: 31, inMonthOf: TestSupport.date(2026, 4, 10))) == 30)
        #expect(c.component(.day, from: RecurringAnalytics.date(day: 0, inMonthOf: TestSupport.date(2026, 4, 10))) == 1)
    }

    @Test func nextChargeIsTodayOrLater() {
        let today = TestSupport.date(2026, 10, 12)
        #expect(c.component(.day, from: RecurringAnalytics.nextChargeDate(dayOfMonth: 12, now: today)) == 12)
        #expect(c.component(.month, from: RecurringAnalytics.nextChargeDate(dayOfMonth: 12, now: today)) == 10)
        let next = RecurringAnalytics.nextChargeDate(dayOfMonth: 5, now: today)
        #expect(c.component(.month, from: next) == 11 && c.component(.day, from: next) == 5)
        let december = RecurringAnalytics.nextChargeDate(dayOfMonth: 3, now: TestSupport.date(2026, 12, 20))
        #expect(c.component(.year, from: december) == 2027 && c.component(.month, from: december) == 1)
    }

    @Test func schedulePushesPaidPaymentsToNextMonthAndFlagsOverdueOnes() {
        let now = TestSupport.date(2026, 10, 12)
        let netflix = RecurringPayment(merchantKey: "NETFLIX", name: "Netflix", amount: 17.99, category: .subscriptions, dayOfMonth: 3)
        let gym = RecurringPayment(merchantKey: "BASIC FIT", name: "Gym", amount: 30, category: .leisure, dayOfMonth: 3)
        let rent = RecurringPayment(merchantKey: "LANDLORD", name: "Rent", amount: 800, category: .housing, dayOfMonth: 20)
        let paid = TestSupport.tx(17.99, .expense, .subscriptions, 2026, 10, 3, merchant: "Netflix")
        let schedule = RecurringAnalytics.schedule(confirmed: [netflix, gym, rent], transactions: [paid], now: now)

        let byName = Dictionary(uniqueKeysWithValues: schedule.map { ($0.payment.name, $0) })
        #expect(c.component(.month, from: byName["Netflix"]!.date) == 11 && !byName["Netflix"]!.isOverdue)
        #expect(byName["Gym"]!.isOverdue && c.component(.day, from: byName["Gym"]!.date) == 3)
        #expect(!byName["Rent"]!.isOverdue && c.component(.day, from: byName["Rent"]!.date) == 20)
        #expect(schedule.first?.payment.name == "Gym")                       // soonest (overdue) first

        let soon = RecurringAnalytics.upcoming(confirmed: [netflix, gym, rent], transactions: [paid], within: 10, now: now)
        #expect(Set(soon.map(\.payment.name)) == ["Gym", "Rent"])
    }

    @Test func annualAndQuarterlyExpensesReserveOnlyTheirDueMonth() {
        let insurance = RecurringPayment(merchantKey: "INSURER", name: "Insurance", amount: 600, category: .insurance, dayOfMonth: 31)
        insurance.intervalMonths = 12
        insurance.monthOfYear = 2
        let rent = RecurringPayment(merchantKey: "RENT", name: "Rent", amount: 800, category: .housing, dayOfMonth: 1)
        #expect(RecurringAnalytics.monthlyTotal([insurance, rent]) == 850)
        #expect(RecurringAnalytics.annualTotal([insurance]) == 600)
        let january = TestSupport.date(2026, 1, 10)
        #expect(RecurringDetector.upcomingAmount(confirmed: [insurance], transactions: [], month: january, calendar: c) == 0)
        let february = TestSupport.date(2026, 2, 10)
        let due = RecurringAnalytics.schedule(confirmed: [insurance], transactions: [], now: february, calendar: c)[0]
        #expect(c.isDate(due.date, inSameDayAs: TestSupport.date(2026, 2, 28)))
        #expect(RecurringDetector.upcomingAmount(confirmed: [insurance], transactions: [], month: february, calendar: c) == 600)
        let paid = TestSupport.tx(600, .expense, .insurance, 2026, 2, 28, merchant: "INSURER")
        let next = RecurringAnalytics.schedule(confirmed: [insurance], transactions: [paid], now: february, calendar: c)[0]
        #expect(c.isDate(next.date, inSameDayAs: TestSupport.date(2027, 2, 28)))
        insurance.intervalMonths = 3
        let december = RecurringAnalytics.schedule(confirmed: [insurance], transactions: [], now: TestSupport.date(2026, 12, 10), calendar: c)[0]
        #expect(c.isDate(december.date, inSameDayAs: TestSupport.date(2027, 2, 28)))
    }

    @Test func totalsAreMonthlyTimesTwelve() {
        let list = [RecurringPayment(merchantKey: "A", name: "A", amount: 10, category: .other, dayOfMonth: 1),
                    RecurringPayment(merchantKey: "B", name: "B", amount: 5.5, category: .other, dayOfMonth: 2)]
        #expect(RecurringAnalytics.monthlyTotal(list) == 15.5)
        #expect(RecurringAnalytics.annualTotal(list) == 186)
    }
}

// MARK: - Notifications

@Suite("Notification planner")
struct NotificationPlannerTests {
    let now = TestSupport.date(2026, 10, 12)
    let calendar = TestSupport.calendar

    private func plan(budgets: [BudgetProgress] = [], loans: [Loan] = [], recurring: [RecurringPayment] = [], transactions: [FinanceTransaction] = [],
                      prefs: NotificationPreferences = NotificationPreferences(), delivered: Set<String> = []) -> [PlannedNotification] {
        NotificationPlanner.plan(budgets: budgets, loans: loans, recurring: recurring, transactions: transactions, preferences: prefs, delivered: delivered, now: now, calendar: calendar)
    }

    @Test func budgetAlertsAtEightyAndOneHundredPercent() {
        let items = [BudgetProgress(category: .supermarket, spent: 85, limit: 100), BudgetProgress(category: .leisure, spent: 130, limit: 100), BudgetProgress(category: .travel, spent: 10, limit: 100)]
        let result = plan(budgets: items)
        #expect(result.count == 2)
        #expect(result.contains { $0.id.hasSuffix(".supermarket.202610.80") && $0.fireDate == nil })
        #expect(result.contains { $0.id.hasSuffix(".leisure.202610.100") })
        #expect(!result.contains { $0.body.contains(CurrencyFormatter.string(130)) })   // no amounts in notifications
    }

    @Test func eachAlertIsSentOnlyOnce() {
        let item = BudgetProgress(category: .supermarket, spent: 85, limit: 100)
        let first = plan(budgets: [item])
        #expect(plan(budgets: [item], delivered: Set(first.map(\.id))).isEmpty)
        // Going over after the 80 % alert still produces the 100 % one, and not the other way round.
        let over = BudgetProgress(category: .supermarket, spent: 120, limit: 100)
        #expect(plan(budgets: [over], delivered: Set(first.map(\.id))).count == 1)
        let hundred = plan(budgets: [over])
        #expect(plan(budgets: [item], delivered: Set(hundred.map(\.id))).isEmpty)
    }

    @Test func loanReminderIsScheduledForTheMorningBeforeAndSkipsPaidOffLoans() {
        let loan = TestSupport.loan()
        loan.nextPaymentDate = TestSupport.date(2026, 10, 20)
        let paidOff = TestSupport.loan(balance: 0)
        paidOff.nextPaymentDate = TestSupport.date(2026, 10, 20)
        let result = plan(loans: [loan, paidOff])
        #expect(result.count == 1)
        let fire = try? #require(result.first?.fireDate)
        #expect(fire.map { calendar.component(.day, from: $0) } == 19 && fire.map { calendar.component(.hour, from: $0) } == 9)
    }

    @Test func reminderInsideTheLeadWindowFiresNowAndPastDueDatesAreIgnored() {
        let tomorrow = TestSupport.loan(); tomorrow.nextPaymentDate = TestSupport.date(2026, 10, 13)
        let overdue = TestSupport.loan(); overdue.nextPaymentDate = TestSupport.date(2026, 10, 1)
        let result = plan(loans: [tomorrow, overdue])
        #expect(result.count == 1 && result.first?.fireDate == nil)
    }

    @Test func recurringPaymentsAreRemindedUnlessAlreadyPaid() {
        let rent = RecurringPayment(merchantKey: "LANDLORD", name: "Rent", amount: 800, category: .housing, dayOfMonth: 20)
        let netflix = RecurringPayment(merchantKey: "NETFLIX", name: "Netflix", amount: 17.99, category: .subscriptions, dayOfMonth: 25)
        let paid = TestSupport.tx(17.99, .expense, .subscriptions, 2026, 10, 3, merchant: "Netflix")
        let result = plan(recurring: [rent, netflix], transactions: [paid])
        // Netflix moved to next month (a November reminder); Rent is due this month.
        #expect(result.contains { $0.id.contains("recurring") && $0.body.contains("Rent") })
        let november = result.first { $0.body.contains("Netflix") }
        #expect(november?.fireDate.map { calendar.component(.month, from: $0) } == 11 || november == nil)
    }

    @Test func switchesTurnCategoriesOff() {
        let item = BudgetProgress(category: .supermarket, spent: 85, limit: 100)
        let loan = TestSupport.loan(); loan.nextPaymentDate = TestSupport.date(2026, 10, 13)
        var prefs = NotificationPreferences(); prefs.budgets = false
        #expect(plan(budgets: [item], loans: [loan], prefs: prefs).allSatisfy { $0.kind != .budget })
        prefs.budgets = true; prefs.payments = false
        #expect(plan(budgets: [item], loans: [loan], prefs: prefs).allSatisfy { $0.kind == .budget })
    }
}

// MARK: - Categorisation rules

@Suite("Advanced categorisation rules")
struct RuleTests {
    private func text(_ s: String) -> String { MerchantCatalog.tokenized(s) }

    @Test func matchModes() {
        let contains = CategoryRule(pattern: "AMAZON", category: .shopping)
        let starts = CategoryRule(pattern: "AMAZON", category: .shopping, matchMode: .startsWith)
        let exact = CategoryRule(pattern: "AMAZON", category: .shopping, matchMode: .exact)
        #expect(contains.matches(tokenizedText: text("PAGO AMAZON PRIME"), amount: -5))
        #expect(!starts.matches(tokenizedText: text("PAGO AMAZON PRIME"), amount: -5))
        #expect(starts.matches(tokenizedText: text("Amazon Prime ES"), amount: -5))
        #expect(!exact.matches(tokenizedText: text("Amazon Prime"), amount: -5))
        #expect(exact.matches(tokenizedText: text("amazon"), amount: -5))
    }

    @Test func amountRangeUsesTheMagnitude() {
        let rule = CategoryRule(pattern: "UBER", category: .transport, minAmount: 10, maxAmount: 30)
        #expect(rule.matches(tokenizedText: text("UBER TRIP"), amount: -10))
        #expect(rule.matches(tokenizedText: text("UBER TRIP"), amount: 30))
        #expect(!rule.matches(tokenizedText: text("UBER TRIP"), amount: -9.99))
        #expect(!rule.matches(tokenizedText: text("UBER TRIP"), amount: -30.01))
    }

    @Test func accountAndBankRestrictions() {
        let rule = CategoryRule(pattern: "TRANSFERENCIA", category: .savings, accountDigits: "1332", bankName: "BBVA")
        #expect(rule.matches(tokenizedText: text("TRANSFERENCIA 123"), amount: -50, account: "1332", bank: "BBVA"))
        #expect(!rule.matches(tokenizedText: text("TRANSFERENCIA 123"), amount: -50, account: "9999", bank: "BBVA"))
        #expect(!rule.matches(tokenizedText: text("TRANSFERENCIA 123"), amount: -50, account: "1332", bank: "Revolut"))
        #expect(!rule.matches(tokenizedText: text("TRANSFERENCIA 123"), amount: -50))
    }

    @Test func aRuleWithOnlyAnAmountConditionWorksAndAnEmptyRuleNeverMatches() {
        let rentLike = CategoryRule(pattern: "", category: .housing, minAmount: 700, maxAmount: 900)
        #expect(rentLike.matches(tokenizedText: text("ANYTHING"), amount: -800))
        #expect(!rentLike.matches(tokenizedText: text("ANYTHING"), amount: -50))
        let empty = CategoryRule(pattern: "", category: .other)
        #expect(!empty.hasConditions && !empty.matches(tokenizedText: text("ANYTHING"), amount: -1))
    }

    @Test func theMostSpecificRuleWins() {
        let general = CategoryRule(pattern: "AMAZON", category: .shopping)
        let specific = CategoryRule(pattern: "AMAZON", category: .subscriptions, minAmount: 4, maxAmount: 6)
        let a = TransactionCategorizer.categorize(description: "AMAZON PRIME", amount: -4.99, userRules: [general, specific])
        let b = TransactionCategorizer.categorize(description: "AMAZON PRIME", amount: -49.99, userRules: [specific, general])
        #expect(a.category == .subscriptions && a.source == .userRule)
        #expect(b.category == .shopping)
    }

    @Test func categoriserHonoursAccountAndBank() {
        let rule = CategoryRule(pattern: "", category: .savings, accountDigits: "5555")
        #expect(TransactionCategorizer.categorize(description: "XQZ", amount: -20, userRules: [rule], account: "5555").category == .savings)
        #expect(TransactionCategorizer.categorize(description: "XQZ", amount: -20, userRules: [rule], account: "1111").category == .other)
    }

    @Test func impactPreviewCountsWhatWouldChange() {
        let a = TestSupport.tx(12, .expense, .other, 2026, 9, 1, merchant: "Amazon Prime")
        let b = TestSupport.tx(60, .expense, .shopping, 2026, 9, 2, merchant: "Amazon")
        let c = TestSupport.tx(200, .expense, .other, 2026, 9, 3, merchant: "Amazon")
        let d = TestSupport.tx(12, .expense, .other, 2026, 9, 4, transfer: true, merchant: "Amazon")
        let result = RuleImpact.evaluate(CategoryRule(pattern: "AMAZON", category: .shopping, maxAmount: 100), in: [a, b, c, d])
        #expect(result.matching == 2 && result.wouldChange == 1)      // transfers never count; 200 is out of range
        #expect(RuleImpact.apply(CategoryRule(pattern: "AMAZON", category: .shopping, maxAmount: 100), to: [a, b, c, d]) == 1)
        #expect(a.category == .shopping && c.category == .other)
    }

    @Test func storedRulesBecomeCategoryRulesUnlessDisabled() throws {
        let stored = MerchantCategoryRule(merchantPattern: "Amazon", category: .shopping)
        stored.minAmount = 5; stored.accountDigits = "1332"
        #expect(stored.asCategoryRule == CategoryRule(pattern: "AMAZON", category: .shopping, minAmount: 5, accountDigits: "1332"))
        stored.isEnabled = false
        #expect(stored.asCategoryRule == nil)
    }

    @Test func importAppliesRulesWithTheAccountOfTheStatement() throws {
        let csv = """
        IBAN;ES91 2100 0418 4502 0005 1332

        Fecha;Concepto;Importe
        02/09/2026;XQZ PAGO;-20,00
        03/09/2026;XQZ PAGO;-250,00
        """
        var options = ParseOptions()
        options.userRules = [CategoryRule(pattern: "XQZ", category: .leisure, maxAmount: 100, accountDigits: "1332")]
        let result = try Fixtures.parse(csv, options: options).result.transactions.sorted { $0.date < $1.date }
        #expect(result[0].category == .leisure && result[0].categorySource == .userRule)
        #expect(result[1].category != .leisure)
    }
}

// MARK: - Splits & tags

@Suite("Splits and tags")
struct SplitTagTests {
    @Test func tagsAreNormalisedAndDeduplicated() {
        #expect(TagList.parse(" #Vacaciones 2026 ,vacaciones 2026,, Casa  Nueva ") == ["vacaciones 2026", "casa nueva"])
        #expect(TagList.join(["A", "a ", "b"]) == "a,b")
        #expect(TagList.parse("").isEmpty)
    }

    @Test func mainCategoryKeepsTheRemainder() {
        let tx = TestSupport.tx(100, .expense, .supermarket)
        #expect(tx.categoryParts == [CategoryPart(category: .supermarket, amount: 100)])
        tx.splits = [TransactionSplit(category: .housing, amount: 30), TransactionSplit(category: .housing, amount: 10), TransactionSplit(category: .health, amount: 5)]
        #expect(tx.categoryParts == [CategoryPart(category: .supermarket, amount: 55), CategoryPart(category: .housing, amount: 40), CategoryPart(category: .health, amount: 5)])
        #expect(tx.categoryParts.reduce(0) { $0 + $1.amount } == 100)
        #expect(tx.isSplit)
    }

    @Test func invalidSplitsAreIgnoredSoTotalsNeverBreak() {
        let tx = TestSupport.tx(100, .expense, .supermarket)
        tx.splits = [TransactionSplit(category: .housing, amount: 100)]            // leaves nothing
        #expect(!tx.isSplit && tx.categoryParts == [CategoryPart(category: .supermarket, amount: 100)])
        tx.splits = [TransactionSplit(category: .housing, amount: -5), TransactionSplit(category: .health, amount: 0)]
        #expect(!tx.isSplit)
        tx.splitsJSON = "not json"
        #expect(tx.splits.isEmpty)
    }

    @Test func analyticsCountEachPartInItsOwnCategory() {
        let month = TestSupport.date(2026, 9, 15)
        let split = TestSupport.tx(100, .expense, .supermarket, 2026, 9, 3)
        split.splits = [TransactionSplit(category: .housing, amount: 40)]
        let plain = TestSupport.tx(20, .expense, .supermarket, 2026, 9, 4)
        let all = [split, plain]

        let categories = FinanceAnalytics.expensesByCategory(all, month: month)
        #expect(categories.first { $0.category == .supermarket }?.amount == 80)
        #expect(categories.first { $0.category == .housing }?.amount == 40)
        #expect(FinanceAnalytics.monthlyExpenses(all, month: month) == 120)          // total unchanged

        let budget = Budget(category: .housing, monthlyLimit: 100, month: TestSupport.date(2026, 9, 1))
        let progress = FinanceAnalytics.budgetProgress(budgets: [budget], transactions: all, month: month)
        #expect(progress.first?.spent == 40)
        #expect(FinanceAnalytics.averageDailySpend(all, month: month, asOf: TestSupport.date(2026, 9, 10), categories: [.housing]) == 4)
    }

    @Test func filterByTagCategoryPartAndSearch() {
        let a = TestSupport.tx(10, .expense, .supermarket, 2026, 9, 3, merchant: "Shop"); a.tags = ["japan"]
        let b = TestSupport.tx(20, .expense, .transport, 2026, 9, 4, merchant: "Taxi"); b.tags = ["japan", "work"]
        let c = TestSupport.tx(30, .expense, .supermarket, 2026, 9, 5, merchant: "Other")
        c.splits = [TransactionSplit(category: .health, amount: 5)]
        let all = [a, b, c]
        var filter = TransactionFilter(month: TestSupport.date(2026, 9, 1))
        filter.tag = "japan"
        #expect(filter.apply(to: all).count == 2)
        filter.tag = nil; filter.category = .health
        #expect(filter.apply(to: all) == [c])                                       // found through its split
        filter.category = nil; filter.search = "work"
        #expect(filter.apply(to: all) == [b])

        let totals = TagAnalytics.totals(all)
        #expect(totals.first?.tag == "japan" && totals.first?.expenses == 30 && totals.first?.count == 2)
        #expect(TagAnalytics.allTags(all) == ["japan", "work"])
    }

    @Test func draftValidatesSplitsAndWritesThemToTheTransaction() throws {
        var draft = TransactionDraft()
        draft.amountText = "100"; draft.category = .supermarket; draft.merchant = "Carrefour"
        draft.tagsText = "Casa Nueva, hogar"
        #expect(draft.isValid && draft.splitProblem == nil)

        draft.splits = [.init(category: .housing, amountText: "30")]
        #expect(draft.isValid && draft.splitRemainder == 70)
        draft.splits = [.init(category: .housing, amountText: "100")]
        #expect(!draft.isValid && draft.splitProblem != nil)
        draft.splits = [.init(category: .housing, amountText: "")]
        #expect(!draft.isValid)
        draft.splits = [.init(category: .housing, amountText: "30"), .init(category: .health, amountText: "20,50")]

        let tx = try #require(draft.makeTransaction())
        #expect(tx.tags == ["casa nueva", "hogar"])
        #expect(tx.categoryParts == [CategoryPart(category: .supermarket, amount: 49.5), CategoryPart(category: .housing, amount: 30), CategoryPart(category: .health, amount: 20.5)])

        // Editing round-trips, and switching the type drops splits (their categories would no longer apply).
        var edited = TransactionDraft(tx)
        #expect(edited.tagsText == "casa nueva, hogar" && edited.splits.count == 2)
        edited.setType(.income)
        #expect(edited.splits.isEmpty)
    }
}

// MARK: - Multi-currency

@Suite("Multi-currency")
struct MultiCurrencyTests {
    @Test func draftConvertsForeignAmountsWithTheRate() throws {
        let defaults = StoreTestSupport.defaults()
        var draft = TransactionDraft()
        draft.currencyCode = "USD"
        draft.amountText = "60"
        #expect(!draft.isValid)                                                     // a foreign amount needs a rate
        draft.fxRateText = "0,9"
        #expect(draft.isValid && draft.parsedAmount == 54 && draft.enteredAmount == 60)
        draft.fxRateText = "0"
        #expect(!draft.isValid)

        draft.fxRateText = "0.91"
        let tx = try #require(draft.makeTransaction())
        #expect(tx.amount == 54.6 && tx.originalAmount == 60 && tx.originalCurrencyCode == "USD" && tx.fxRateToBase == 0.91 && tx.hasForeignCurrency)
        var again = TransactionDraft(tx)
        #expect(again.currencyCode == "USD" && again.enteredAmount == 60 && again.parsedAmount == 54.6)

        // Back to the base currency clears the foreign data.
        again.currencyCode = AppPreferences.currencyCode
        again.apply(to: tx)
        #expect(!tx.hasForeignCurrency && tx.amount == 60)
        _ = defaults
    }

    @Test func ratesAreRememberedPerBaseCurrency() {
        let defaults = StoreTestSupport.defaults()
        ExchangeRates.remember(0.92, for: "usd", base: "EUR", defaults: defaults)
        ExchangeRates.remember(1.1, for: "EUR", base: "EUR", defaults: defaults)    // the base itself is never stored
        ExchangeRates.remember(-3, for: "GBP", base: "EUR", defaults: defaults)     // nonsense is ignored
        #expect(ExchangeRates.rate(for: "USD", base: "EUR", defaults: defaults) == 0.92)
        #expect(ExchangeRates.rate(for: "EUR", base: "EUR", defaults: defaults) == 1)
        #expect(ExchangeRates.rate(for: "GBP", base: "EUR", defaults: defaults) == nil)
        #expect(ExchangeRates.rate(for: "USD", base: "GBP", defaults: defaults) == nil)
        #expect(ExchangeRates.choices(base: "EUR", defaults: defaults).first == "EUR")
    }

    private let revolut = """
    Type,Product,Started Date,Completed Date,Description,Amount,Fee,Currency,State,Balance
    CARD_PAYMENT,Current,2026-09-06 12:30:00,2026-09-07 08:00:00,Uber,-12.80,0.00,EUR,COMPLETED,287.20
    CARD_PAYMENT,Current,2026-09-08 09:00:00,2026-09-08 09:00:05,Amazon US,-60.00,0.00,USD,COMPLETED,230.00
    CARD_PAYMENT,Current,2026-09-09 09:00:00,2026-09-09 09:00:05,Hotel Tokyo,-200.00,0.00,JPY,COMPLETED,200.00
    """

    @Test func foreignRowsStayAtFaceValueAndAreFlaggedWithoutARate() throws {
        let rows = try Fixtures.parse(revolut, bank: "Revolut").result.transactions.sorted { $0.date < $1.date }
        #expect(rows[0].originalCurrencyCode == nil && !rows[0].needsFXRate)
        #expect(rows[1].originalCurrencyCode == "USD" && rows[1].originalAmount == -60 && rows[1].needsFXRate && rows[1].amount == -60)
        #expect(rows[2].originalCurrencyCode == "JPY" && rows[2].needsFXRate)
    }

    @Test func knownRatesConvertAtImportTime() throws {
        var options = ParseOptions()
        options.baseCurrency = "EUR"
        options.fxRates = ["USD": 0.9, "JPY": 0.006]
        let rows = try Fixtures.parse(revolut, bank: "Revolut", options: options).result.transactions.sorted { $0.date < $1.date }
        #expect(rows[1].amount == -54 && rows[1].fxRate == 0.9 && !rows[1].needsFXRate && rows[1].type == .expense)
        #expect(rows[2].amount == -1.2)
        #expect(rows[0].amount == -12.8)
    }

    @Test func theFingerprintDoesNotDependOnTheRate() throws {
        var withRate = ParseOptions(); withRate.fxRates = ["USD": 0.9]
        var otherRate = ParseOptions(); otherRate.fxRates = ["USD": 0.5]
        let a = try Fixtures.parse(revolut, bank: "Revolut", options: withRate).result.transactions.map(\.fingerprint).sorted()
        let b = try Fixtures.parse(revolut, bank: "Revolut", options: otherRate).result.transactions.map(\.fingerprint).sorted()
        let c = try Fixtures.parse(revolut, bank: "Revolut").result.transactions.map(\.fingerprint).sorted()
        #expect(a == b && b == c)
    }

    @Test func commitStoresTheOriginalAmountAndRate() throws {
        var options = ParseOptions(); options.fxRates = ["USD": 0.9]
        let rows = try Fixtures.parse(revolut, bank: "Revolut", options: options).result.transactions.filter { $0.originalCurrencyCode == "USD" }
        let store = try StoreTestSupport.memory()
        _ = try ImportCommitService.commit(rows, learnedRules: [], in: store.context)
        let tx = try #require(try store.context.fetch(FetchDescriptor<FinanceTransaction>()).first)
        #expect(tx.amount == 54 && tx.originalAmount == 60 && tx.originalCurrencyCode == "USD" && tx.fxRateToBase == 0.9)
    }
}

// MARK: - App lock

private struct FakeAuthenticator: LocalAuthenticating {
    var canAuthenticate = true
    var succeeds = true
    func authenticate(reason: String) async -> Bool { succeeds }
}

@MainActor
@Suite("App lock")
struct AppLockTests {
    final class Clock { var now = TestSupport.date(2026, 10, 5); func advance(_ s: TimeInterval) { now = now.addingTimeInterval(s) } }

    private func controller(enabled: Bool, timeout: Int = 60, auth: FakeAuthenticator = FakeAuthenticator(), clock: Clock = Clock()) -> (AppLockController, Clock, UserDefaults) {
        let defaults = StoreTestSupport.defaults()
        defaults.set(enabled, forKey: AppLockController.enabledKey)
        defaults.set(timeout, forKey: AppLockController.timeoutKey)
        return (AppLockController(authenticator: auth, defaults: defaults, clock: { clock.now }), clock, defaults)
    }

    @Test func policy() {
        let t = TestSupport.date(2026, 10, 5)
        #expect(!AppLockPolicy.shouldLock(resignedAt: nil, now: t, timeout: 0))
        #expect(AppLockPolicy.shouldLock(resignedAt: t, now: t, timeout: 0))
        #expect(!AppLockPolicy.shouldLock(resignedAt: t, now: t.addingTimeInterval(59), timeout: 60))
        #expect(AppLockPolicy.shouldLock(resignedAt: t, now: t.addingTimeInterval(60), timeout: 60))
    }

    @Test func disabledLockNeverLocks() {
        let (lock, clock, _) = controller(enabled: false)
        #expect(!lock.isLocked)
        lock.appResigned(); clock.advance(10_000); lock.appBecameActive(); lock.lockNow()
        #expect(!lock.isLocked)
    }

    @Test func startsLockedAndUnlocksWithAuthentication() async {
        let (lock, _, _) = controller(enabled: true)
        #expect(lock.isLocked)
        await lock.unlock()
        #expect(!lock.isLocked && !lock.failed)
    }

    @Test func failedAuthenticationKeepsItLocked() async {
        let (lock, _, _) = controller(enabled: true, auth: FakeAuthenticator(succeeds: false))
        await lock.unlock()
        #expect(lock.isLocked && lock.failed)
    }

    @Test func locksAfterTheTimeoutOnly() async {
        let (lock, clock, _) = controller(enabled: true, timeout: 300)
        await lock.unlock()
        lock.appResigned(); clock.advance(120); lock.appBecameActive()
        #expect(!lock.isLocked)
        lock.appResigned(); clock.advance(301); lock.appBecameActive()
        #expect(lock.isLocked)
    }

    @Test func immediateTimeoutLocksOnReturn() async {
        let (lock, _, _) = controller(enabled: true, timeout: 0)
        await lock.unlock()
        lock.appResigned(); lock.appBecameActive()
        #expect(lock.isLocked)
    }

    @Test func enablingRequiresAuthenticationAndCapability() async {
        let (denied, _, deniedDefaults) = controller(enabled: false, auth: FakeAuthenticator(succeeds: false))
        #expect(await denied.setEnabled(true) == false && !denied.isEnabled && !deniedDefaults.bool(forKey: AppLockController.enabledKey))
        let (incapable, _, _) = controller(enabled: false, auth: FakeAuthenticator(canAuthenticate: false))
        #expect(await incapable.setEnabled(true) == false)

        let (ok, _, defaults) = controller(enabled: false)
        #expect(await ok.setEnabled(true) && ok.isEnabled && !ok.isLocked && defaults.bool(forKey: AppLockController.enabledKey))
        #expect(await ok.setEnabled(false) && !ok.isEnabled)
    }

    @Test func lockNowLocksWhenEnabled() async {
        let (lock, _, _) = controller(enabled: true)
        await lock.unlock()
        lock.lockNow()
        #expect(lock.isLocked)
    }
}
