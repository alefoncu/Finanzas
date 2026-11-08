import Foundation
import SwiftData
import CryptoKit

enum InvestmentStatementKind: String {
    case securities, cfd, crypto, metals
    var title: String {
        switch self {
        case .securities: return loc("Securities statement")
        case .cfd: return loc("CFD statement")
        case .crypto: return loc("Crypto statement")
        case .metals: return loc("Metals statement")
        }
    }
}

struct ImportedInvestmentActivity: Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var symbol: String
    var originalType: String
    var type: InvestmentTransactionType
    var quantity: Double
    var price: Double
    var amount: Double?
    var currency: String
    var fxRate: Double?
    var fees: Double
    var fingerprint: String
    var sourceRow: Int
    var notes: String
    var isDuplicate = false
    var shouldImport = true
    var hasKnownAmount: Bool
}

struct InvestmentStatementPreview {
    var kind: InvestmentStatementKind
    var activities: [ImportedInvestmentActivity]
    var skipped = 0
}

/// Investment exports are ledgers, never bank income/expense lists. All parsing is local.
enum InvestmentStatementImportService {
    static func kind(of table: SpreadsheetTable) -> InvestmentStatementKind? {
        let headers = Set(table.headers.map(ColumnDetector.normalizeHeader))
        if headers.isSuperset(of: ["date", "symbol", "margin", "total amount"]) { return .cfd }
        if headers.isSuperset(of: ["date", "ticker", "quantity", "total amount"]) { return .securities }
        if headers.isSuperset(of: ["symbol", "type", "quantity", "value", "fees", "date"]) { return .crypto }
        if let column = table.headers.firstIndex(where: { ["divisa", "currency"].contains(ColumnDetector.normalizeHeader($0)) }),
           table.values(inColumn: column).contains(where: { ["XAG", "XAU"].contains($0.uppercased()) }) { return .metals }
        return nil
    }

    static func parse(table: SpreadsheetTable, fileName: String, calendar: Calendar = .current) throws -> InvestmentStatementPreview {
        guard let kind = kind(of: table) else { throw StatementImportError.noTransactionData }
        let columns = table.headers.map(ColumnDetector.normalizeHeader)
        func cell(_ row: [String], _ keys: [String]) -> String {
            for key in keys { if let index = columns.firstIndex(of: key) { return table.cell(row, index) } }
            return ""
        }
        let hint: AmountParser.DecimalHint = kind == .crypto ? .comma : .dot
        var activities: [ImportedInvestmentActivity] = []
        var skipped = 0
        var occurrences: [String: Int] = [:]
        for (index, row) in table.rows.enumerated() {
            if row.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) { continue }
            let dateText = cell(row, ["date", "fecha de inicio"])
            guard let date = timestamp(dateText, calendar: calendar) else { skipped += 1; continue }
            let originalType = cell(row, ["type", "tipo"])
            let normalized = MerchantCatalog.tokenized(originalType)
            let valueText = cell(row, ["total amount", "value", "importe"])
            let value = AmountParser.parse(valueText, hint: hint)
            let quantityText = cell(row, ["quantity"])
            var quantity = AmountParser.parse(quantityText, hint: hint) ?? 0
            var symbol = cell(row, ["ticker", "symbol"]).uppercased()
            var currency = cell(row, ["currency", "divisa"]).uppercased()
            if currency.isEmpty { currency = valueText.contains("$") ? "USD" : "EUR" }
            let priceText = cell(row, ["price per share", "price"])
            var price = AmountParser.parse(priceText, hint: hint) ?? 0
            let rawFee = abs(AmountParser.parse(cell(row, ["fees", "comision"]), hint: hint) ?? 0)
            var fees = 0.0
            var knownAmount = value != nil
            let type: InvestmentTransactionType
            var notes = "\(fileName) · \(loc("Row")) \(index + table.preamble.count + 2)\n\(originalType)"
            if kind == .crypto { notes += "\n[crypto]" }
            if kind == .metals {
                guard let value, ["XAG", "XAU"].contains(currency), value != 0 else { skipped += 1; continue }
                symbol = currency
                type = value > 0 ? .buy : .sell
                quantity = abs(value)
                price = 0
                knownAmount = false
                notes += "\n" + loc("Metal units, not cash. Price and earlier purchase cost need confirmation.")
                notes += "\n\(loc("Fee")): \(rawFee) \(currency)"
                currency = "EUR" // price is unknown; the physical unit is retained in symbol/quantity/notes.
            } else if normalized.hasPrefix("BUY") || normalized.hasPrefix("COMPRA") {
                type = .buy
            } else if normalized.hasPrefix("SELL") || normalized.hasPrefix("VENTA") { type = .sell }
            else if normalized == "DIVIDEND" { type = .dividend }
            else if ["CASH TOP UP", "OTRO", "STAKING", "RECOMPENSA DE STAKING"].contains(normalized) { type = .deposit }
            else if ["CASH WITHDRAWAL", "ENVIO"].contains(normalized) { type = .withdrawal }
            else if ["COMMISSION CHARGE", "OVERNIGHT FEE"].contains(normalized) { type = .fee }
            else { skipped += 1; continue }

            if kind != .metals {
                if type.changesQuantity {
                    guard quantity.isFinite, quantity > 0, let value, value.isFinite else { skipped += 1; continue }
                    if kind == .securities {
                        // Execution costs already affect Total Amount. Effective ledger price preserves the exact cash amount.
                        price = abs(value) / quantity
                    } else if kind == .crypto {
                        // Value is the gross purchase; fees are in the same currency only when their symbol matches.
                        let feeText = cell(row, ["fees"])
                        let feeCurrency = feeText.contains("$") ? "USD" : "EUR"
                        if feeCurrency == currency { fees = rawFee }
                        notes += "\n" + loc("Gross units from the statement; current holdings need confirmation.")
                    }
                    // CFD uses execution price; commission rows are separate and must not be subtracted twice.
                    guard price.isFinite, price >= 0 else { skipped += 1; continue }
                } else {
                    price = abs(value ?? 0)
                    // Preserve staking/reward units without treating them as new purchases or inventing their value.
                    if !["STAKING", "RECOMPENSA DE STAKING", "ENVIO"].contains(normalized) { quantity = 0 }
                }
                if symbol.isEmpty { symbol = kind == .cfd ? "CFD-CASH" : "PORTFOLIO-CASH" }
            }
            guard price.isFinite, quantity.isFinite, quantity >= 0 else { skipped += 1; continue }
            let rawFX = AmountParser.parse(cell(row, ["fx rate"]), hint: .dot)
            let fx: Double? = currency == "EUR" ? 1 : rawFX.flatMap { $0.isFinite && $0 > 0 ? 1 / $0 : nil }
            let identity = [kind.rawValue, String(date.timeIntervalSince1970), symbol, normalized, quantityText, valueText, cell(row, ["fees", "comision"]), currency].joined(separator: "|")
            occurrences[identity, default: 0] += 1
            let hash = SHA256.hash(data: Data((identity + "|\(occurrences[identity]!)").utf8)).map { String(format: "%02x", $0) }.joined()
            activities.append(ImportedInvestmentActivity(date: date, symbol: symbol, originalType: originalType, type: type,
                quantity: quantity, price: price, amount: kind == .metals ? nil : value.map(abs), currency: currency,
                fxRate: fx, fees: fees, fingerprint: hash, sourceRow: index + table.preamble.count + 2,
                notes: notes, hasKnownAmount: knownAmount))
        }
        guard !activities.isEmpty else { throw StatementImportError.noTransactionData }
        return InvestmentStatementPreview(kind: kind, activities: activities, skipped: skipped)
    }

    /// Retain timestamps for trade identity, including UTC-to-local midnight crossings and Spanish textual months.
    static func timestamp(_ raw: String, calendar: Calendar) -> Date? {
        if raw.contains("T") {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: raw) { return date }
            formatter.formatOptions = [.withInternetDateTime]
            if let date = formatter.date(from: raw) { return date }
        }
        guard let day = DateParser.parse(raw, order: .dayFirst, calendar: calendar) else { return nil }
        guard let range = raw.range(of: #"\d{1,2}:\d{2}:\d{2}"#, options: .regularExpression) else { return day }
        let parts = raw[range].split(separator: ":").compactMap { Int($0) }
        guard parts.count == 3, parts[0] < 24, parts[1] < 60, parts[2] < 60 else { return nil }
        return calendar.date(bySettingHour: parts[0], minute: parts[1], second: parts[2], of: day)
    }

    static func markDuplicates(_ preview: InvestmentStatementPreview, fileName: String, existing: [InvestmentTransaction]) -> InvestmentStatementPreview {
        var result = preview
        let fingerprints = Set(existing.compactMap(\.importFingerprint))
        var used = Set<UUID>()
        for i in result.activities.indices {
            let item = result.activities[i]
            let match = existing.first { tx in
                guard !used.contains(tx.id) else { return false }
                if tx.importFingerprint == item.fingerprint { return true }
                guard tx.importFingerprint == nil else { return false }
                // Compatibility with earlier local imports: exact file and source row, plus exact timestamp.
                let oldRow = "\(fileName) · fila \(item.sourceRow) ·"
                if tx.notes.hasPrefix(oldRow), abs(tx.date.timeIntervalSince(item.date)) < 1 { return true }
                return tx.symbol == item.symbol && tx.date == item.date && tx.transactionType == item.type
                    && abs(tx.quantity - item.quantity) < 1e-12 && abs(tx.grossAmount - (item.amount ?? item.quantity * item.price)) < 1e-7
            }
            if fingerprints.contains(item.fingerprint) || match != nil {
                result.activities[i].isDuplicate = true
                result.activities[i].shouldImport = false
                if let match { used.insert(match.id) }
            }
        }
        return result
    }

    /// Records activity only after a preview. A partial ledger never overwrites a verified holding snapshot.
    static func commit(_ preview: InvestmentStatementPreview, fileName: String, in context: ModelContext) throws -> ImportCommitResult {
        let existing = try context.fetch(FetchDescriptor<InvestmentTransaction>())
        let checked = markDuplicates(preview, fileName: fileName, existing: existing)
        var positions = try context.fetch(FetchDescriptor<InvestmentPosition>())
        var result = ImportCommitResult()
        do {
            for (original, item) in zip(preview.activities, checked.activities) where original.shouldImport {
                if item.isDuplicate { result.duplicatesIgnored += 1; continue }
                let position: InvestmentPosition
                if let found = positions.first(where: { $0.symbol == item.symbol && $0.currencyCode == item.currency }) { position = found }
                else {
                    position = InvestmentPosition(symbol: item.symbol, name: item.symbol, assetType: preview.kind == .crypto ? .crypto : .other,
                        quantity: 0, averagePurchasePrice: 0, currentPrice: 0, currencyCode: item.currency,
                        averageFXRateToEUR: item.fxRate ?? 0, currentFXRateToEUR: item.fxRate ?? 0, lastPriceUpdate: item.date)
                    position.isIncompleteHistory = true
                    context.insert(position); positions.append(position)
                }
                if preview.kind == .crypto && position.assetType == .other { position.assetType = .crypto }
                let tx = InvestmentTransaction(positionID: position.id, symbol: item.symbol, date: item.date, type: item.type,
                    quantity: item.quantity, price: item.price, currencyCode: item.currency, fxRateToEUR: item.fxRate ?? 0,
                    fees: item.fees, notes: item.notes)
                tx.importFingerprint = item.fingerprint
                tx.originalTypeRawValue = item.originalType
                tx.hasKnownAmount = item.hasKnownAmount
                context.insert(tx); result.imported += 1
            }
            result.duplicatesIgnored += preview.activities.filter { $0.isDuplicate && !$0.shouldImport }.count
            try context.save()
            return result
        } catch { context.rollback(); throw error }
    }
}
