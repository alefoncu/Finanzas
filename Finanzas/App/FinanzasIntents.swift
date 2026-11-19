import AppIntents
import SwiftData

/// Lets Shortcuts, Spotlight and Siri use a few actions. Everything runs inside the app, on this Mac.
/// While the app lock is on and the app is locked, no figures are read out and nothing is written.
enum IntentCategory: String, AppEnum {
    case housing, supermarket, eatingOut, transport, health, subscriptions, clothing
    case leisure, travel, shopping, education, insurance, other

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Category"
    static let caseDisplayRepresentations: [IntentCategory: DisplayRepresentation] = [
        .housing: "Housing", .supermarket: "Supermarket", .eatingOut: "Eating out", .transport: "Transport",
        .health: "Health", .subscriptions: "Subscriptions", .clothing: "Clothing", .leisure: "Leisure",
        .travel: "Travel", .shopping: "Shopping", .education: "Education", .insurance: "Insurance", .other: "Other"
    ]

    var financeCategory: FinanceCategory { FinanceCategory(rawValue: rawValue) ?? .other }
}

enum FinanzasIntentError: Error, CustomLocalizedStringResourceConvertible {
    case locked, unavailable, invalidAmount

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .locked: return "Finanzas is locked. Unlock it in the app first."
        case .unavailable: return "Your data could not be opened."
        case .invalidAmount: return "Enter an amount greater than zero."
        }
    }
}

struct SafeToSpendTodayIntent: AppIntent {
    static let title: LocalizedStringResource = "How much can I spend today?"
    static let description = IntentDescription("Says how much you can spend today, using only your data stored on this Mac.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard !SharedStore.lock.isLocked else { throw FinanzasIntentError.locked }
        guard let container = SharedStore.container,
              let result = MonthSummaryService.snapshot(in: container.mainContext)?.safeToSpend else { throw FinanzasIntentError.unavailable }
        if CurrencyFormatter.amountsHidden {
            return .result(dialog: IntentDialog(stringLiteral: loc("Amounts are hidden. Turn off Hide amounts to hear the summary.")))
        }
        let text = SpokenSummary.text(perDay: result.perDay, remainingDays: result.remainingDays,
                                      projectedEnd: result.projectedEndBalance, overCommitted: result.isOverCommitted)
        return .result(dialog: IntentDialog(stringLiteral: text))
    }
}

struct AddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Add an expense"
    static let description = IntentDescription("Records an expense in Finanzas. It is stored locally and never sent anywhere.")

    @Parameter(title: "Amount") var amount: Double
    @Parameter(title: "Note") var note: String?
    @Parameter(title: "Category", default: .other) var category: IntentCategory

    static var parameterSummary: some ParameterSummary {
        Summary("Add an expense of \(\.$amount) in \(\.$category)") { \.$note }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard !SharedStore.lock.isLocked else { throw FinanzasIntentError.locked }
        guard let container = SharedStore.container else { throw FinanzasIntentError.unavailable }
        guard amount.isFinite, amount > 0 else { throw FinanzasIntentError.invalidAmount }
        guard MonthSummaryService.addExpense(amount: amount, note: note ?? "", category: category.financeCategory, in: container.mainContext) else {
            throw FinanzasIntentError.unavailable
        }
        let shown = CurrencyFormatter.shown(amount)
        return .result(dialog: IntentDialog(stringLiteral: loc("Expense of %@ recorded in %@.", shown, category.financeCategory.displayName)))
    }
}

struct FinanzasShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SafeToSpendTodayIntent(),
                    phrases: ["How much can I spend today in \(.applicationName)", "Safe to spend in \(.applicationName)"],
                    shortTitle: "Safe to spend", systemImageName: "sun.max")
        AppShortcut(intent: AddExpenseIntent(),
                    phrases: ["Add an expense in \(.applicationName)"],
                    shortTitle: "Add expense", systemImageName: "plus.circle")
    }
}
