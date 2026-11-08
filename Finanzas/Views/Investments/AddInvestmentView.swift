import SwiftUI
import SwiftData

struct AddInvestmentView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var symbol = ""
    @State private var name = ""
    @State private var type: InvestmentAssetType = .stock
    @State private var quantity = ""
    @State private var avgPrice = ""
    @State private var currentPrice = ""
    @State private var currency = "EUR"
    @State private var avgFX = "1"
    @State private var currentFX = "1"
    @State private var date = Date()
    @State private var error: String?

    private static let currencies = ["EUR", "USD", "GBP", "CHF", "JPY", "CAD"]

    private var values: (qty: Double, avg: Double, price: Double, avgFX: Double, curFX: Double)? {
        guard let q = AmountParser.parse(quantity), q > 0,
              let a = AmountParser.parse(avgPrice), a > 0,
              let p = AmountParser.parse(currentPrice.isEmpty ? avgPrice : currentPrice), p > 0,
              let f1 = AmountParser.parse(currency == "EUR" ? "1" : avgFX), f1 > 0,
              let f2 = AmountParser.parse(currency == "EUR" ? "1" : currentFX), f2 > 0 else { return nil }
        return (q, a, p, f1, f2)
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetTitle(title: loc("New investment"))
            Form {
                Section {
                    TextField(loc("Ticker"), text: $symbol, prompt: Text("AAPL"))
                    TextField(loc("Name"), text: $name, prompt: Text(loc("e.g. %@", "Apple")))
                    Picker(loc("Type"), selection: $type) { ForEach(InvestmentAssetType.allCases) { Text($0.displayName).tag($0) } }
                    Picker(loc("Currency"), selection: $currency) { ForEach(Self.currencies, id: \.self) { Text($0).tag($0) } }
                }
                Section(loc("Position")) {
                    TextField(loc("Quantity"), text: $quantity, prompt: Text(loc("e.g. %@", CurrencyFormatter.editable(10))))
                    TextField(loc("Average purchase price"), text: $avgPrice, prompt: Text(loc("e.g. %@", CurrencyFormatter.editable(150))))
                    TextField(loc("Current price"), text: $currentPrice, prompt: Text(loc("Same as purchase")))
                    DatePicker(loc("Purchase date"), selection: $date, displayedComponents: .date)
                }
                if currency != "EUR" {
                    Section(loc("Exchange rates")) {
                        TextField(loc("EUR per 1 %@ at purchase", currency), text: $avgFX)
                        TextField(loc("EUR per 1 %@ today", currency), text: $currentFX)
                    }
                }
            }
            .multilineTextAlignment(.trailing)
            .formStyle(.grouped).scrollContentBackground(.hidden)
            Text(loc("This records an investment you already hold. It does not place any order."))
                .font(.caption).foregroundStyle(AppTheme.textSecondary)
            if let error { Text(error).font(.footnote).foregroundStyle(AppTheme.negative) }
            else if !symbol.isEmpty && values == nil {
                Text(loc("Enter a quantity and a purchase price greater than zero to continue."))
                    .font(.footnote).foregroundStyle(AppTheme.textSecondary)
            }
            SheetFooter(confirmTitle: loc("Save investment"), isDisabled: symbol.trimmingCharacters(in: .whitespaces).isEmpty || values == nil, onCancel: { dismiss() }, onConfirm: save)
        }
        .sheetFrame(width: 520, height: 680)
        .sheetActionsTouchBar(confirmTitle: loc("Save investment"), isDisabled: symbol.trimmingCharacters(in: .whitespaces).isEmpty || values == nil, onCancel: { dismiss() }, onConfirm: save)
        .background(AppTheme.background)
    }

    private func save() {
        guard let v = values else { return }
        let ticker = symbol.trimmingCharacters(in: .whitespaces).uppercased()
        let position = InvestmentPosition(
            symbol: ticker, name: name.isEmpty ? ticker : name, assetType: type, quantity: v.qty,
            averagePurchasePrice: v.avg, currentPrice: v.price, currencyCode: currency,
            averageFXRateToEUR: v.avgFX, currentFXRateToEUR: v.curFX, lastPriceUpdate: Date()
        )
        context.insert(position)
        context.insert(InvestmentTransaction(positionID: position.id, symbol: ticker, date: date, type: .buy, quantity: v.qty, price: v.avg, currencyCode: currency, fxRateToEUR: v.avgFX))
        context.insert(PriceEntry(symbol: ticker, date: Date(), price: v.price, fxRateToEUR: v.curFX))
        if context.saveOrRollback("investments") { dismiss() }
    }
}
