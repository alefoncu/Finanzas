import SwiftUI

/// Fast one-by-one correction of low-confidence movements.
struct CategoryReviewView: View {
    @Bindable var model: ImportViewModel
    @State private var always = false
    @State private var index = 0

    private let quick: [FinanceCategory] = [.housing, .supermarket, .eatingOut, .transport, .shopping, .leisure, .health, .subscriptions, .transfers, .other]

    var body: some View {
        let queue = model.reviewQueue
        if queue.isEmpty {
            VStack(spacing: 16) {
                Spacer()
                Image(systemName: "checkmark.seal.fill").font(.system(size: 44)).foregroundStyle(AppTheme.positive)
                Text(loc("Everything is reviewed")).font(.title3.weight(.semibold))
                Button(loc("Back to preview")) { model.step = .preview }.buttonStyle(CompactPrimaryButtonStyle()).tint(AppTheme.accent)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else {
            let tx = queue[min(index, queue.count - 1)]
            VStack(spacing: 22) {
                Text(loc("%d left to review", queue.count)).eyebrowStyle()
                FinanceCard {
                    VStack(spacing: 8) {
                        Text(tx.originalDescription).font(.headline.monospaced()).foregroundStyle(AppTheme.textPrimary).multilineTextAlignment(.center)
                        Text(CurrencyFormatter.string(tx.amount, signed: true)).font(AppTheme.amountFont(.largeTitle)).foregroundStyle(tx.amount > 0 ? AppTheme.positive : AppTheme.textPrimary)
                        Text(DateFormat.full(tx.date)).font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                        if let reason = tx.categoryReason { Text(reason).font(.caption).foregroundStyle(AppTheme.textSecondary) }
                    }
                    .frame(maxWidth: .infinity)
                }
                Text(loc("What is this?")).font(.title3.weight(.semibold))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                    ForEach(choices(for: tx)) { category in
                        Button { choose(tx, category) } label: {
                            Label(category.displayName, systemImage: category.symbolName)
                                .frame(maxWidth: .infinity, minHeight: 40)
                        }
                        .buttonStyle(SecondaryButtonStyle())
                    }
                }
                if tx.amount > 0 {
                    Menu {
                        ForEach(FinanceCategory.refundCategories) { category in
                            Button { choose(tx, category) } label: { Label(category.displayName, systemImage: category.symbolName) }
                        }
                    } label: {
                        Label(loc("It's a refund of a purchase…"), systemImage: "arrow.uturn.backward")
                    }
                    .menuStyle(.button).buttonStyle(SecondaryButtonStyle())
                }
                Button { model.setTransfer(tx.id, true) } label: {
                    Label(loc("It's a transfer between my own accounts"), systemImage: "arrow.left.arrow.right")
                }
                .buttonStyle(SecondaryButtonStyle())
                Toggle(loc("Always classify similar movements this way"), isOn: $always).toggleStyle(.checkbox)
                HStack {
                    Button(loc("Keep as is")) { model.markReviewed(tx.id) }.buttonStyle(.borderless)
                    Spacer()
                    Button(loc("Back to preview")) { model.step = .preview }.buttonStyle(.borderless)
                }
                Spacer()
            }
            .padding(28)
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
    }

    /// Money coming in is income (or a refund to a spending category), so it gets those choices, not spending ones.
    private func choices(for tx: ImportedTransaction) -> [FinanceCategory] {
        tx.amount > 0 ? FinanceCategory.incomeCategories : quick
    }

    private func choose(_ tx: ImportedTransaction, _ category: FinanceCategory) {
        model.setCategory(tx.id, category, always: always)
        always = false
    }
}
