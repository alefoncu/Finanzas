import Foundation

/// A raw grid of cell texts, as read from a CSV file or one XLSX worksheet.
struct RawSheet: Equatable {
    let name: String
    let rows: [[String]]
    /// XLSX numbers are stored in canonical `1234.56` form, so they never need locale guessing.
    var numbersAreCanonical = false
}

/// Common intermediate representation for CSV and XLSX. Never converted straight to transactions.
struct SpreadsheetTable: Equatable {
    let sheetName: String
    let headers: [String]
    let rows: [[String]]
    /// Rows above the header (bank name, holder, IBAN, period…), kept to look for the account.
    var preamble: [[String]] = []
    var numbersAreCanonical = false

    var columnCount: Int { headers.count }

    func values(inColumn index: Int, limit: Int = .max) -> [String] {
        rows.prefix(limit).map { index < $0.count ? $0[index] : "" }
    }

    func cell(_ row: [String], _ index: Int?) -> String {
        guard let index, index >= 0, index < row.count else { return "" }
        return row[index].trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
