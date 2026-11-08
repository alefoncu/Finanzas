import Foundation

/// Finds the header row of a raw sheet and maps its columns, without assuming anything about order.
enum ColumnDetector {

    // MARK: Header normalisation

    /// Lowercase, accent-free, punctuation → spaces: "F. Operación" → "f operacion".
    static func normalizeHeader(_ text: String) -> String {
        MerchantCatalog.tokenized(text).lowercased()
    }

    private enum Field: CaseIterable {
        case date, valueDate, description, amount, debit, credit, balance, currency, account, fee, status
    }

    private static let synonyms: [Field: [String]] = [
        .date: ["fecha", "fecha operacion", "f operacion", "fecha movimiento", "date", "transaction date", "fecha contable", "booking date", "posting date", "completed date", "fecha de finalizacion", "fecha de operacion", "fecha de movimiento"],
        .valueDate: ["fecha valor", "f valor", "value date", "fecha de valor", "started date", "fecha de inicio", "fecha inicio"],
        .description: ["concepto", "descripcion", "detalle", "detalles", "movimiento", "merchant", "description", "reason", "transaction", "details", "concept", "referencia", "reference", "beneficiario"],
        .amount: ["importe", "amount", "cantidad", "monto", "importe eur", "valor"],
        .debit: ["cargo", "cargos", "debit", "debe", "withdrawal", "retiro", "salida"],
        .credit: ["abono", "abonos", "credit", "haber", "deposit", "ingreso", "ingresos", "entrada"],
        .balance: ["saldo", "balance", "disponible", "saldo contable", "available"],
        .currency: ["divisa", "moneda", "currency"],
        .account: ["cuenta", "iban", "account", "numero de cuenta"],
        .fee: ["comision", "comisiones", "fee", "fees"],
        .status: ["state", "status", "estado"]
    ]

    /// Extra text columns appended to the description (type, observations…).
    private static let detailHeaders = ["movimiento", "movement", "observaciones", "comments", "detalle", "detalles", "referencia", "tipo", "type", "notes", "notas", "mensaje"]

    private static func score(_ header: String, for field: Field) -> Double {
        let h = normalizeHeader(header)
        guard !h.isEmpty, let words = synonyms[field] else { return 0 }
        if words.contains(h) { return 1 }
        // Date-family tie-break: "fecha valor" must not be read as the plain date, and vice versa.
        let isValueish = h.contains("valor") || h.contains("value") || h.contains("started") || h.contains("inicio")
        if field == .date && isValueish { return 0 }
        if field == .valueDate && !isValueish { return 0 }
        if field == .amount && (h.contains("saldo") || h.contains("balance") || h.contains("disponible")) { return 0 }
        // Titles with a date word ('fecha movimiento') belong to the date family, never to text fields.
        if (h.contains("fecha") || h.contains("date")) && field != .date && field != .valueDate { return 0 }
        let tokens = Set(h.split(separator: " ").map(String.init))
        for word in words where !word.contains(" ") && tokens.contains(word) { return 0.75 }
        return 0
    }

    // MARK: Header row

    /// Looks at the first rows for the one that reads like column titles and is followed by data.
    static func buildTable(from sheet: RawSheet) -> SpreadsheetTable? {
        let rows = sheet.rows
        guard !rows.isEmpty else { return nil }
        var best: (index: Int, score: Double)?

        for index in 0..<min(rows.count, 40) {
            let row = rows[index]
            let filled = row.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            guard filled.count >= 2 else { continue }
            var matches = 0.0
            var seen = Set<Field>()
            for cell in row {
                for field in Field.allCases where !seen.contains(field) {
                    let s = score(cell, for: field)
                    if s > 0 { matches += s; seen.insert(field); break }
                }
            }
            // The following rows should look like data (some numbers or dates).
            let following = rows.dropFirst(index + 1).prefix(5)
            let dataLike = following.filter { r in r.contains { AmountParser.parse($0) != nil || DateParser.parse($0) != nil } }.count
            let numericRow = filled.allSatisfy { AmountParser.parse($0) != nil }
            let total = matches + (dataLike > 0 ? 0.5 : 0) - (numericRow ? 2 : 0)
            if seen.count >= 2, total > (best?.score ?? 0) { best = (index, total) }
        }

        let headerIndex: Int
        if let best { headerIndex = best.index } else {
            // No recognisable titles: take the first row followed by rows with a date and a number.
            guard let fallback = rows.indices.first(where: { i in
                let next = rows.dropFirst(i + 1).prefix(3)
                return next.count >= 1 && next.allSatisfy { r in r.contains { DateParser.parse($0) != nil } && r.contains { AmountParser.parse($0) != nil } }
            }) else { return nil }
            headerIndex = max(0, fallback - 1)
            if fallback == 0 {
                let width = rows.map(\.count).max() ?? 0
                let headers = (0..<width).map { loc("Column %d", $0 + 1) }
                return SpreadsheetTable(sheetName: sheet.name, headers: headers, rows: rows, preamble: [], numbersAreCanonical: sheet.numbersAreCanonical)
            }
        }

        let width = max(rows[headerIndex].count, rows.dropFirst(headerIndex + 1).prefix(50).map(\.count).max() ?? 0)
        var headers = rows[headerIndex]
        while headers.count < width { headers.append("") }
        headers = headers.enumerated().map { $1.isEmpty ? loc("Column %d", $0 + 1) : $1 }
        let data = Array(rows.dropFirst(headerIndex + 1))
        return SpreadsheetTable(
            sheetName: sheet.name, headers: headers, rows: data,
            preamble: Array(rows.prefix(headerIndex)), numbersAreCanonical: sheet.numbersAreCanonical
        )
    }

    // MARK: Mapping

    static func detectMapping(for table: SpreadsheetTable) -> StatementColumnMapping {
        var mapping = StatementColumnMapping()
        var used = Set<Int>()
        var quality: [Field: Double] = [:]

        func claim(_ field: Field, minimum: Double = 0.7) -> Int? {
            var best: (Int, Double)?
            for (index, header) in table.headers.enumerated() where !used.contains(index) {
                let s = score(header, for: field)
                if s >= minimum, s > (best?.1 ?? 0) { best = (index, s) }
            }
            guard let best else { return nil }
            used.insert(best.0)
            quality[field] = best.1
            return best.0
        }

        mapping.dateColumn = claim(.date)
        mapping.valueDateColumn = claim(.valueDate)
        mapping.amountColumn = claim(.amount)
        mapping.debitColumn = claim(.debit)
        mapping.creditColumn = claim(.credit)
        mapping.balanceColumn = claim(.balance)
        mapping.currencyColumn = claim(.currency)
        mapping.accountColumn = claim(.account)
        mapping.feeColumn = claim(.fee)
        mapping.statusColumn = claim(.status)
        mapping.descriptionColumn = claim(.description)

        // A plain "amount" column wins over separate debit/credit columns when both exist.
        if mapping.amountColumn != nil { mapping.debitColumn = nil; mapping.creditColumn = nil }

        // Data-pattern fallbacks for columns whose titles were not recognised.
        let sample = 60
        if mapping.dateColumn == nil, let c = bestColumn(table, excluding: used, sample: sample, where: { DateParser.parse($0) != nil }) {
            mapping.dateColumn = c; used.insert(c); quality[.date] = 0.5
        }
        if !mapping.hasAmountSource, let c = bestColumn(table, excluding: used, sample: sample, where: { AmountParser.parse($0) != nil && DateParser.parse($0) == nil }) {
            mapping.amountColumn = c; used.insert(c); quality[.amount] = 0.5
        }
        if mapping.descriptionColumn == nil, let c = longestTextColumn(table, excluding: used) {
            mapping.descriptionColumn = c; used.insert(c); quality[.description] = 0.5
        }

        // Extra descriptive columns, appended so the original text is never lost.
        mapping.detailColumns = table.headers.enumerated().compactMap { index, header in
            !used.contains(index) && detailHeaders.contains(normalizeHeader(header)) ? index : nil
        }

        let dateQ = quality[.date] ?? 0
        let amountQ = quality[.amount] ?? max(quality[.debit] ?? 0, quality[.credit] ?? 0)
        let descQ = quality[.description] ?? 0
        mapping.confidence = dateQ * 0.35 + amountQ * 0.35 + descQ * 0.30
        return mapping
    }

    private static func bestColumn(_ table: SpreadsheetTable, excluding used: Set<Int>, sample: Int, where predicate: (String) -> Bool) -> Int? {
        var best: (Int, Double)?
        for index in 0..<table.columnCount where !used.contains(index) {
            let values = table.values(inColumn: index, limit: sample).filter { !$0.isEmpty }
            guard values.count >= 1 else { continue }
            let ratio = Double(values.filter(predicate).count) / Double(values.count)
            if ratio >= 0.8, ratio > (best?.1 ?? 0) { best = (index, ratio) }
        }
        return best?.0
    }

    private static func longestTextColumn(_ table: SpreadsheetTable, excluding used: Set<Int>) -> Int? {
        var best: (Int, Double)?
        for index in 0..<table.columnCount where !used.contains(index) {
            let values = table.values(inColumn: index, limit: 60).filter { !$0.isEmpty }
            guard !values.isEmpty else { continue }
            let textual = values.filter { AmountParser.parse($0) == nil && DateParser.parse($0) == nil }
            guard Double(textual.count) / Double(values.count) >= 0.7 else { continue }
            let avg = Double(textual.map(\.count).reduce(0, +)) / Double(max(textual.count, 1))
            if avg > (best?.1 ?? 0) { best = (index, avg) }
        }
        return best?.0
    }
}
