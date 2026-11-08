import SwiftUI
import SwiftData

struct BudgetDetailView: View {
    let progress: BudgetProgress
    let month: Date
    @Query private var budgets: [Budget]
    @Query(sort: \FinanceTransaction.date, order: .reverse) private var transactions: [FinanceTransaction]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showEdit = false
    @State private var confirmRemove = false

    private var items: [FinanceTransaction] {
        FinanceAnalytics.budgetTransactions(transactions, category: progress.category, month: month)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(progress.category.displayName).font(.headline)
                Spacer()
                Button(loc("Edit limit")) { showEdit = true }
                Button(role: .destructive) { confirmRemove = true } label: { Text(loc("Remove budget")) }
                Button(loc("Done")) { dismiss() }.keyboardShortcut(.defaultAction).buttonStyle(CompactPrimaryButtonStyle())
            }
            .padding(20)
            ScrollView {
                VStack(spacing: 16) {
                    FinanceCard {
                        VStack(alignment: .leading, spacing: 12) {
                            BudgetRow(progress: progress, pace: Calendar.current.isDate(month, equalTo: Date(), toGranularity: .month) ? BudgetPace.elapsedFraction(now: month) : nil)
                            HStack {
                                stat(loc("Spent"), progress.spent)
                                Spacer()
                                stat(loc("Limit"), progress.limit)
                                if progress.carriedOver > 0.005 { Spacer(); stat(loc("Carried over"), progress.carriedOver) }
                                Spacer()
                                stat(progress.isOver ? loc("Over") : loc("Remaining"), abs(progress.remaining))
                            }
                        }
                    }
                    FinanceCard(padding: 8) {
                        VStack(spacing: 0) {
                            if items.isEmpty {
                                Text(loc("No expenses recorded this month.")).foregroundStyle(AppTheme.textSecondary).padding()
                            }
                            ForEach(items) { TransactionRow(transaction: $0).padding(10) }
                        }
                    }
                }
                .padding(20)
            }
        }
        .sheetFrame(width: 520, height: 560)
        .confirmationDialog(loc("Remove this budget?"), isPresented: $confirmRemove) {
            Button(loc("Remove budget"), role: .destructive) {
                BudgetEditing.remove(category: progress.category, from: month, existing: budgets, context: context)
                if context.saveOrRollback("budgets") { dismiss() }
            }
        } message: { Text(loc("Spending in this category stays; only its monthly limit is removed.")) }
        .sheet(isPresented: $showEdit) { AddBudgetView(existing: budgets, preselected: progress.category, onSave: { dismiss() }) }
    }

    private func stat(_ title: String, _ amount: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).eyebrowStyle()
            CurrencyText(amount: amount, font: .headline.monospacedDigit())
        }
    }
}
