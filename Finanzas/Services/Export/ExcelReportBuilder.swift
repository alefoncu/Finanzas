import Foundation

/// Builds the "Finanzas" Excel workbook from an `ExportBundle`: a dashboard driven by live formulas
/// plus one clean, filterable data sheet per record type. Pure (no UI / SwiftData) so it is unit tested.
enum ExcelReportBuilder {
    // MARK: Palette (matches the app's teal-neutral theme)
    private static let ink = "17181C", muted = "5F6368", deep = "2E2A7A", mid = "4B45C6", accent = "4B45C6", income = "2E8B3D"
    private static let tint = "EEEDFA", card = "F5F5F2", line = "E4E4DF", inputFill = "FFF4C2", inputInk = "0000FF"

    // MARK: Layout constants
    private static let headerRow = 5, firstRow = 6, totalsRow = 4
    private static let movementsLast = 20_000, dataLast = 500

    // MARK: Styles
    private struct Fmt {
        let money: String, moneyZero: String, moneyNet: String, money0: String
    }

    private static func style(_ edit: (inout XLSXStyle) -> Void) -> XLSXStyle { var s = XLSXStyle(); edit(&s); return s }

    static func currencySymbol(_ code: String) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = Locale(identifier: "en_US")
        f.currencyCode = code
        return f.currencySymbol ?? code
    }

    // MARK: Entry point

    static func build(_ bundle: ExportBundle, currencyCode: String, year selectedYear: Int? = nil, now: Date = Date()) -> Data {
        let cal = Calendar.current
        let symbol = currencySymbol(currencyCode).replacingOccurrences(of: "\"", with: "")
        let fmt = Fmt(money: "#,##0.00 \"\(symbol)\"",
                      moneyZero: "#,##0.00 \"\(symbol)\";-#,##0.00 \"\(symbol)\";\"–\"",
                      moneyNet: "#,##0.00 \"\(symbol)\";[Red]-#,##0.00 \"\(symbol)\";\"–\"",
                      money0: "#,##0 \"\(symbol)\";[Red]-#,##0 \"\(symbol)\"")

        let wb = XLSXWorkbook()
        wb.title = loc("Finanzas report")

        let summary = wb.addSheet(loc("Summary"))
        let moves = wb.addSheet(loc("Transactions"))
        let budgets = wb.addSheet(loc("Budgets"))
        let loans = wb.addSheet(loc("Loans"))
        let payments = wb.addSheet(loc("Loan payments"))
        let positions = wb.addSheet(loc("Investments"))
        let activity = wb.addSheet(loc("Investment activity"))
        let guide = wb.addSheet(loc("Guide"))
        summary.tabColor = deep; moves.tabColor = accent; budgets.tabColor = accent
        loans.tabColor = mid; payments.tabColor = mid; positions.tabColor = mid; activity.tabColor = mid; guide.tabColor = "9A9CA6"

        let yesLabel = loc("Yes"), noLabel = loc("No")
        let expenseLabel = TransactionType.expense.displayName, incomeLabel = TransactionType.income.displayName
        let categoryNames = FinanceCategory.allCases.map(\.displayName)
        // Income filed under a spending category is a refund: it lowers spending instead of counting as income.
        let refundLabel = loc("Refund")
        let typeNames = [expenseLabel, incomeLabel, refundLabel]
        func isRefund(_ t: ExportBundle.Txn) -> Bool {
            t.type == TransactionType.income.rawValue && !t.isInternalTransfer
                && FinanceCategory.refundCategories.contains(FinanceCategory(rawValue: t.category) ?? .other)
        }
        /// Spending minus refunds, as SUMIFS over the movements sheet with the given extra criteria.
        func netSpendingFormula(_ criteria: String) -> String {
            "(SUMIFS(\(criteria.replacingOccurrences(of: "%TYPE%", with: expenseLabel)))-SUMIFS(\(criteria.replacingOccurrences(of: "%TYPE%", with: refundLabel))))"
        }

        func band(_ sheet: XLSXSheet, lastCol: Int, title: String, subtitle: String) {
            let fill = style { $0.fill = deep }
            for r in 1...3 { for c in 1...lastCol { sheet.set(r, c, .blank, fill) } }
            sheet.set(2, 2, .text(title), style { $0.fill = deep; $0.fontColor = "FFFFFF"; $0.bold = true; $0.fontSize = 18 })
            sheet.set(3, 2, .text(subtitle), style { $0.fill = deep; $0.fontColor = "C9C6F5"; $0.fontSize = 9 })
            sheet.rowHeights[1] = 8; sheet.rowHeights[2] = 32; sheet.rowHeights[3] = 20
            sheet.columnWidths[1] = 2.5
        }

        let exported = DateFormatter()
        exported.locale = AppPreferences.locale
        exported.dateStyle = .medium
        let subtitleText = loc("Exported on %@ · currency %@ · data stays on your Mac", exported.string(from: now), currencyCode)

        // MARK: Sheet builders for the data tables

        struct Column {
            var title: String; var width: Double; var right = false; var calculated = false
        }
        func headers(_ sheet: XLSXSheet, _ columns: [Column], lastRow: Int) {
            for (i, col) in columns.enumerated() {
                let c = i + 2
                sheet.set(headerRow, c, .text(col.title), style {
                    $0.fill = col.calculated ? mid : deep; $0.fontColor = "FFFFFF"; $0.bold = true; $0.fontSize = 9
                    $0.h = col.right ? .right : .left; $0.wrap = true
                    // Right-aligned titles step in so the filter button does not sit on them.
                    if col.right { $0.indent = 2 }
                    $0.left = XLSXBorder(style: "thin", color: "FFFFFF")
                })
                sheet.columnWidths[c] = max(col.width, Double(col.title.count) + 5)
            }
            sheet.rowHeights[headerRow] = 30
            sheet.freezeRows = headerRow
            sheet.autoFilter = "B\(headerRow):\(XLSXRef.column(columns.count + 1))\(lastRow)"
        }
        func totalsStyle(_ numFmt: String? = nil, right: Bool = true) -> XLSXStyle {
            style { $0.fill = tint; $0.bold = true; $0.fontSize = 9; $0.numFmt = numFmt; $0.h = right ? .right : .left
                    $0.bottom = XLSXBorder(style: "thin", color: line) }
        }
        func fillTotalsBlank(_ sheet: XLSXSheet, columns: Int) {
            for c in 2...(columns + 1) where sheet.cells[totalsRow]?[c] == nil { sheet.set(totalsRow, c, .blank, totalsStyle()) }
        }
        func body(_ numFmt: String? = nil, date: Bool = false, right: Bool = false, bold: Bool = false, color: String? = nil, wrap: Bool = false) -> XLSXStyle {
            style {
                $0.fontSize = 9; $0.bold = bold; $0.numFmt = numFmt; $0.h = right ? .right : .left; $0.wrap = wrap
                if date { $0.builtinNumFmt = 14 }
                if let color { $0.fontColor = color }
                $0.bottom = XLSXBorder(style: "hair", color: line)
            }
        }
        func banding(_ sheet: XLSXSheet, range: String) {
            sheet.conditionals.append((range, ["<cfRule type=\"expression\" dxfId=\"\(XLSXDxf.band)\" priority=\"%P\"><formula>MOD(ROW(),2)=0</formula></cfRule>"]))
        }

        // MARK: Year selection and aggregates (cached values for the summary formulas)

        let allDates = bundle.transactions.map { $0.accountingDate ?? $0.date }
        let year = selectedYear ?? allDates.map { cal.component(.year, from: $0) }.max() ?? cal.component(.year, from: now)
        let years = Array(Set(allDates.map { cal.component(.year, from: $0) } + [year])).sorted()

        func inYear(_ d: Date) -> Bool { cal.component(.year, from: d) == year }
        let counted = bundle.transactions.filter { !$0.isInternalTransfer && inYear($0.accountingDate ?? $0.date) }
        var monthIncome = [Double](repeating: 0, count: 12), monthExpense = [Double](repeating: 0, count: 12)
        for t in counted {
            let m = cal.component(.month, from: t.accountingDate ?? t.date) - 1
            if isRefund(t) { monthExpense[m] -= t.amount }
            else if t.type == TransactionType.income.rawValue { monthIncome[m] += t.amount } else { monthExpense[m] += t.amount }
        }
        var categoryExpense: [String: Double] = [:]
        for t in counted where t.type == TransactionType.expense.rawValue || isRefund(t) {
            categoryExpense[t.category, default: 0] += isRefund(t) ? -t.amount : t.amount
        }

        // Latest budget per category (a limit carries over to later months).
        var latestBudget: [String: ExportBundle.BudgetDTO] = [:]
        for b in bundle.budgets where (latestBudget[b.category]?.month ?? .distantPast) <= b.month { latestBudget[b.category] = b }
        let budgetRows = latestBudget.values.sorted { $0.category < $1.category }

        // ============================================================ TRANSACTIONS
        band(moves, lastCol: 14, title: loc("Transactions"), subtitle: subtitleText)
        let moveCols = [
            Column(title: loc("Date"), width: 12), Column(title: loc("Description"), width: 40), Column(title: loc("Merchant"), width: 22),
            Column(title: loc("Category"), width: 22), Column(title: loc("Type"), width: 22),
            Column(title: loc("Amount"), width: 14, right: true), Column(title: loc("Effect on balance"), width: 16, right: true, calculated: true),
            Column(title: loc("Bank"), width: 12), Column(title: loc("Account"), width: 10), Column(title: loc("Source"), width: 13),
            Column(title: loc("Own transfer"), width: 11), Column(title: loc("Note"), width: 28), Column(title: loc("Budget month"), width: 16)
        ]
        headers(moves, moveCols, lastRow: movementsLast)
        var netEffect = 0.0
        for (i, t) in bundle.transactions.enumerated() {
            let r = firstRow + i
            let isIncome = t.type == TransactionType.income.rawValue
            let effect = t.isInternalTransfer ? 0 : (isIncome ? t.amount : -t.amount)
            netEffect += effect
            moves.set(r, 2, .date(t.date), body(date: true))
            moves.set(r, 3, .text(t.originalDescription ?? ""), body())
            moves.set(r, 4, .text(t.merchantName ?? ""), body())
            moves.set(r, 5, .text(FinanceCategory(rawValue: t.category)?.displayName ?? t.category), body())
            moves.set(r, 6, .text(isRefund(t) ? refundLabel : TransactionType(rawValue: t.type)?.displayName ?? t.type), body())
            moves.set(r, 7, .number(t.amount), body(fmt.money, right: true))
            moves.set(r, 8, .number(effect), body(fmt.moneyZero, right: true),
                      formula: "IF(L\(r)=\"\(yesLabel)\",0,IF(OR(F\(r)=\"\(incomeLabel)\",F\(r)=\"\(refundLabel)\"),G\(r),-G\(r)))")
            moves.set(r, 9, .text(t.bankName ?? ""), body())
            moves.set(r, 10, .text(AccountMask.display(t.accountLastDigits) ?? ""), body())
            moves.set(r, 11, .text(TransactionSource(rawValue: t.source)?.displayName ?? t.source), body())
            moves.set(r, 12, .text(t.isInternalTransfer ? yesLabel : noLabel), body())
            moves.set(r, 13, .text(t.note), body())
            moves.set(r, 14, .date(t.accountingDate ?? t.date), body(date: true))
        }
        moves.set(totalsRow, 2, .text(loc("Visible rows")), totalsStyle(right: false))
        moves.set(totalsRow, 3, .number(Double(bundle.transactions.count)), totalsStyle("#,##0", right: false),
                  formula: "SUBTOTAL(103,B\(firstRow):B\(movementsLast))")
        moves.set(totalsRow, 8, .number(netEffect), totalsStyle(fmt.moneyNet), formula: "SUBTOTAL(109,H\(firstRow):H\(movementsLast))")
        fillTotalsBlank(moves, columns: 13)
        moves.rowHeights[totalsRow] = 20
        banding(moves, range: "B\(firstRow):N\(movementsLast)")
        moves.conditionals.append(("G\(firstRow):G\(movementsLast)", [
            "<cfRule type=\"expression\" dxfId=\"\(XLSXDxf.red)\" priority=\"%P\"><formula>$F\(firstRow)=\"\(expenseLabel)\"</formula></cfRule>",
            "<cfRule type=\"expression\" dxfId=\"\(XLSXDxf.green)\" priority=\"%P\"><formula>$F\(firstRow)=\"\(incomeLabel)\"</formula></cfRule>"]))
        moves.conditionals.append(("H\(firstRow):H\(movementsLast)", [
            "<cfRule type=\"cellIs\" dxfId=\"\(XLSXDxf.red)\" priority=\"%P\" operator=\"lessThan\"><formula>0</formula></cfRule>",
            "<cfRule type=\"cellIs\" dxfId=\"\(XLSXDxf.green)\" priority=\"%P\" operator=\"greaterThan\"><formula>0</formula></cfRule>"]))
        let guideCats = "\(guide.quotedName)!$F$7:$F$\(6 + categoryNames.count)"
        moves.addList("E\(firstRow):E\(movementsLast)", formula: guideCats)
        moves.addList("F\(firstRow):F\(movementsLast)", formula: "\(guide.quotedName)!$G$7:$G$8")
        moves.addList("L\(firstRow):L\(movementsLast)", formula: "\(guide.quotedName)!$H$7:$H$8")

        func mr(_ col: String) -> String { "\(moves.quotedName)!$\(col)$\(firstRow):$\(col)$\(movementsLast)" }

        // ============================================================ LOANS & PAYMENTS
        let loanNames = Dictionary(bundle.loans.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        band(payments, lastCol: 8, title: loc("Loan payments"), subtitle: subtitleText)
        headers(payments, [
            Column(title: loc("Date"), width: 12), Column(title: loc("Loan"), width: 26), Column(title: loc("Payment"), width: 15, right: true),
            Column(title: loc("Principal"), width: 15, right: true), Column(title: loc("Interest"), width: 15, right: true),
            Column(title: loc("Extra payment"), width: 13), Column(title: loc("Balance after"), width: 16, right: true)
        ], lastRow: dataLast)
        let sortedPayments = bundle.loanPayments.sorted { $0.date < $1.date }
        for (i, p) in sortedPayments.enumerated() {
            let r = firstRow + i
            payments.set(r, 2, .date(p.date), body(date: true))
            payments.set(r, 3, .text(loanNames[p.loanID] ?? "—"), body())
            payments.set(r, 4, .number(p.amount), body(fmt.money, right: true))
            payments.set(r, 5, .number(p.principalAmount), body(fmt.money, right: true))
            payments.set(r, 6, .number(p.interestAmount), body(fmt.money, right: true))
            payments.set(r, 7, .text(p.isExtraPayment ? yesLabel : noLabel), body())
            payments.set(r, 8, .number(p.balanceAfter), body(fmt.money, right: true))
        }
        payments.set(totalsRow, 2, .text(loc("Totals")), totalsStyle(right: false))
        for (col, key) in [(4, \ExportBundle.LoanPaymentDTO.amount), (5, \.principalAmount), (6, \.interestAmount)] as [(Int, KeyPath<ExportBundle.LoanPaymentDTO, Double>)] {
            let L = XLSXRef.column(col)
            payments.set(totalsRow, col, .number(sortedPayments.reduce(0) { $0 + $1[keyPath: key] }), totalsStyle(fmt.money),
                         formula: "SUBTOTAL(109,\(L)\(firstRow):\(L)\(dataLast))")
        }
        fillTotalsBlank(payments, columns: 7)
        payments.rowHeights[totalsRow] = 20
        banding(payments, range: "B\(firstRow):H\(dataLast)")
        payments.addList("G\(firstRow):G\(dataLast)", formula: "\(guide.quotedName)!$H$7:$H$8")

        func pr(_ col: String) -> String { "\(payments.quotedName)!$\(col)$\(firstRow):$\(col)$\(dataLast)" }

        band(loans, lastCol: 13, title: loc("Loans"), subtitle: subtitleText)
        headers(loans, [
            Column(title: loc("Name"), width: 24), Column(title: loc("Lender"), width: 20), Column(title: loc("Original principal"), width: 16, right: true),
            Column(title: loc("Current balance"), width: 16, right: true), Column(title: loc("Annual rate"), width: 11, right: true),
            Column(title: loc("Monthly payment"), width: 15, right: true), Column(title: loc("Start"), width: 12), Column(title: loc("Term (months)"), width: 11, right: true),
            Column(title: loc("Next payment"), width: 13), Column(title: loc("Repaid"), width: 11, right: true, calculated: true),
            Column(title: loc("Total paid"), width: 15, right: true, calculated: true), Column(title: loc("Interest paid"), width: 15, right: true, calculated: true)
        ], lastRow: dataLast)
        var loanTotals = [Double](repeating: 0, count: 6)   // principal, balance, monthly, paid, interest
        for (i, l) in bundle.loans.enumerated() {
            let r = firstRow + i
            let paid = sortedPayments.filter { loanNames[$0.loanID] == l.name }.reduce(0) { $0 + $1.amount }
            let interest = sortedPayments.filter { loanNames[$0.loanID] == l.name }.reduce(0) { $0 + $1.interestAmount }
            let repaid = l.originalPrincipal == 0 ? 0 : 1 - l.currentBalance / l.originalPrincipal
            loans.set(r, 2, .text(l.name), body(bold: true))
            loans.set(r, 3, .text(l.lender), body())
            loans.set(r, 4, .number(l.originalPrincipal), body(fmt.money, right: true))
            loans.set(r, 5, .number(l.currentBalance), body(fmt.money, right: true))
            loans.set(r, 6, .number(l.annualInterestRate), body("0.00\"%\"", right: true))
            loans.set(r, 7, .number(l.monthlyPayment), body(fmt.money, right: true))
            loans.set(r, 8, .date(l.startDate), body(date: true))
            loans.set(r, 9, .number(Double(l.termMonths)), body("0", right: true))
            loans.set(r, 10, .date(l.nextPaymentDate), body(date: true))
            loans.set(r, 11, .number(repaid), body("0.0%", right: true), formula: "IF(D\(r)=0,0,1-E\(r)/D\(r))")
            loans.set(r, 12, .number(paid), body(fmt.moneyZero, right: true), formula: "SUMIFS(\(pr("D")),\(pr("C")),B\(r))")
            loans.set(r, 13, .number(interest), body(fmt.moneyZero, right: true), formula: "SUMIFS(\(pr("F")),\(pr("C")),B\(r))")
            loanTotals[0] += l.originalPrincipal; loanTotals[1] += l.currentBalance; loanTotals[2] += l.monthlyPayment
            loanTotals[3] += paid; loanTotals[4] += interest
        }
        loans.set(totalsRow, 2, .text(loc("Totals")), totalsStyle(right: false))
        for (col, v) in [(4, loanTotals[0]), (5, loanTotals[1]), (7, loanTotals[2]), (12, loanTotals[3]), (13, loanTotals[4])] {
            let L = XLSXRef.column(col)
            loans.set(totalsRow, col, .number(v), totalsStyle(fmt.money), formula: "SUBTOTAL(109,\(L)\(firstRow):\(L)\(dataLast))")
        }
        fillTotalsBlank(loans, columns: 12)
        loans.rowHeights[totalsRow] = 20
        banding(loans, range: "B\(firstRow):M\(dataLast)")
        loans.conditionals.append(("K\(firstRow):K\(dataLast)", ["<cfRule type=\"dataBar\" priority=\"%P\"><dataBar><cfvo type=\"num\" val=\"0\"/><cfvo type=\"num\" val=\"1\"/><color rgb=\"FF\(accent)\"/></dataBar></cfRule>"]))

        // ============================================================ INVESTMENTS
        band(positions, lastCol: 15, title: loc("Investments"), subtitle: subtitleText)
        headers(positions, [
            Column(title: loc("Symbol"), width: 11), Column(title: loc("Name"), width: 28), Column(title: loc("Asset type"), width: 11),
            Column(title: loc("Currency"), width: 9), Column(title: loc("Quantity"), width: 12, right: true),
            Column(title: loc("Avg. buy price"), width: 13, right: true), Column(title: loc("Current price"), width: 13, right: true),
            Column(title: loc("FX at buy (to EUR)"), width: 12, right: true), Column(title: loc("FX now (to EUR)"), width: 12, right: true),
            Column(title: loc("Invested (EUR)"), width: 15, right: true, calculated: true), Column(title: loc("Value (EUR)"), width: 15, right: true, calculated: true),
            Column(title: loc("Gain (EUR)"), width: 15, right: true, calculated: true), Column(title: loc("Return"), width: 10, right: true, calculated: true),
            Column(title: loc("Price updated"), width: 13)
        ], lastRow: dataLast)
        var invested = 0.0, value = 0.0
        for (i, p) in bundle.positions.enumerated() {
            let r = firstRow + i
            let inv = p.quantity * p.averagePurchasePrice * p.averageFXRateToEUR
            let val = p.quantity * p.currentPrice * p.currentFXRateToEUR
            invested += inv; value += val
            positions.set(r, 2, .text(p.symbol), body(bold: true))
            positions.set(r, 3, .text(p.name), body())
            positions.set(r, 4, .text(InvestmentAssetType(rawValue: p.assetType)?.displayName ?? p.assetType), body())
            positions.set(r, 5, .text(p.currencyCode), body())
            positions.set(r, 6, .number(p.quantity), body("#,##0.####", right: true))
            positions.set(r, 7, .number(p.averagePurchasePrice), body("#,##0.00##", right: true))
            positions.set(r, 8, .number(p.currentPrice), body("#,##0.00##", right: true))
            positions.set(r, 9, .number(p.averageFXRateToEUR), body("0.0000", right: true))
            positions.set(r, 10, .number(p.currentFXRateToEUR), body("0.0000", right: true))
            positions.set(r, 11, .number(inv), body(fmt.money, right: true), formula: "F\(r)*G\(r)*I\(r)")
            positions.set(r, 12, .number(val), body(fmt.money, right: true), formula: "F\(r)*H\(r)*J\(r)")
            positions.set(r, 13, .number(val - inv), body(fmt.moneyNet, right: true), formula: "L\(r)-K\(r)")
            positions.set(r, 14, .number(inv == 0 ? 0 : (val - inv) / inv), body("0.0%;[Red]-0.0%", right: true), formula: "IF(K\(r)=0,0,M\(r)/K\(r))")
            positions.set(r, 15, .date(p.lastPriceUpdate), body(date: true))
        }
        positions.set(totalsRow, 2, .text(loc("Totals")), totalsStyle(right: false))
        positions.set(totalsRow, 11, .number(invested), totalsStyle(fmt.money), formula: "SUBTOTAL(109,K\(firstRow):K\(dataLast))")
        positions.set(totalsRow, 12, .number(value), totalsStyle(fmt.money), formula: "SUBTOTAL(109,L\(firstRow):L\(dataLast))")
        positions.set(totalsRow, 13, .number(value - invested), totalsStyle(fmt.moneyNet), formula: "SUBTOTAL(109,M\(firstRow):M\(dataLast))")
        positions.set(totalsRow, 14, .number(invested == 0 ? 0 : (value - invested) / invested), totalsStyle("0.0%;[Red]-0.0%"), formula: "IF(K\(totalsRow)=0,0,M\(totalsRow)/K\(totalsRow))")
        fillTotalsBlank(positions, columns: 14)
        positions.rowHeights[totalsRow] = 20
        banding(positions, range: "B\(firstRow):O\(dataLast)")

        band(activity, lastCol: 12, title: loc("Investment activity"), subtitle: subtitleText)
        headers(activity, [
            Column(title: loc("Date"), width: 12), Column(title: loc("Symbol"), width: 11), Column(title: loc("Type"), width: 12),
            Column(title: loc("Quantity"), width: 12, right: true), Column(title: loc("Price / amount"), width: 14, right: true),
            Column(title: loc("Currency"), width: 9), Column(title: loc("FX to EUR"), width: 10, right: true), Column(title: loc("Fees"), width: 11, right: true),
            Column(title: loc("Gross amount"), width: 15, right: true, calculated: true), Column(title: loc("Gross (EUR)"), width: 15, right: true, calculated: true),
            Column(title: loc("Notes"), width: 30)
        ], lastRow: dataLast)
        let buyLabel = InvestmentTransactionType.buy.displayName, sellLabel = InvestmentTransactionType.sell.displayName
        let sortedActivity = bundle.investmentTransactions.sorted { $0.date < $1.date }
        var feeTotal = 0.0
        for (i, t) in sortedActivity.enumerated() {
            let r = firstRow + i
            let changes = t.type == InvestmentTransactionType.buy.rawValue || t.type == InvestmentTransactionType.sell.rawValue
            let gross = changes ? t.quantity * t.price : t.price
            feeTotal += t.fees
            activity.set(r, 2, .date(t.date), body(date: true))
            activity.set(r, 3, .text(t.symbol), body(bold: true))
            activity.set(r, 4, .text(InvestmentTransactionType(rawValue: t.type)?.displayName ?? t.type), body())
            activity.set(r, 5, .number(t.quantity), body("#,##0.####", right: true))
            activity.set(r, 6, .number(t.price), body("#,##0.00##", right: true))
            activity.set(r, 7, .text(t.currencyCode), body())
            activity.set(r, 8, .number(t.fxRateToEUR), body("0.0000", right: true))
            activity.set(r, 9, .number(t.fees), body(fmt.moneyZero, right: true))
            activity.set(r, 10, .number(gross), body(fmt.money, right: true), formula: "IF(OR(D\(r)=\"\(buyLabel)\",D\(r)=\"\(sellLabel)\"),E\(r)*F\(r),F\(r))")
            activity.set(r, 11, .number(gross * t.fxRateToEUR), body(fmt.money, right: true), formula: "J\(r)*H\(r)")
            activity.set(r, 12, .text(t.notes), body())
        }
        activity.set(totalsRow, 2, .text(loc("Totals")), totalsStyle(right: false))
        activity.set(totalsRow, 9, .number(feeTotal), totalsStyle(fmt.money), formula: "SUBTOTAL(109,I\(firstRow):I\(dataLast))")
        fillTotalsBlank(activity, columns: 11)
        activity.rowHeights[totalsRow] = 20
        banding(activity, range: "B\(firstRow):L\(dataLast)")

        // ============================================================ BUDGETS
        band(budgets, lastCol: 6, title: loc("Budgets"), subtitle: subtitleText)
        let summaryYearRef = "\(summary.quotedName)!$C$5", summaryMonthsRef = "\(summary.quotedName)!$C$30"
        headers(budgets, [
            Column(title: loc("Category"), width: 22), Column(title: loc("Monthly limit"), width: 16, right: true), Column(title: loc("In effect since"), width: 15),
            Column(title: loc("Average monthly spend"), width: 20, right: true, calculated: true), Column(title: loc("Budget used"), width: 14, right: true, calculated: true)
        ], lastRow: dataLast)
        let monthsWithData = (0..<12).filter { monthIncome[$0] + monthExpense[$0] > 0 }.count
        let activeMonths = max(1, monthsWithData)
        let monthFormat = DateFormatter(); monthFormat.locale = AppPreferences.locale; monthFormat.setLocalizedDateFormatFromTemplate("MMM yyyy")
        for (i, b) in budgetRows.enumerated() {
            let r = firstRow + i
            let name = FinanceCategory(rawValue: b.category)?.displayName ?? b.category
            let avg = (categoryExpense[b.category] ?? 0) / Double(activeMonths)
            budgets.set(r, 2, .text(name), body(bold: true))
            budgets.set(r, 3, .number(b.monthlyLimit), body(fmt.money, right: true))
            budgets.set(r, 4, .date(b.month), style { $0.fontSize = 9; $0.numFmt = "mmm yyyy"; $0.h = .left; $0.bottom = XLSXBorder(style: "hair", color: line) })
            budgets.set(r, 5, .number(avg), body(fmt.moneyZero, right: true),
                        formula: netSpendingFormula("\(mr("G")),\(mr("E")),B\(r),\(mr("F")),\"%TYPE%\",\(mr("L")),\"\(noLabel)\",\(mr("N")),\">=\"&DATE(\(summaryYearRef),1,1),\(mr("N")),\"<\"&DATE(\(summaryYearRef)+1,1,1)") + "/MAX(1,\(summaryMonthsRef))")
            budgets.set(r, 6, .number(b.monthlyLimit == 0 ? 0 : avg / b.monthlyLimit), body("0%", right: true), formula: "IF(C\(r)=0,0,E\(r)/C\(r))")
        }
        budgets.rowHeights[totalsRow] = 20
        budgets.set(totalsRow, 2, .text(loc("Spend uses the year selected in Summary")), totalsStyle(right: false))
        fillTotalsBlank(budgets, columns: 5)
        banding(budgets, range: "B\(firstRow):F\(dataLast)")
        budgets.conditionals.append(("F\(firstRow):F\(dataLast)", [
            "<cfRule type=\"cellIs\" dxfId=\"\(XLSXDxf.alert)\" priority=\"%P\" operator=\"greaterThan\"><formula>1</formula></cfRule>",
            "<cfRule type=\"dataBar\" priority=\"%P\"><dataBar><cfvo type=\"num\" val=\"0\"/><cfvo type=\"num\" val=\"1\"/><color rgb=\"FF\(accent)\"/></dataBar></cfRule>"]))
        budgets.addList("B\(firstRow):B\(dataLast)", formula: guideCats)

        // ============================================================ SUMMARY
        for c in 2...13 { summary.columnWidths[c] = 13.5 }
        summary.columnWidths[14] = 2.5
        band(summary, lastCol: 14, title: "Finanzas", subtitle: subtitleText)

        let sectionStyle = style { $0.bold = true; $0.fontSize = 12; $0.fontColor = deep; $0.bottom = XLSXBorder(style: "medium", color: accent) }
        func section(_ row: Int, _ title: String) {
            for c in 2...13 { summary.set(row, c, .blank, sectionStyle) }
            summary.set(row, 2, .text(title), sectionStyle)
            summary.rowHeights[row] = 22
        }

        // Year selector
        summary.set(5, 2, .text(loc("Year")), style { $0.bold = true; $0.fontColor = deep; $0.h = .right })
        summary.set(5, 3, .number(Double(year)), style {
            $0.bold = true; $0.fontSize = 12; $0.fontColor = inputInk; $0.fill = inputFill; $0.h = .center; $0.numFmt = "0"
            for e in [\XLSXStyle.top, \.bottom, \.left, \.right] as [WritableKeyPath<XLSXStyle, XLSXBorder?>] { $0[keyPath: e] = XLSXBorder(style: "thin", color: "D9B84A") }
        })
        summary.set(5, 4, .text(loc("← pick the year to analyse")), style { $0.italic = true; $0.fontColor = muted; $0.fontSize = 9 })
        summary.addWholeYearList("C5", years: years)
        summary.rowHeights[5] = 24

        // KPI cards
        func kpi(row: Int, col: Int, label: String, value: Double, formula: String, numFmt: String, sub: String, accentColor: String) {
            let edge = XLSXBorder(style: "thick", color: "FFFFFF")
            func cardStyle(_ edit: (inout XLSXStyle) -> Void, c: Int) -> XLSXStyle {
                style {
                    $0.fill = card
                    if c == col { $0.left = edge }
                    if c == col + 2 { $0.right = edge }
                    edit(&$0)
                }
            }
            summary.merge(row, col, row, col + 2, style: cardStyle({ $0.top = XLSXBorder(style: "medium", color: accentColor); $0.fontSize = 8; $0.fontColor = muted; $0.bold = true; $0.indent = 1 }, c: col))
            summary.set(row, col, .text(label.uppercased()), cardStyle({ $0.top = XLSXBorder(style: "medium", color: accentColor); $0.fontSize = 8; $0.fontColor = muted; $0.bold = true; $0.indent = 1 }, c: col))
            summary.merge(row + 1, col, row + 1, col + 2, style: cardStyle({ $0.fontSize = 20; $0.bold = true; $0.fontColor = deep; $0.indent = 1 }, c: col))
            summary.set(row + 1, col, .number(value), cardStyle({ $0.fontSize = 20; $0.bold = true; $0.fontColor = deep; $0.numFmt = numFmt; $0.h = .left; $0.indent = 1 }, c: col), formula: formula)
            summary.merge(row + 2, col, row + 2, col + 2, style: cardStyle({ $0.fontSize = 8; $0.fontColor = muted; $0.indent = 1 }, c: col))
            summary.set(row + 2, col, .text(sub), cardStyle({ $0.fontSize = 8; $0.fontColor = muted; $0.indent = 1 }, c: col))
        }
        let totalIncome = monthIncome.reduce(0, +), totalExpense = monthExpense.reduce(0, +)
        let net = totalIncome - totalExpense
        let rate = totalIncome == 0 ? 0 : net / totalIncome
        kpi(row: 7, col: 2, label: loc("Income"), value: totalIncome, formula: "C29", numFmt: fmt.money0, sub: loc("Selected year · excl. own transfers"), accentColor: income)
        kpi(row: 7, col: 5, label: loc("Expenses"), value: totalExpense, formula: "D29", numFmt: fmt.money0, sub: loc("Selected year · excl. own transfers"), accentColor: accent)
        kpi(row: 7, col: 8, label: loc("Net savings"), value: net, formula: "E29", numFmt: fmt.money0, sub: loc("Income minus expenses"), accentColor: "2BB5C4")
        kpi(row: 7, col: 11, label: loc("Savings rate"), value: rate, formula: "F29", numFmt: "0.0%;[Red]-0.0%", sub: loc("Share of income you kept"), accentColor: "8E7CE0")
        kpi(row: 11, col: 2, label: loc("Investments"), value: value, formula: "SUM(\(positions.quotedName)!$L$\(firstRow):$L$\(dataLast))", numFmt: fmt.money0, sub: loc("Current value, kept apart from cash"), accentColor: mid)
        kpi(row: 11, col: 5, label: loc("Unrealised return"), value: invested == 0 ? 0 : (value - invested) / invested,
            formula: "IF(SUM(\(positions.quotedName)!$K$\(firstRow):$K$\(dataLast))=0,0,SUM(\(positions.quotedName)!$M$\(firstRow):$M$\(dataLast))/SUM(\(positions.quotedName)!$K$\(firstRow):$K$\(dataLast)))",
            numFmt: "0.0%;[Red]-0.0%", sub: loc("Measured in EUR, FX included"), accentColor: mid)
        kpi(row: 11, col: 8, label: loc("Outstanding debt"), value: loanTotals[1], formula: "SUM(\(loans.quotedName)!$E$\(firstRow):$E$\(dataLast))", numFmt: fmt.money0, sub: loc("Sum of current loan balances"), accentColor: "D9605A")
        kpi(row: 11, col: 11, label: loc("Records"), value: Double(bundle.transactions.count), formula: "COUNT(\(mr("B")))", numFmt: "#,##0", sub: loc("Transactions in this workbook"), accentColor: "9A9CA6")
        for r in [7, 11] { summary.rowHeights[r] = 18; summary.rowHeights[r + 1] = 34; summary.rowHeights[r + 2] = 16 }
        summary.rowHeights[10] = 10

        // Monthly table
        section(15, loc("Monthly trend"))
        let tableHead = style { $0.fill = deep; $0.fontColor = "FFFFFF"; $0.bold = true; $0.fontSize = 9; $0.h = .right; $0.wrap = true }
        func head(_ row: Int, _ col: Int, _ text: String, left: Bool = false) {
            var s = tableHead; if left { s.h = .left }
            summary.set(row, col, .text(text), s)
        }
        head(16, 2, loc("Month"), left: true); head(16, 3, loc("Income")); head(16, 4, loc("Expenses")); head(16, 5, loc("Net")); head(16, 6, loc("Savings rate"))
        summary.rowHeights[16] = 22
        let monthFmt = DateFormatter(); monthFmt.locale = AppPreferences.locale
        let monthNames = monthFmt.shortMonthSymbols.map { $0.prefix(1).uppercased() + $0.dropFirst().replacingOccurrences(of: ".", with: "") }
        func cell(_ numFmt: String? = nil, left: Bool = false, right: Bool = false) -> XLSXStyle {
            style { $0.fontSize = 10; $0.numFmt = numFmt; $0.h = left ? .left : .right; $0.bottom = XLSXBorder(style: "hair", color: line) }
        }
        func dateWindow(_ k: Int) -> String {
            "\(mr("N")),\">=\"&DATE($C$5,\(k),1),\(mr("N")),\"<\"&DATE($C$5,\(k + 1),1),\(mr("L")),\"\(noLabel)\""
        }
        for k in 1...12 {
            let r = 16 + k
            summary.set(r, 2, .text(monthNames[k - 1]), cell(left: true))
            summary.set(r, 3, .number(monthIncome[k - 1]), cell(fmt.moneyZero), formula: "SUMIFS(\(mr("G")),\(mr("F")),\"\(incomeLabel)\",\(dateWindow(k)))")
            summary.set(r, 4, .number(monthExpense[k - 1]), cell(fmt.moneyZero), formula: netSpendingFormula("\(mr("G")),\(mr("F")),\"%TYPE%\",\(dateWindow(k))"))
            summary.set(r, 5, .number(monthIncome[k - 1] - monthExpense[k - 1]), cell(fmt.moneyNet), formula: "C\(r)-D\(r)")
            let inc = monthIncome[k - 1]
            summary.set(r, 6, .number(inc == 0 ? 0 : (inc - monthExpense[k - 1]) / inc), cell("0%;[Red]-0%;\"–\""), formula: "IF(C\(r)=0,0,E\(r)/C\(r))")
        }
        let totalStyle = { (f: String?, left: Bool) -> XLSXStyle in
            style { $0.fill = tint; $0.bold = true; $0.fontSize = 10; $0.numFmt = f; $0.h = left ? .left : .right; $0.top = XLSXBorder(style: "thin", color: deep) }
        }
        summary.set(29, 2, .text(loc("Total")), totalStyle(nil, true))
        summary.set(29, 3, .number(totalIncome), totalStyle(fmt.money, false), formula: "SUM(C17:C28)")
        summary.set(29, 4, .number(totalExpense), totalStyle(fmt.money, false), formula: "SUM(D17:D28)")
        summary.set(29, 5, .number(net), totalStyle(fmt.moneyNet, false), formula: "C29-D29")
        summary.set(29, 6, .number(rate), totalStyle("0.0%;[Red]-0.0%", false), formula: "IF(C29=0,0,E29/C29)")
        summary.set(30, 2, .text(loc("Months with data")), style { $0.fontSize = 8; $0.fontColor = muted; $0.italic = true })
        summary.set(30, 3, .number(Double(monthsWithData)), style { $0.fontSize = 8; $0.fontColor = muted; $0.h = .right },
                    formula: "SUMPRODUCT(--((C17:C28+D17:D28)>0))")
        summary.conditionals.append(("E17:E29", [
            "<cfRule type=\"cellIs\" dxfId=\"\(XLSXDxf.red)\" priority=\"%P\" operator=\"lessThan\"><formula>0</formula></cfRule>"]))

        summary.charts.append(XLSXChart(
            kind: .column, title: loc("Income vs expenses"),
            series: [
                XLSXChartSeries(name: loc("Income"), nameRef: "\(summary.quotedName)!$C$16", categoriesRef: "\(summary.quotedName)!$B$17:$B$28",
                                valuesRef: "\(summary.quotedName)!$C$17:$C$28", categories: monthNames, values: monthIncome, color: income, pointColors: nil),
                XLSXChartSeries(name: loc("Expenses"), nameRef: "\(summary.quotedName)!$D$16", categoriesRef: "\(summary.quotedName)!$B$17:$B$28",
                                valuesRef: "\(summary.quotedName)!$D$17:$D$28", categories: monthNames, values: monthExpense, color: accent, pointColors: nil)],
            from: (6, 15), to: (13, 30)))

        // Category table (expenses only)
        section(32, loc("Spending by category"))
        head(33, 2, loc("Category"), left: true); head(33, 3, ""); head(33, 4, loc("Spent")); head(33, 5, loc("Share")); head(33, 6, loc("Monthly budget")); head(33, 7, loc("Budget used"))
        summary.rowHeights[33] = 22
        let expenseCats = FinanceCategory.expenseCategories
        let catTotal = expenseCats.reduce(0.0) { $0 + (categoryExpense[$1.rawValue] ?? 0) }
        let firstCat = 34, lastCat = firstCat + expenseCats.count - 1, catTotalRow = lastCat + 1
        var budgetSum = 0.0
        for (i, cat) in expenseCats.enumerated() {
            let r = firstCat + i
            let spent = categoryExpense[cat.rawValue] ?? 0
            let limit = latestBudget[cat.rawValue]?.monthlyLimit ?? 0
            budgetSum += limit
            let name = cat.displayName
            let hex = String(format: "%06X", cat.accentHex)
            summary.merge(r, 2, r, 3, style: cell(left: true))
            summary.set(r, 2, .rich([XLSXRun(text: "● ", color: hex, bold: true), XLSXRun(text: name, color: nil, bold: false)]), cell(left: true))
            summary.set(r, 4, .number(spent), cell(fmt.moneyZero),
                        formula: netSpendingFormula("\(mr("G")),\(mr("E")),\"\(name)\",\(mr("F")),\"%TYPE%\",\(mr("L")),\"\(noLabel)\",\(mr("N")),\">=\"&DATE($C$5,1,1),\(mr("N")),\"<\"&DATE($C$5+1,1,1)"))
            summary.set(r, 5, .number(catTotal == 0 ? 0 : spent / catTotal), cell("0.0%;-0.0%;\"–\""), formula: "IF($D$\(catTotalRow)=0,0,D\(r)/$D$\(catTotalRow))")
            summary.set(r, 6, .number(limit), cell(fmt.moneyZero),
                        formula: "SUMIFS(\(budgets.quotedName)!$C$\(firstRow):$C$\(dataLast),\(budgets.quotedName)!$B$\(firstRow):$B$\(dataLast),\"\(name)\")")
            let used = limit == 0 ? nil : spent / Double(activeMonths) / limit
            summary.set(r, 7, used.map { .number($0) } ?? .text(""), cell("0%", right: true), formula: "IF(F\(r)=0,\"\",D\(r)/MAX(1,$C$30)/F\(r))")
        }
        summary.set(catTotalRow, 2, .text(loc("Total")), totalStyle(nil, true)); summary.set(catTotalRow, 3, .blank, totalStyle(nil, true))
        summary.merges.append("B\(catTotalRow):C\(catTotalRow)")
        summary.set(catTotalRow, 4, .number(catTotal), totalStyle(fmt.money, false), formula: "SUM(D\(firstCat):D\(lastCat))")
        summary.set(catTotalRow, 5, .number(catTotal == 0 ? 0 : 1), totalStyle("0.0%", false), formula: "SUM(E\(firstCat):E\(lastCat))")
        summary.set(catTotalRow, 6, .number(budgetSum), totalStyle(fmt.money, false), formula: "SUM(F\(firstCat):F\(lastCat))")
        let totalUsed = budgetSum == 0 ? nil : catTotal / Double(activeMonths) / budgetSum
        summary.set(catTotalRow, 7, totalUsed.map { .number($0) } ?? .text(""), totalStyle("0%", false),
                    formula: "IF(F\(catTotalRow)=0,\"\",D\(catTotalRow)/MAX(1,$C$30)/F\(catTotalRow))")
        summary.conditionals.append(("G\(firstCat):G\(catTotalRow)", [
            "<cfRule type=\"expression\" dxfId=\"\(XLSXDxf.alert)\" priority=\"%P\"><formula>AND(ISNUMBER(G\(firstCat)),G\(firstCat)&gt;1)</formula></cfRule>"]))
        summary.conditionals.append(("E\(firstCat):E\(lastCat)", ["<cfRule type=\"dataBar\" priority=\"%P\"><dataBar><cfvo type=\"num\" val=\"0\"/><cfvo type=\"num\" val=\"1\"/><color rgb=\"FFC9C6F5\"/></dataBar></cfRule>"]))

        summary.charts.append(XLSXChart(
            kind: .bar, title: loc("Where the money went"),
            series: [XLSXChartSeries(name: loc("Spent"), nameRef: "\(summary.quotedName)!$D$33",
                                     categoriesRef: "\(summary.quotedName)!$B$\(firstCat):$B$\(lastCat)",
                                     valuesRef: "\(summary.quotedName)!$D$\(firstCat):$D$\(lastCat)",
                                     categories: expenseCats.map(\.displayName), values: expenseCats.map { categoryExpense[$0.rawValue] ?? 0 },
                                     color: accent, pointColors: expenseCats.map { String(format: "%06X", $0.accentHex) })],
            from: (7, 32), to: (13, catTotalRow), valueFormat: "#,##0;-#,##0;"))

        summary.set(catTotalRow + 2, 2, .text(loc("Transfers between your own accounts are never counted as income or expenses. Investments are kept apart from spendable cash.")),
                    style { $0.fontSize = 8; $0.italic = true; $0.fontColor = muted })

        // ============================================================ GUIDE & LISTS
        band(guide, lastCol: 9, title: loc("Guide"), subtitle: subtitleText)
        guide.columnWidths[2] = 24; guide.columnWidths[3] = 62; guide.columnWidths[4] = 3; guide.columnWidths[5] = 3
        guide.columnWidths[6] = 16; guide.columnWidths[7] = 12; guide.columnWidths[8] = 10; guide.columnWidths[9] = 2.5
        let gHead = style { $0.bold = true; $0.fontSize = 11; $0.fontColor = deep; $0.bottom = XLSXBorder(style: "medium", color: accent) }
        let gKey = style { $0.bold = true; $0.fontSize = 9; $0.fontColor = deep }
        let gText = style { $0.fontSize = 9; $0.wrap = true; $0.fontColor = ink }
        var row = 5
        func gSection(_ t: String) { guide.set(row, 2, .text(t), gHead); guide.set(row, 3, .blank, gHead); row += 1 }
        func gLine(_ k: String, _ v: String, height: Double = 26) {
            guide.set(row, 2, .text(k), gKey); guide.set(row, 3, .text(v), gText); guide.rowHeights[row] = height; row += 1
        }
        gSection(loc("What is inside"))
        gLine(loc("Summary"), loc("Dashboard with live formulas: yearly KPIs, monthly trend, spending by category and budget usage."))
        gLine(loc("Transactions"), loc("Every income and expense. Filter, sort or add rows freely; the Summary updates on its own."))
        gLine(loc("Budgets"), loc("Monthly limit per category (a limit carries over to later months) against your average monthly spend."))
        gLine(loc("Loans"), loc("Loans with repayment progress, plus the payment history in Loan payments."))
        gLine(loc("Investments"), loc("Positions and activity. Values are in EUR; they are never mixed with spendable cash."))
        row += 1
        gSection(loc("How to use it"))
        gLine(loc("Change the year"), loc("Use the yellow cell at the top of Summary. Everything on that page recalculates."), height: 18)
        gLine(loc("Add data"), loc("Type below the last row of Transactions. Pick Category, Type and Own transfer from the drop-down lists."))
        gLine(loc("Calculated columns"), loc("Columns with a lighter header are formulas. Copy them down when you add rows, and avoid overwriting them."))
        gLine(loc("Own transfers"), loc("Rows marked “Yes” in Own transfer (e.g. BBVA ↔ Revolut) are excluded from income and expenses."))
        row += 1
        gSection(loc("Colour code"))
        gLine(loc("Yellow cell"), loc("A selector you can change."), height: 16)
        gLine(loc("Lighter header"), loc("A calculated column (formula)."), height: 16)
        gLine(loc("Red / green"), loc("Expenses and negative results / income and positive results."), height: 16)
        row += 1
        gSection(loc("About"))
        gLine(loc("Privacy"), loc("Generated locally by Finanzas. Nothing in this file was sent to any service."))
        gLine(loc("Not advice"), loc("Figures are your own records and estimates; this workbook gives no financial advice."))

        let listHead = style { $0.fill = deep; $0.fontColor = "FFFFFF"; $0.bold = true; $0.fontSize = 9 }
        let listCell = style { $0.fontSize = 9; $0.bottom = XLSXBorder(style: "hair", color: line) }
        guide.set(5, 6, .text(loc("Lists (used by the drop-downs)")), gHead)
        for c in 7...8 { guide.set(5, c, .blank, gHead) }
        guide.set(6, 6, .text(loc("Category")), listHead); guide.set(6, 7, .text(loc("Type")), listHead); guide.set(6, 8, .text(loc("Yes / No")), listHead)
        for (i, n) in categoryNames.enumerated() { guide.set(7 + i, 6, .text(n), listCell) }
        for (i, n) in typeNames.enumerated() { guide.set(7 + i, 7, .text(n), listCell) }
        for (i, n) in [yesLabel, noLabel].enumerated() { guide.set(7 + i, 8, .text(n), listCell) }

        return wb.data()
    }
}
