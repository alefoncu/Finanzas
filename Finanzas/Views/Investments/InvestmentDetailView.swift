import SwiftUI
import SwiftData
import Charts

struct InvestmentDetailView: View {
    let position: InvestmentPosition
    @Query private var allTransactions: [InvestmentTransaction]
    @Query private var entries: [PriceEntry]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var range: MarketRange = .oneYear
    @State private var showActivity = false
    @State private var showPrice = false
    @State private var showHoldings = false
    @State private var confirmDelete = false
    @State private var showAdvanced = false
    @State private var showAllActivity = false

    @State private var marketSymbol = ""

    private var transactions: [InvestmentTransaction] {
        allTransactions.filter { $0.positionID == position.id }.sorted { $0.date > $1.date }
    }

    private var documentedHolding: CryptoHoldings.Holding? {
        // Crypto holdings reconstructed from statements: used when the position itself holds no confirmed units.
        guard position.assetType == .crypto, !position.hasCompleteValuation || position.quantity == 0 else { return nil }
        return CryptoHoldings.derive(positions: [position], transactions: transactions).first { $0.symbol == position.symbol }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: AppTheme.Spacing.section) {
                hero
                FinanceCard {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack { Text(loc("Performance")).eyebrowStyle(); Spacer(); RangePicker(range: $range) }
                        ValueChart(points: InvestmentAnalytics.valueSeries(
                            positions: [position], entries: entries, transactions: allTransactions, range: range))
                    }
                }
                details
                history
                DisclosureGroup(isExpanded: $showAdvanced) { marketSettings.padding(.top, 10) } label: {
                    Text(loc("Advanced")).font(.subheadline.weight(.medium))
                }.tint(AppTheme.accent)
            }
            .padding(AppTheme.Spacing.screen)
            .contentColumn(maxWidth: 860)
        }
        .onAppear { marketSymbol = UserDefaults.standard.string(forKey: DailyMarketPrices.symbolKey(position.id)) ?? "" }
        .screenBackground()
        .financeTouchBar(context: "investmentDetail", items: [
            .button(TouchBarButton(id: "back", title: "", symbol: "chevron.backward", label: loc("Back"), action: { dismiss() })),
            .button(TouchBarButton(id: "holdings", title: "", symbol: "checkmark.seal", label: loc("Confirm holdings"),
                                  action: { showHoldings = true })),
            .button(TouchBarButton(id: "price", title: loc("Update price"), symbol: "chart.line.uptrend.xyaxis",
                                  action: { showPrice = true }))
        ], primary: TouchBarButton(id: "activity", title: loc("Add activity"), symbol: "plus", prominent: true,
                                   action: { showActivity = true }),
                         isPresented: showPrice || showHoldings || showActivity || confirmDelete)
        .navigationTitle(position.name)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button(loc("Add activity")) { showActivity = true }
                Menu {
                    Button(loc("Update price")) { showPrice = true }
                    Button(loc("Confirm holdings")) { showHoldings = true }
                    Divider()
                    Button(loc("Delete position"), role: .destructive) { confirmDelete = true }
                } label: { Label(loc("More"), systemImage: "ellipsis.circle") }
            }
        }
        .sheet(isPresented: $showActivity) { AddInvestmentActivityView(position: position) }
        .sheet(isPresented: $showHoldings) { ConfirmHoldingView(position: position) }
        .sheet(isPresented: $showPrice) { EditPriceView(position: position) }
        .confirmationDialog(loc("Delete this position and its history?"), isPresented: $confirmDelete) {
            Button(loc("Delete"), role: .destructive) {
                transactions.forEach(context.delete)
                entries.filter { $0.symbol.uppercased() == position.symbol.uppercased() }.forEach(context.delete)
                context.delete(position)
                if context.saveOrRollback("investments") { dismiss() }
            }
        }
    }

    private var marketSettings: some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(loc("Daily market valuation")).eyebrowStyle()
                Text(loc("Enter the exact Yahoo Finance symbol in this holding's currency. Leave blank for manual prices. Only public symbols are sent; holdings stay on your Mac. Uses completed daily closes while the app is open, or on reopening."))
                    .font(.caption).foregroundStyle(AppTheme.textSecondary)
                TextField(loc("Market symbol (e.g. CCJ, BTC-EUR)"), text: $marketSymbol)
                    .textFieldStyle(.roundedBorder)
                Button(loc("Save market symbol")) {
                    let symbol = marketSymbol.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                    marketSymbol = symbol
                    UserDefaults.standard.set(symbol, forKey: DailyMarketPrices.symbolKey(position.id))
                }
            }
        }
    }

    private var hero: some View {
        FinanceCard {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(position.symbol) · \(position.assetType.displayName)").eyebrowStyle()
                if let holding = documentedHolding, holding.price > 0, !holding.hasUnmatchedWithdrawal {
                    CurrencyText(amount: holding.value, code: holding.currency, font: AppTheme.amountFont(.largeTitle))
                    Text(loc("Historical price") + " · " + DateFormat.full(holding.date))
                        .font(.caption).foregroundStyle(AppTheme.textSecondary)
                } else if position.hasCompleteValuation {
                    // What the person holds comes first; the unit price is context.
                    CurrencyText(amount: position.currentValueEUR, code: "EUR", font: AppTheme.amountFont(.largeTitle))
                    Text(loc("Price per unit") + " · " + CurrencyFormatter.shown(position.currentPrice, code: position.currencyCode))
                        .font(.caption).foregroundStyle(AppTheme.textSecondary)
                } else {
                    CurrencyText(amount: position.currentPrice, code: position.currencyCode, font: AppTheme.amountFont(.largeTitle))
                }
                if position.hasCompleteValuation && documentedHolding == nil { HStack(spacing: 8) {
                    Text(CurrencyFormatter.shown(position.unrealizedGainEUR, code: "EUR", signed: true))
                    Text(CurrencyFormatter.percent(position.returnPercentage, signed: true, digits: 2))
                }
                .font(.headline.monospacedDigit()).foregroundStyle(position.unrealizedGainEUR.signColor)
                } else { Text(loc("Holdings and valuation need confirmation")).foregroundStyle(AppTheme.textSecondary) }
            }
        }
    }

    private var details: some View {
        FinanceCard {
            VStack(spacing: 12) {
                if let holding = documentedHolding {
                    row(loc("Documented units"), holding.quantity.formatted(.number.precision(.fractionLength(0...12)).locale(AppPreferences.locale)) + " " + holding.symbol)
                    if holding.price > 0 && !holding.hasUnmatchedWithdrawal {
                        row(loc("Historical price"), CurrencyFormatter.shown(holding.price, code: holding.currency))
                    }
                    Text(loc("Documented units, including staking rewards. Values use historical statement prices; balances and purchase costs may be incomplete."))
                        .font(.caption).foregroundStyle(AppTheme.textSecondary)
                }
                if position.hasCompleteValuation && documentedHolding == nil {
                row(loc("Quantity"), position.quantity.formatted(.number.precision(.fractionLength(0...12)).locale(AppPreferences.locale)))
                row(loc("Average purchase price"), CurrencyFormatter.shown(position.averagePurchasePrice, code: position.currencyCode))
                row(loc("Invested capital"), CurrencyFormatter.shown(position.investedCapitalEUR, code: "EUR"))
                }
                row(loc("Last updated"), DateFormat.full(documentedHolding?.date ?? position.lastPriceUpdate))
            }
        }
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: loc("Activity"))
            FinanceCard(padding: 8) {
                if transactions.isEmpty { Text(loc("No activity yet.")).foregroundStyle(AppTheme.textSecondary).padding() }
                ForEach(showAllActivity ? transactions : Array(transactions.prefix(5))) { tx in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tx.originalTypeRawValue.isEmpty ? tx.transactionType.displayName : tx.originalTypeRawValue).font(.subheadline.weight(.medium))
                            Text(DateFormat.full(tx.date)).font(.caption).foregroundStyle(AppTheme.textSecondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(tx.hasKnownAmount ? CurrencyFormatter.shown(tx.grossAmount, code: tx.currencyCode) : loc("Amount not provided")).font(.subheadline.monospacedDigit())
                            if tx.quantity > 0 {
                                Text("\(tx.quantity.formatted(.number.precision(.fractionLength(0...12)))) × \(CurrencyFormatter.shown(tx.price, code: tx.currencyCode))")
                                    .font(.caption).foregroundStyle(AppTheme.textSecondary)
                            }
                        }
                    }
                    .padding(10)
                    .contextMenu {
                        Button(role: .destructive) { delete(tx) } label: { Label(loc("Delete"), systemImage: "trash") }
                    }
                }
                if transactions.count > 5 {
                    Button(showAllActivity ? loc("Show fewer") : loc("Show all %d", transactions.count)) { showAllActivity.toggle() }
                        .buttonStyle(.borderless).padding(10)
                }
            }
        }
    }

    private func delete(_ tx: InvestmentTransaction) {
        context.delete(tx)
        let remaining = transactions.filter { $0.id != tx.id }
        if !remaining.isEmpty && position.hasCompleteValuation && !remaining.contains(where: { $0.importFingerprint != nil }) { PositionLedger.apply(PositionLedger.derive(from: remaining), to: position) }
        context.saveOrRollback("investments")
    }

    private func row(_ title: String, _ value: String, color: Color = AppTheme.textPrimary) -> some View {
        HStack {
            Text(title).foregroundStyle(AppTheme.textSecondary)
            Spacer()
            Text(value).foregroundStyle(color).monospacedDigit()
        }
        .font(.subheadline)
    }
}

struct EditPriceView: View {
    let position: InvestmentPosition
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var priceText = ""
    @State private var fxText = ""

    var body: some View {
        VStack(spacing: 0) {
            SheetTitle(title: loc("Manual market price"))
            Text(position.name).font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24)
            Form {
                TextField(loc("Price in %@", position.currencyCode), text: $priceText)
                if position.currencyCode != "EUR" {
                    TextField(loc("EUR per 1 %@", position.currencyCode), text: $fxText)
                }
            }
            .formStyle(.grouped).scrollContentBackground(.hidden).multilineTextAlignment(.trailing)
            SheetFooter(confirmTitle: loc("Save"), isDisabled: AmountParser.parse(priceText).map { $0 <= 0 } ?? true, onCancel: { dismiss() }, onConfirm: { save() })
        }
        .sheetFrame(width: 440, height: 340)
        .sheetActionsTouchBar(confirmTitle: loc("Save"), isDisabled: AmountParser.parse(priceText).map { $0 <= 0 } ?? true, onCancel: { dismiss() }, onConfirm: { save() })
        .background(AppTheme.background)
        .onAppear { priceText = CurrencyFormatter.editable(position.currentPrice); fxText = CurrencyFormatter.editable(position.currentFXRateToEUR) }
    }

    private func save() {
        guard let price = AmountParser.parse(priceText), price > 0 else { return }
        let fx = position.currencyCode == "EUR" ? 1 : (AmountParser.parse(fxText).flatMap { $0 > 0 ? $0 : nil } ?? position.currentFXRateToEUR)
        position.currentPrice = price
        position.currentFXRateToEUR = fx
        position.lastPriceUpdate = Date()
        context.insert(PriceEntry(symbol: position.symbol, date: Date(), price: price, fxRateToEUR: fx))
        if context.saveOrRollback("investments") { dismiss() }
    }
}

struct AddInvestmentActivityView: View {
    let position: InvestmentPosition
    @Query private var allTransactions: [InvestmentTransaction]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var type: InvestmentTransactionType = .buy
    @State private var quantity = ""
    @State private var price = ""
    @State private var fees = ""
    @State private var fx = ""
    @State private var date = Date()
    @State private var notes = ""
    @State private var error: String?

    var body: some View {
        VStack(spacing: 0) {
            SheetTitle(title: loc("Record activity"))
            Form {
                Picker(loc("Type"), selection: $type) { ForEach(InvestmentTransactionType.allCases) { Text($0.displayName).tag($0) } }
                if type.changesQuantity { TextField(loc("Quantity"), text: $quantity, prompt: Text(loc("e.g. %@", CurrencyFormatter.editable(5)))) }
                TextField(type.changesQuantity ? loc("Price per unit") : loc("Amount"), text: $price)
                TextField(loc("Fees"), text: $fees, prompt: Text(loc("Optional")))
                if position.currencyCode != "EUR" { TextField(loc("EUR per 1 %@", position.currencyCode), text: $fx) }
                DatePicker(loc("Date"), selection: $date, displayedComponents: .date)
                TextField(loc("Notes"), text: $notes, prompt: Text(loc("Optional")))
            }
            .formStyle(.grouped).scrollContentBackground(.hidden)
            Text(loc("This records history. It does not place any order."))
                .font(.caption).foregroundStyle(AppTheme.textSecondary)
            if let error { Text(error).font(.footnote).foregroundStyle(AppTheme.negative) }
            SheetFooter(confirmTitle: loc("Save"), onCancel: { dismiss() }, onConfirm: save)
        }
        .sheetFrame(width: 480, height: 560)
        .sheetActionsTouchBar(confirmTitle: loc("Save"), onCancel: { dismiss() }, onConfirm: save)
        .background(AppTheme.background)
        .onAppear {
            // `String(Double)` writes a dot decimal that the locale-aware parser can misread; use the editable format.
            fx = CurrencyFormatter.editable(position.currentFXRateToEUR)
            price = CurrencyFormatter.editable(position.currentPrice, maxFractionDigits: 8)
        }
    }

    private func save() {
        guard let amount = AmountParser.parse(price), amount > 0 else { error = loc("Enter a valid price or amount."); return }
        let qty = type.changesQuantity ? (AmountParser.parse(quantity) ?? 0) : 0
        if type.changesQuantity && qty <= 0 { error = loc("Enter a valid quantity."); return }
        let rate = position.currencyCode == "EUR" ? 1 : (AmountParser.parse(fx) ?? position.currentFXRateToEUR)
        let mine = allTransactions.filter { $0.positionID == position.id }
        if type == .sell, qty > position.quantity + 1e-9 { error = loc("You cannot sell more than the %@ units held.", position.quantity.formatted()); return }

        let tx = InvestmentTransaction(
            positionID: position.id, symbol: position.symbol, date: date, type: type, quantity: qty, price: amount,
            currencyCode: position.currencyCode, fxRateToEUR: rate, fees: AmountParser.parse(fees) ?? 0, notes: notes
        )
        context.insert(tx)
        if type.changesQuantity && position.hasCompleteValuation && !mine.contains(where: { $0.importFingerprint != nil }) {
            PositionLedger.apply(PositionLedger.derive(from: mine + [tx]), to: position)
            context.insert(PriceEntry(symbol: position.symbol, date: date, price: amount, fxRateToEUR: rate))
        }
        if context.saveOrRollback("investments") { dismiss() }
    }
}

struct ConfirmHoldingView: View {
    let position: InvestmentPosition
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var quantity = ""
    @State private var cost = ""
    @State private var price = ""
    @State private var purchaseFX = "1"
    @State private var currentFX = "1"
    @State private var error: String?
    private var valid: Bool {
        guard let q = AmountParser.parse(quantity), let c = AmountParser.parse(cost), let p = AmountParser.parse(price),
              let a = AmountParser.parse(purchaseFX), let b = AmountParser.parse(currentFX) else { return false }
        return q >= 0 && c >= 0 && p >= 0 && (q == 0 || (c > 0 && p > 0)) && a > 0 && b > 0 && !name.isEmpty
    }
    var body: some View {
        VStack(spacing: 0) {
            SheetTitle(title: loc("Confirm holdings"))
            Text(loc("Enter your current balance and average cost. The imported activity history is kept separately."))
                .font(.subheadline).foregroundStyle(AppTheme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24)
            Form {
                Section {
                    TextField(loc("Name"), text: $name)
                    TextField(loc("Quantity"), text: $quantity)
                    TextField(loc("Average purchase price"), text: $cost)
                    TextField(loc("Current price"), text: $price)
                }
                if position.currencyCode != "EUR" {
                    Section(loc("Exchange rates")) {
                        TextField(loc("Purchase exchange rate (EUR per unit)"), text: $purchaseFX)
                        TextField(loc("Current exchange rate (EUR per unit)"), text: $currentFX)
                    }
                }
            }
            .formStyle(.grouped).scrollContentBackground(.hidden).multilineTextAlignment(.trailing)
            if let error { Text(error).font(.footnote).foregroundStyle(AppTheme.negative) }
            SheetFooter(confirmTitle: loc("Save"), isDisabled: !valid, onCancel: { dismiss() }, onConfirm: save)
        }
        .sheetFrame(width: 480, height: 560)
        .sheetActionsTouchBar(confirmTitle: loc("Save"), isDisabled: !valid, onCancel: { dismiss() }, onConfirm: save)
        .background(AppTheme.background)
        .onAppear {
            name = position.hasCompleteValuation ? position.name : position.symbol
            quantity = CurrencyFormatter.editable(position.quantity, maxFractionDigits: 8)
            cost = CurrencyFormatter.editable(position.averagePurchasePrice, maxFractionDigits: 8)
            price = CurrencyFormatter.editable(position.currentPrice, maxFractionDigits: 8)
            purchaseFX = CurrencyFormatter.editable(position.currencyCode == "EUR" ? 1 : position.averageFXRateToEUR)
            currentFX = CurrencyFormatter.editable(position.currencyCode == "EUR" ? 1 : position.currentFXRateToEUR)
        }
    }
    private func save() {
        guard valid, let q = AmountParser.parse(quantity), let c = AmountParser.parse(cost), let p = AmountParser.parse(price),
              let a = AmountParser.parse(purchaseFX), let b = AmountParser.parse(currentFX) else { return }
        position.name = name; position.quantity = q; position.averagePurchasePrice = c; position.currentPrice = p
        position.averageFXRateToEUR = a; position.currentFXRateToEUR = b
        position.isIncompleteHistory = false; position.lastPriceUpdate = Date()
        if context.saveOrRollback("investments") { dismiss() }
    }
}
