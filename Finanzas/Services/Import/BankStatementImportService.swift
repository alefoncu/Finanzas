import Foundation

struct SkippedRow: Equatable {
    enum Reason: Equatable { case invalidDate, missingAmount, zeroAmount, notSettled, notAMovement }
    let rowNumber: Int
    let reason: Reason
}

struct ParseOptions {
    var bankName: String?
    var userRules: [CategoryRule] = []
    var learner: CategoryLearner = .empty
    var existingFingerprints: [String?] = []
    var storedMovements: [StoredMovement] = []
    var ownAccounts: OwnAccountsConfig = .current()
    var calendar: Calendar = .current
    /// Currency amounts are reported in. Rows in another currency are converted with `fxRates`.
    var baseCurrency: String = AppPreferences.currencyCode
    /// Base units per 1 unit of the foreign currency, keyed by ISO code.
    var fxRates: [String: Double] = [:]
    var accountIdentifier: String?
}

struct ParseResult {
    var transactions: [ImportedTransaction]
    var skipped: [SkippedRow]
}

struct SheetCandidate: Identifiable {
    let index: Int
    let table: SpreadsheetTable
    let mapping: StatementColumnMapping
    let validRows: Int
    var id: Int { index }
}

struct ImportSummary: Equatable {
    var fileName: String
    var detected = 0
    var firstDate: Date?
    var lastDate: Date?
    var income = 0.0
    var expenses = 0.0
    var autoCategorized = 0
    var needsReview = 0
    var duplicates = 0
    var internalTransfers = 0
    var transferVolume = 0.0
    var selected = 0

    /// Totals count only rows selected for import and exclude transfers between own accounts.
    static func make(fileName: String, _ transactions: [ImportedTransaction]) -> ImportSummary {
        var s = ImportSummary(fileName: fileName)
        s.detected = transactions.count
        s.firstDate = transactions.map(\.date).min()
        s.lastDate = transactions.map(\.date).max()
        for tx in transactions {
            if tx.isDuplicate { s.duplicates += 1; continue }
            if tx.isInternalTransfer {
                s.internalTransfers += 1
                if tx.amount < 0 { s.transferVolume += -tx.amount }
            } else if tx.needsReview { s.needsReview += 1 } else { s.autoCategorized += 1 }
            if tx.shouldImport {
                s.selected += 1
                if !tx.isInternalTransfer { if tx.amount > 0 { s.income += tx.amount } else { s.expenses += -tx.amount } }
            }
        }
        return s
    }
}

enum BankStatementImportService {

    // MARK: Loading

    /// Reads the file entirely in memory. Nothing is copied to the app's storage.
    static func loadSheets(from url: URL) throws -> [RawSheet] {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data: Data
        do { data = try Data(contentsOf: url, options: .mappedIfSafe) } catch { throw StatementImportError.unreadableFile }
        return try loadSheets(data: data, fileExtension: url.pathExtension)
    }

    static func loadSheets(data: Data, fileExtension: String) throws -> [RawSheet] {
        switch fileExtension.lowercased() {
        case "csv", "txt", "tsv": return [try CSVStatementParser.parse(data: data)]
        case "xlsx": return try XLSXStatementParser.parse(data: data)
        default: throw StatementImportError.unsupportedFile(fileExtension.lowercased())
        }
    }

    // MARK: Sheet selection

    /// Every sheet that looks like a list of movements, most plausible first.
    static func candidates(from sheets: [RawSheet], calendar: Calendar = .current) -> [SheetCandidate] {
        var result: [SheetCandidate] = []
        for (index, sheet) in sheets.enumerated() {
            guard let table = ColumnDetector.buildTable(from: sheet) else { continue }
            let mapping = ColumnDetector.detectMapping(for: table)
            guard mapping.isUsable else { continue }
            let valid = (try? parse(table: table, mapping: mapping, options: ParseOptions(ownAccounts: OwnAccountsConfig(banks: [], ownNames: []), calendar: calendar)).transactions.count) ?? 0
            guard valid > 0 else { continue }
            result.append(SheetCandidate(index: index, table: table, mapping: mapping, validRows: valid))
        }
        return result.sorted { $0.validRows > $1.validRows }
    }

    // MARK: Parsing

    static func parse(table: SpreadsheetTable, mapping: StatementColumnMapping, options: ParseOptions = ParseOptions()) throws -> ParseResult {
        guard InvestmentStatementImportService.kind(of: table) == nil else {
            throw StatementImportError.missingColumns([loc("Use the investment statement preview for this file.")])
        }
        guard let dateColumn = mapping.dateColumn else { throw StatementImportError.missingColumns([loc("Date")]) }
        guard mapping.hasAmountSource else { throw StatementImportError.missingColumns([loc("Amount")]) }

        let calendar = options.calendar
        let order = DateParser.detectOrder(samples: table.values(inColumn: dateColumn)) ?? DateParser.localeDefaultOrder
        let amountSamples = [mapping.amountColumn, mapping.debitColumn, mapping.creditColumn, mapping.balanceColumn].compactMap { $0 }
            .flatMap { table.values(inColumn: $0, limit: 300) }
        let hint: AmountParser.DecimalHint = table.numbersAreCanonical ? .dot : AmountParser.detectHint(samples: amountSamples)
        let account = AccountMask.lastDigits(options.accountIdentifier) ?? detectAccount(table: table, mapping: mapping)

        var skipped: [SkippedRow] = []
        var transactions: [ImportedTransaction] = []
        var occurrences: [String: Int] = [:]
        var usedStored = Set<UUID>()
        var feesByFingerprint: [String: Double] = [:]
        let unsettled: Set<String> = ["reverted", "declined", "failed", "cancelled", "canceled", "pending", "rechazado", "revertido", "devuelto", "cancelado", "pendiente", "fallido"]

        for (offset, row) in table.rows.enumerated() {
            let rowNumber = offset + 1
            let nonEmpty = row.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            if nonEmpty.isEmpty { continue }

            if let statusColumn = mapping.statusColumn {
                let status = table.cell(row, statusColumn).lowercased()
                if unsettled.contains(status) { skipped.append(SkippedRow(rowNumber: rowNumber, reason: .notSettled)); continue }
            }

            guard let date = DateParser.parse(table.cell(row, dateColumn), order: order, calendar: calendar) else {
                // Titles, subtotals and footers have no date: they are not movements.
                skipped.append(SkippedRow(rowNumber: rowNumber, reason: nonEmpty.count <= 2 ? .notAMovement : .invalidDate))
                continue
            }

            var amount: Double
            if let amountColumn = mapping.amountColumn {
                guard let value = AmountParser.parse(table.cell(row, amountColumn), hint: hint) else {
                    skipped.append(SkippedRow(rowNumber: rowNumber, reason: .missingAmount)); continue
                }
                amount = value
            } else {
                let debit = AmountParser.parse(table.cell(row, mapping.debitColumn), hint: hint)
                let credit = AmountParser.parse(table.cell(row, mapping.creditColumn), hint: hint)
                guard debit != nil || credit != nil else {
                    skipped.append(SkippedRow(rowNumber: rowNumber, reason: .missingAmount)); continue
                }
                amount = abs(credit ?? 0) - abs(debit ?? 0)
            }
            let fee = abs(mapping.feeColumn.flatMap { AmountParser.parse(table.cell(row, $0), hint: hint) } ?? 0)
            amount -= fee
            amount = CurrencyFormatter.roundedCents(amount)
            guard amount != 0 else { skipped.append(SkippedRow(rowNumber: rowNumber, reason: .zeroAmount)); continue }

            // A movement in another currency keeps its statement amount for the fingerprint (so re-imports match
            // whatever rate is used) and is converted for everything else.
            let statementAmount = amount
            let currencyText = table.cell(row, mapping.currencyColumn).trimmingCharacters(in: .whitespaces).uppercased()
            let foreignCode: String? = currencyText.count == 3 && currencyText != options.baseCurrency.uppercased() ? currencyText : nil
            var appliedRate: Double?
            if let foreignCode, let rate = options.fxRates[foreignCode], rate > 0 {
                appliedRate = rate
                amount = ExchangeRates.convert(statementAmount, rate: rate)
                if amount == 0 { amount = statementAmount < 0 ? -0.01 : 0.01 }
            }

            let main = table.cell(row, mapping.descriptionColumn)
            let details = mapping.detailColumns.map { table.cell(row, $0) }.filter { !$0.isEmpty && $0 != main }
            let original = ([main] + details).filter { !$0.isEmpty }.joined(separator: " · ")
            let safeOriginal = original.isEmpty ? loc("Movement") : original

            let merchant = TransactionNormalizer.merchantName(from: main.isEmpty ? safeOriginal : main, context: details.joined(separator: " "))
            let prediction = TransactionCategorizer.categorize(description: safeOriginal, merchant: merchant, amount: amount, userRules: options.userRules, learner: options.learner, account: account, bank: options.bankName)

            let key = [String(calendar.startOfDay(for: date).timeIntervalSince1970), String(Int((statementAmount * 100).rounded())), TransactionFingerprint.normalize(safeOriginal), account ?? ""].joined(separator: "|")
            occurrences[key, default: 0] += 1
            let fingerprint = TransactionFingerprint.make(date: date, amount: statementAmount, description: safeOriginal, account: account, occurrence: occurrences[key] ?? 1, calendar: calendar)

            let currency = table.cell(row, mapping.currencyColumn)
            var imported = ImportedTransaction(
                date: date,
                valueDate: mapping.valueDateColumn.flatMap { DateParser.parse(table.cell(row, $0), order: order, calendar: calendar) },
                originalDescription: safeOriginal, merchantName: merchant, amount: amount,
                balance: mapping.balanceColumn.flatMap { AmountParser.parse(table.cell(row, $0), hint: hint) },
                currencyCode: currency.isEmpty ? nil : currency.uppercased(),
                category: prediction.category, confidence: prediction.confidence, accountIdentifier: account,
                fingerprint: fingerprint, needsReview: prediction.needsReview, categoryReason: prediction.reason,
                bankName: options.bankName, categorySource: prediction.source
            )
            if let foreignCode {
                imported.originalAmount = statementAmount
                imported.originalCurrencyCode = foreignCode
                imported.fxRate = appliedRate
            }
            // Earlier imports may use a different fingerprint or description separator.
            if let matched = options.storedMovements.first(where: { stored in
                !usedStored.contains(stored.id)
                    && calendar.isDate(stored.date, inSameDayAs:
                        options.bankName == "Revolut" && MerchantCatalog.tokenized(stored.originalDescription) == MerchantCatalog.tokenized(main)
                        ? (imported.valueDate ?? date) : date)
                    && (abs(stored.signedAmount - amount) < 0.005 || (fee > 0 && abs(stored.signedAmount - (amount + fee * (appliedRate ?? 1))) < 0.005))
                    && (account == nil || stored.accountIdentifier == account)
                    && !(stored.originalDescription.isEmpty)
                    && (MerchantCatalog.tokenized(stored.originalDescription) == MerchantCatalog.tokenized(safeOriginal) || MerchantCatalog.tokenized(stored.originalDescription) == MerchantCatalog.tokenized(main))
                    && (options.bankName == nil || MerchantCatalog.tokenized(stored.bankName ?? "").hasPrefix(MerchantCatalog.tokenized(options.bankName!)))
            }) {
                usedStored.insert(matched.id)
                imported.isDuplicate = true; imported.shouldImport = false
            }
            feesByFingerprint[fingerprint] = fee * (appliedRate ?? 1)
            transactions.append(imported)
        }

        guard !transactions.isEmpty else { throw StatementImportError.noTransactionData }

        var result = DuplicateDetector(existingFingerprints: options.existingFingerprints).mark(transactions)
        result = InternalTransferDetector.apply(to: result, bankName: options.bankName, stored: options.storedMovements, config: options.ownAccounts, calendar: calendar)
        // Transfer principal remains neutral; its fee is still a real expense.
        var feeTransactions: [ImportedTransaction] = []
        for i in result.indices where result[i].isInternalTransfer && !result[i].isDuplicate {
            guard let fee = feesByFingerprint[result[i].fingerprint], fee > 0 else { continue }
            let tx = result[i]
            result[i].amount += fee
            if let original = result[i].originalAmount { result[i].originalAmount = original + fee / (result[i].fxRate ?? 1) }
            var feeTx = ImportedTransaction(date: tx.date, valueDate: tx.valueDate,
                originalDescription: loc("Transfer fee") + " · " + tx.originalDescription,
                merchantName: loc("Transfer fee"), amount: -fee, balance: nil, currencyCode: tx.currencyCode,
                category: .other, confidence: 1, accountIdentifier: tx.accountIdentifier,
                fingerprint: tx.fingerprint + ":fee", needsReview: false, categoryReason: loc("Transfer fee"),
                bankName: tx.bankName, categorySource: .userRule)
            if let code = tx.originalCurrencyCode { feeTx.originalCurrencyCode = code; feeTx.originalAmount = -fee / (tx.fxRate ?? 1); feeTx.fxRate = tx.fxRate }
            feeTransactions.append(feeTx)
        }
        result += DuplicateDetector(existingFingerprints: options.existingFingerprints).mark(feeTransactions)
        // Re-apply the duplicate rule: a duplicate must never be selected by default.
        result = result.map { var t = $0; if t.isDuplicate { t.shouldImport = false }; return t }
        result.sort { $0.date > $1.date }
        return ParseResult(transactions: result, skipped: skipped)
    }

    // MARK: Account

    /// Only the last four characters are ever kept.
    static func detectAccount(table: SpreadsheetTable, mapping: StatementColumnMapping) -> String? {
        if let column = mapping.accountColumn {
            let counts = Dictionary(grouping: table.values(inColumn: column).filter { !$0.isEmpty }, by: { $0 }).mapValues(\.count)
            if let top = counts.max(by: { $0.value < $1.value })?.key, let last = AccountMask.lastDigits(top) { return last }
        }
        let text = table.preamble.flatMap { $0 }.joined(separator: " ").replacingOccurrences(of: " ", with: "").uppercased()
        if let range = text.range(of: "[A-Z]{2}\\d{2}[A-Z0-9]{10,30}", options: .regularExpression) {
            return AccountMask.lastDigits(String(text[range]))
        }
        return nil
    }
}
