import Foundation

enum StatementImportError: LocalizedError, Equatable {
    case unsupportedFile(String)
    case unreadableFile
    case emptyFile
    case corruptedXLSX
    case noWorksheets
    case noTransactionData
    case missingColumns([String])
    case fileTooLarge

    var errorDescription: String? {
        switch self {
        case .unsupportedFile(let ext): return loc("“.%@” files are not supported. Export your statement as CSV or XLSX.", ext)
        case .unreadableFile: return loc("The file could not be read. Check that it is not open elsewhere or protected.")
        case .emptyFile: return loc("The file is empty.")
        case .corruptedXLSX: return loc("This Excel file looks damaged or is not a valid .xlsx file.")
        case .noWorksheets: return loc("The Excel file has no worksheets.")
        case .noTransactionData: return loc("No bank movements were found. Check that the file is a statement with dates and amounts.")
        case .missingColumns(let names): return loc("Could not find these columns: %@. Choose them manually.", names.joined(separator: ", "))
        case .fileTooLarge: return loc("The file is too large to import (limit 25 MB).")
        }
    }
}

/// Native CSV reader: handles BOM, encodings, `,` `;` tab `|` delimiters, quotes and multi-line fields.
enum CSVStatementParser {
    static let maxBytes = 25 * 1024 * 1024

    static func parse(data: Data) throws -> RawSheet {
        guard data.count <= maxBytes else { throw StatementImportError.fileTooLarge }
        guard !data.isEmpty else { throw StatementImportError.emptyFile }
        guard let text = decode(data) else { throw StatementImportError.unreadableFile }
        let delimiter = detectDelimiter(text)
        let rows = parseRows(text, delimiter: delimiter)
            .filter { row in row.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
        guard !rows.isEmpty else { throw StatementImportError.emptyFile }
        return RawSheet(name: "CSV", rows: rows)
    }

    static func decode(_ data: Data) -> String? {
        var bytes = data
        if bytes.starts(with: [0xEF, 0xBB, 0xBF]) { bytes = bytes.dropFirst(3) }
        if bytes.starts(with: [0xFF, 0xFE]) || bytes.starts(with: [0xFE, 0xFF]) {
            return String(data: bytes, encoding: .utf16)
        }
        return String(data: bytes, encoding: .utf8)
            ?? String(data: bytes, encoding: .windowsCP1252)
            ?? String(data: bytes, encoding: .isoLatin1)
    }

    /// Picks the delimiter that splits most lines into the same number of columns. Decimal commas
    /// inside amounts ("2.850,00") must not beat the real `;` separator, so the score is
    /// (lines sharing the dominant column count) × (that count).
    static func detectDelimiter(_ text: String) -> Character {
        let candidates: [Character] = [";", ",", "\t", "|"]
        let lines = text.split(whereSeparator: \.isNewline).prefix(40)
        var best: (Character, Int) = (",", -1)
        for candidate in candidates {
            var histogram: [Int: Int] = [:]
            for line in lines {
                var inQuotes = false, count = 0
                for ch in line { if ch == "\"" { inQuotes.toggle() } else if ch == candidate && !inQuotes { count += 1 } }
                if count > 0 { histogram[count, default: 0] += 1 }
            }
            guard let dominant = histogram.max(by: { ($0.value, $0.key) < ($1.value, $1.key) }) else { continue }
            let score = dominant.value * dominant.key
            if score > best.1 { best = (candidate, score) }
        }
        return best.0
    }

    static func parseRows(_ text: String, delimiter: Character) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var iterator = text.makeIterator()
        var pending: Character? = iterator.next()

        func endField() { row.append(field); field = "" }
        func endRow() { endField(); rows.append(row); row = [] }

        while let ch = pending {
            pending = iterator.next()
            if inQuotes {
                if ch == "\"" {
                    if pending == "\"" { field.append("\""); pending = iterator.next() } else { inQuotes = false }
                } else { field.append(ch) }
            } else if ch == "\"" && field.isEmpty {
                inQuotes = true
            } else if ch == delimiter {
                endField()
            } else if ch == "\n" || ch == "\r\n" || ch == "\r" {
                endRow()
            } else {
                field.append(ch)
            }
        }
        if !field.isEmpty || !row.isEmpty { endRow() }
        return rows.map { $0.map { $0.trimmingCharacters(in: .whitespaces) } }
    }
}
