import SwiftUI

struct TransactionRow: View {
    let transaction: FinanceTransaction
    var showAccount = false
    var showTags = true
    var ledgerLayout = false
    var wideLayout = false

    var body: some View {
        Group {
            if ledgerLayout { ledgerRow } else { standardRow }
        }
        .contentShape(Rectangle())
        .hoverHighlight()
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var standardRow: some View {
        HStack(spacing: 14) {
            if transaction.isInternalTransfer {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.system(size: 17, weight: .semibold)).foregroundStyle(AppTheme.textSecondary)
                    .frame(width: 40, height: 40).background(AppTheme.cardSecondary, in: .circle).accessibilityHidden(true)
            } else {
                CategoryIcon(category: transaction.category)
            }
            VStack(alignment: .leading, spacing: 3) {
                if transaction.hasAllocatedMonth {
                    Text(loc("Budget month: %@", DateFormat.monthYear(transaction.accountingDate())))
                        .font(.caption).foregroundStyle(AppTheme.accent)
                }
                Text(transaction.displayTitle)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppTheme.textPrimary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .help(transaction.displayTitle)
                HStack(spacing: 6) {
                    Text(DateFormat.dayMonth(transaction.date))
                    Text("·")
                    Text(transaction.isInternalTransfer ? loc("Transfer between my accounts") : transaction.category.displayName)
                    if transaction.isSplit { Image(systemName: "square.split.2x1").accessibilityHidden(true) }
                    if transaction.hasForeignCurrency { Text("·"); Text(CurrencyFormatter.shown(transaction.originalAmount, code: transaction.originalCurrencyCode)) }
                    if let bank = transaction.bankName { Text("·"); Text(bank) }
                    if showTags, let tag = transaction.tags.first { Text("·"); Text("#\(tag)") }
                    if showAccount, let account = AccountMask.display(transaction.accountIdentifier) {
                        Text("·")
                        Text(account)
                    }
                }
                .font(.caption)
                .foregroundStyle(AppTheme.textSecondary)
                .lineLimit(1)
            }
            Spacer(minLength: 8)
            CurrencyText(
                amount: transaction.signedAmount,
                signed: true,
                font: .subheadline.weight(.semibold).monospacedDigit(),
                color: transaction.isInternalTransfer ? AppTheme.textSecondary : (transaction.type == .income ? AppTheme.positive : AppTheme.textPrimary),
                animatesChanges: false
            )
            .animation(nil, value: transaction.signedAmount)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var ledgerRow: some View {
        HStack(spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: transaction.isInternalTransfer ? "arrow.left.arrow.right" : transaction.category.symbolName)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(transaction.isInternalTransfer ? AppTheme.textSecondary : transaction.category.labelColor)
                    .frame(width: 34, height: 34)
                    .background(transaction.isInternalTransfer ? AppTheme.cardSecondary : transaction.category.color.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(transaction.displayTitle)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(AppTheme.textPrimary)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .help(transaction.displayTitle)
                    if transaction.hasAllocatedMonth {
                        Text(loc("Received %@ · budget month %@", DateFormat.full(transaction.date), DateFormat.monthYear(transaction.accountingDate())))
                            .font(.caption).foregroundStyle(AppTheme.accent)
                    }
                    if !wideLayout {
                        HStack(spacing: 8) {
                            Text(transaction.isInternalTransfer ? loc("Transfers") : transaction.category.displayName)
                            if let bank = transaction.bankName { Text("·"); Text(bank) }
                            if showAccount, let account = AccountMask.display(transaction.accountIdentifier) { Text(account) }
                        }
                        .font(.caption)
                        .foregroundStyle(AppTheme.textSecondary)
                        .lineLimit(1)
                    }
                    if showTags {
                        let visibleTags = transaction.tags.filter { !$0.hasPrefix("importacion-") && !$0.hasPrefix("import-") }
                        if !visibleTags.isEmpty {
                            Text(visibleTags.map { "#" + $0 }.joined(separator: "  "))
                                .font(.caption)
                                .foregroundStyle(AppTheme.accent)
                                .lineLimit(1)
                        }
                    }
                    if transaction.isSplit || transaction.hasForeignCurrency {
                        HStack(spacing: 6) {
                            if transaction.isSplit { Image(systemName: "square.split.2x1"); Text(loc("split across categories")) }
                            if transaction.hasForeignCurrency { Text(CurrencyFormatter.shown(transaction.originalAmount, code: transaction.originalCurrencyCode)) }
                        }
                        .font(.caption)
                        .foregroundStyle(AppTheme.textSecondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if wideLayout {
                Text(transaction.isInternalTransfer ? loc("Transfers") : transaction.category.displayName)
                    .font(.subheadline)
                    .foregroundStyle(AppTheme.textSecondary)
                    .lineLimit(1)
                    .frame(width: 170, alignment: .leading)
                VStack(alignment: .leading, spacing: 4) {
                    Text(transaction.bankName ?? transaction.source.displayName)
                        .font(.subheadline)
                    if let account = AccountMask.display(transaction.accountIdentifier) {
                        Text(account).font(.caption)
                    }
                }
                .foregroundStyle(AppTheme.textSecondary)
                .lineLimit(1)
                .frame(width: 150, alignment: .leading)
            }
            CurrencyText(amount: transaction.signedAmount, signed: true,
                         font: .system(size: 15, weight: .semibold).monospacedDigit(),
                         color: transaction.isInternalTransfer ? AppTheme.textSecondary : (transaction.type == .income ? AppTheme.positive : AppTheme.textPrimary),
                         animatesChanges: false)
                .frame(width: 125, alignment: .trailing)
                .animation(nil, value: transaction.signedAmount)
        }
        .help(transaction.tags.map { "#" + $0 }.joined(separator: " · "))
    }

    private var accessibilityText: String {
        let kind = transaction.isInternalTransfer ? loc("Transfer between my accounts") : transaction.type.displayName
        let tags = transaction.tags.isEmpty ? "" : ", " + transaction.tags.joined(separator: ", ")
        let split = transaction.isSplit ? ", " + loc("split across categories") : ""
        return "\(transaction.displayTitle), \(transaction.category.displayName)\(split), \(DateFormat.full(transaction.date)), \(kind) \(CurrencyFormatter.shown(transaction.amount))\(tags)"
    }
}
