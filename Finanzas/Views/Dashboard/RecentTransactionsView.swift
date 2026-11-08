import SwiftUI

/// A short activity list with enough width to read the movement descriptions.
struct RecentTransactionsView: View {
    let transactions: [FinanceTransaction]
    var title = loc("Recent transactions")
    var limit = 5
    var onSeeAll: () -> Void

    var body: some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(title).font(.headline).foregroundStyle(AppTheme.textPrimary)
                    Spacer()
                    Button(loc("See all movements"), action: onSeeAll).buttonStyle(SecondaryButtonStyle()).controlSize(.small)
                }
                if transactions.isEmpty {
                    Text(loc("No transactions this month.")).font(.subheadline).foregroundStyle(AppTheme.textSecondary).padding(.vertical, 16)
                }
                VStack(spacing: 0) {
                    let shown = Array(transactions.prefix(limit))
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, tx in
                        NavigationLink(value: tx) { TransactionRow(transaction: tx, showTags: false).padding(.vertical, 8) }
                            .buttonStyle(.plain)
                        if index < shown.count - 1 { Divider().overlay(AppTheme.separator) }
                    }
                }
            }
        }
    }
}
