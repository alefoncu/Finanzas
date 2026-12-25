import SwiftUI

/// Shown only when the automatic column detection is not confident enough.
struct ColumnMappingView: View {
    @Bindable var model: ImportViewModel

    private struct Row: Identifiable {
        let id: String
        let title: String
        let binding: WritableKeyPath<StatementColumnMapping, Int?>
        let required: Bool
    }

    private var rows: [Row] {
        [
            Row(id: "date", title: loc("Date"), binding: \.dateColumn, required: true),
            Row(id: "desc", title: loc("Description"), binding: \.descriptionColumn, required: true),
            Row(id: "amount", title: loc("Amount"), binding: \.amountColumn, required: false),
            Row(id: "debit", title: loc("Debit (money out)"), binding: \.debitColumn, required: false),
            Row(id: "credit", title: loc("Credit (money in)"), binding: \.creditColumn, required: false),
            Row(id: "balance", title: loc("Balance"), binding: \.balanceColumn, required: false),
            Row(id: "account", title: loc("Account"), binding: \.accountColumn, required: false)
        ]
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let message = model.errorMessage {
                        Text(message).font(.subheadline).foregroundStyle(AppTheme.warning)
                    }
                    Text(loc("We could not be fully sure which column is which. Check each one; we will remember your choice for this file layout."))
                        .font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                    if let table = model.table {
                        ForEach(rows) { row in mappingRow(row, table: table) }
                        Text(loc("Use either “Amount” or the Debit / Credit pair."))
                            .font(.caption).foregroundStyle(AppTheme.textSecondary)
                    }
                }
                .padding(24)
            }
            Divider().overlay(AppTheme.separator)
            HStack {
                Spacer()
                Button(loc("Continue")) { model.confirmMapping() }
                    .keyboardShortcut(.defaultAction).buttonStyle(CompactPrimaryButtonStyle())
                    .buttonStyle(CompactPrimaryButtonStyle()).tint(AppTheme.accent)
                    .disabled(!model.mapping.isUsable || model.mapping.descriptionColumn == nil)
            }
            .padding(16)
        }
    }

    private func mappingRow(_ row: Row, table: SpreadsheetTable) -> some View {
        let selection = Binding<Int?>(get: { model.mapping[keyPath: row.binding] }, set: { model.mapping[keyPath: row.binding] = $0 })
        let samples = selection.wrappedValue.map { table.values(inColumn: $0, limit: 40).filter { !$0.isEmpty }.prefix(3) } ?? []
        return FinanceCard(padding: 14) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title).eyebrowStyle()
                    if row.required { Text(loc("Required")).font(.caption2).foregroundStyle(AppTheme.accent) }
                }
                .frame(width: 150, alignment: .leading)
                VStack(alignment: .leading, spacing: 6) {
                    Picker("", selection: selection) {
                        Text("—").tag(Int?.none)
                        ForEach(Array(table.headers.enumerated()), id: \.offset) { index, header in
                            Text(header).tag(Int?.some(index))
                        }
                    }
                    .labelsHidden().frame(maxWidth: 280)
                    ForEach(Array(samples), id: \.self) { sample in
                        Text(sample).font(.caption.monospaced()).foregroundStyle(AppTheme.textSecondary)
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true).help(sample)
                    }
                }
                Spacer()
            }
        }
    }
}
