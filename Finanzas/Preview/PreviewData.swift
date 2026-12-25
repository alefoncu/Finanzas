#if DEBUG
import Foundation
import SwiftData

/// Realistic Spanish sample data for SwiftUI previews and tests of the UI only.
/// Compiled out of release builds so it can never leak into production data.
@MainActor
enum PreviewData {

    static func container(populated: Bool = true) -> ModelContainer {
        // swiftlint:disable:next force_try
        let container = try! SchemaRegistry.makeContainer(inMemory: true)
        if populated { populate(container.mainContext) }
        return container
    }

    static func populate(_ context: ModelContext, now: Date = Date(), calendar: Calendar = .current) {
        if CommandLine.arguments.contains("-seedEmpty") { return }     // review the empty states
        let monthStart = calendar.startOfMonth(for: now)
        func day(_ d: Int, monthsAgo: Int = 0) -> Date {
            let base = calendar.addingMonths(-monthsAgo, to: monthStart)
            return calendar.date(byAdding: .day, value: d - 1, to: base) ?? base
        }
        func add(_ title: String, _ amount: Double, _ category: FinanceCategory, _ type: TransactionType = .expense, day d: Int, monthsAgo: Int = 0, source: TransactionSource = .manual) {
            context.insert(FinanceTransaction(
                amount: amount, date: day(d, monthsAgo: monthsAgo), note: "", category: category, type: type,
                originalDescription: title.uppercased(), merchantName: title, source: source,
                accountIdentifier: source == .bankImport ? "4827" : nil
            ))
        }

        // Current month: income 2,850 / expenses 1,420.
        add("Nómina", 2850, .salary, .income, day: 1, source: .bankImport)
        add("Alquiler", 650, .housing, day: 2, source: .bankImport)
        add("Mercadona", 245.60, .supermarket, day: 4, source: .bankImport)
        add("Uber", 38.40, .transport, day: 5)
        add("Netflix", 17.99, .subscriptions, day: 6, source: .bankImport)
        add("Spotify", 10.99, .subscriptions, day: 7, source: .bankImport)
        add("Zara", 89.90, .clothing, day: 9)
        add("Restaurante La Barca", 64.50, .eatingOut, day: 11)
        add("Farmacia", 22.40, .health, day: 12)
        add("Repsol", 60, .transport, day: 14)
        add("Amazon", 52.30, .shopping, day: 16)
        add("Renfe", 36.50, .transport, day: 18)
        add("iCloud", 2.99, .subscriptions, day: 20, source: .bankImport)
        add("Concierto", 128.43, .leisure, day: 22)

        // Previous five months.
        for ago in 1...5 {
            let bump = Double(ago * 17 % 60)
            add("Nómina", 2850, .salary, .income, day: 1, monthsAgo: ago, source: .bankImport)
            add("Alquiler", 650, .housing, day: 2, monthsAgo: ago, source: .bankImport)
            add("Mercadona", 210 + bump, .supermarket, day: 5, monthsAgo: ago, source: .bankImport)
            add("Netflix", 17.99, .subscriptions, day: 6, monthsAgo: ago, source: .bankImport)
            add("Spotify", 10.99, .subscriptions, day: 7, monthsAgo: ago, source: .bankImport)
            add("Restaurante", 80 + bump, .eatingOut, day: 12, monthsAgo: ago)
            add("Repsol", 55 + bump / 2, .transport, day: 15, monthsAgo: ago)
            add("Amazon", 40 + bump, .shopping, day: 19, monthsAgo: ago)
            add("Ocio", 90 + bump, .leisure, day: 23, monthsAgo: ago)
        }

        for (category, limit) in [(FinanceCategory.supermarket, 300.0), (.eatingOut, 150), (.leisure, 120), (.transport, 140), (.shopping, 100)] {
            context.insert(Budget(category: category, monthlyLimit: limit, month: calendar.addingMonths(-5, to: monthStart)))
        }

        // Loans.
        let car = Loan(
            name: "Car loan", lender: "Santander Consumer", originalPrincipal: 14_000, currentBalance: 6_400,
            annualInterestRate: 3.49, monthlyPayment: 364, startDate: calendar.addingMonths(-26, to: monthStart),
            termMonths: 48, nextPaymentDate: calendar.date(byAdding: .day, value: 4, to: now) ?? now
        )
        let personal = Loan(
            name: "Personal loan", lender: "BBVA", originalPrincipal: 4_000, currentBalance: 2_560,
            annualInterestRate: 6.9, monthlyPayment: 140, startDate: calendar.addingMonths(-10, to: monthStart),
            termMonths: 30, nextPaymentDate: calendar.date(byAdding: .day, value: 12, to: now) ?? now
        )
        context.insert(car); context.insert(personal)
        var balance = car.currentBalance + 364 * 3
        for ago in (1...3).reversed() {
            let split = LoanAnalytics.splitPayment(balance: balance, annualPercent: car.annualInterestRate, payment: 364)
            balance -= split.principal
            context.insert(LoanPayment(loanID: car.id, date: calendar.addingMonths(-ago, to: now), amount: 364, principalAmount: split.principal, interestAmount: split.interest, isExtraPayment: false, balanceAfter: balance))
        }

        // Investments.
        let aapl = InvestmentPosition(symbol: "AAPL", name: "Apple", assetType: .stock, quantity: 30, averagePurchasePrice: 150, currentPrice: 235, currencyCode: "USD", averageFXRateToEUR: 0.92, currentFXRateToEUR: 0.86)
        let msft = InvestmentPosition(symbol: "MSFT", name: "Microsoft", assetType: .stock, quantity: 15, averagePurchasePrice: 340, currentPrice: 480, currencyCode: "USD", averageFXRateToEUR: 0.91, currentFXRateToEUR: 0.86)
        let vwce = InvestmentPosition(symbol: "VWCE", name: "Vanguard FTSE All-World", assetType: .etf, quantity: 235, averagePurchasePrice: 108.5, currentPrice: 128.06, currencyCode: "EUR")
        for position in [aapl, msft, vwce] {
            context.insert(position)
            context.insert(InvestmentTransaction(positionID: position.id, symbol: position.symbol, date: calendar.addingMonths(-14, to: now), type: .buy, quantity: position.quantity, price: position.averagePurchasePrice, currencyCode: position.currencyCode, fxRateToEUR: position.averageFXRateToEUR))
            for (months, factor) in [(9, 1.04), (5, 1.1), (2, 1.17)] {
                context.insert(PriceEntry(symbol: position.symbol, date: calendar.addingMonths(-months, to: now), price: position.averagePurchasePrice * factor, fxRateToEUR: position.currentFXRateToEUR))
            }
        }

        // Goals and fixed expenses, so every screen has content to review.
        let trip = SavingsGoal(name: "Viaje a Japón", targetAmount: 3_500, targetDate: calendar.addingMonths(8, to: now), symbolName: "airplane", startingAmount: 900)
        let emergency = SavingsGoal(name: "Fondo de emergencia", targetAmount: 6_000, symbolName: "umbrella", startingAmount: 2_200)
        for goal in [trip, emergency] {
            context.insert(goal)
            for ago in 0...3 {
                context.insert(GoalContribution(goalID: goal.id, amount: 150, date: calendar.addingMonths(-ago, to: now)))
            }
        }
        for (name, amount, category, day) in [("Alquiler", 650.0, FinanceCategory.housing, 2), ("Netflix", 17.99, .subscriptions, 6),
                                              ("Spotify", 10.99, .subscriptions, 7), ("iCloud", 2.99, .subscriptions, 20),
                                              ("Gimnasio", 34.90, .health, 28)] {
            context.insert(RecurringPayment(merchantKey: TransactionFingerprint.normalize(name), name: name, amount: amount, category: category, dayOfMonth: day))
        }

        context.insert(MerchantCategoryRule(merchantPattern: "El Corte Inglés", category: .clothing))
        if CommandLine.arguments.contains("-seedStress") { stress(context) }
        try? context.save()
    }

    /// `-seedStress`: very long names and seven-figure amounts, to review layouts where they break first.
    private static func stress(_ context: ModelContext) {
        try? context.save()
        for tx in (try? context.fetch(FetchDescriptor<FinanceTransaction>())) ?? [] {
            tx.amount *= 1_000
            tx.merchantName = (tx.merchantName ?? "") + " Internacional de Distribución y Servicios Mediterráneos"
        }
        for loan in (try? context.fetch(FetchDescriptor<Loan>())) ?? [] {
            loan.name += " para la reforma integral de la vivienda habitual"
            loan.lender += " Establecimiento Financiero de Crédito"
            loan.originalPrincipal *= 300; loan.currentBalance *= 300; loan.monthlyPayment *= 300
        }
        for position in (try? context.fetch(FetchDescriptor<InvestmentPosition>())) ?? [] {
            position.name += " Accumulating UCITS Shares Class"
            position.quantity *= 100
        }
        for goal in (try? context.fetch(FetchDescriptor<SavingsGoal>())) ?? [] {
            goal.name += " con toda la familia durante el verano"
            goal.targetAmount *= 1_000; goal.startingAmount *= 1_000
        }
        for payment in (try? context.fetch(FetchDescriptor<RecurringPayment>())) ?? [] {
            payment.name += " — cuota premium familiar anual"
            payment.amount *= 1_000
        }
        for budget in (try? context.fetch(FetchDescriptor<Budget>())) ?? [] { budget.monthlyLimit *= 1_000 }
    }
}
#endif
