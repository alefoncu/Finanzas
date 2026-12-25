import SwiftUI
import SwiftData

struct InvestmentImportPreviewView: View {
    @Bindable var model: ImportViewModel
    @Environment(\.modelContext) private var context

    /// Internal placeholders for cash movements read better as words.
    private func label(for symbol: String) -> String {
        switch symbol {
        case "PORTFOLIO-CASH": return loc("Portfolio cash")
        case "CFD-CASH": return loc("CFD account cash")
        default: return symbol
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let preview = model.investmentPreview {
                Text(preview.kind.title).font(.headline)
                Text(loc("Activity is recorded separately from income and expenses. Confirm current holdings before valuing this history."))
                    .font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                if preview.skipped > 0 { Text(loc("%d rows could not be read", preview.skipped)).font(.caption).foregroundStyle(AppTheme.warning) }
                List {
                    ForEach(preview.activities.indices, id: \.self) { index in
                        let item = preview.activities[index]
                        HStack {
                            Toggle("", isOn: Binding(get: { model.investmentPreview?.activities[index].shouldImport ?? false }, set: { model.investmentPreview?.activities[index].shouldImport = $0 }))
                                .labelsHidden().disabled(item.isDuplicate)
                            VStack(alignment: .leading) {
                                Text("\(label(for: item.symbol)) · \(item.type.displayName)")
                                Text(DateFormat.full(item.date)).font(.caption).foregroundStyle(AppTheme.textSecondary)
                                if item.isDuplicate { Text(loc("Duplicate")).font(.caption).foregroundStyle(AppTheme.textSecondary) }
                            }
                            Spacer()
                            VStack(alignment: .trailing) {
                                if let amount = item.amount { Text(CurrencyFormatter.string(amount, code: item.currency)) }
                                else { Text(loc("Amount not provided")) }
                                if item.quantity > 0 {
                                    Text(loc("%@ units", item.quantity.formatted(.number.precision(.fractionLength(0...12)).locale(AppPreferences.locale))))
                                        .font(.caption).foregroundStyle(AppTheme.textSecondary)
                                }
                            }
                        }.help(item.notes)
                    }
                }
                .clipShape(.rect(cornerRadius: AppTheme.Radius.card, style: .continuous))
                if let error = model.errorMessage { Text(error).fixedSize(horizontal: false, vertical: true).foregroundStyle(AppTheme.negative) }
                HStack {
                    Button(loc("Start over")) { model.reset() }
                    Spacer()
                    Button(loc("Import")) { model.commit(context: context) }
                        .buttonStyle(CompactPrimaryButtonStyle())
                }
            }
        }.padding(24)
    }
}
