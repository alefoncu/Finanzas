import Foundation
import CoreXLSX
import Compression

/// Reads every worksheet of an .xlsx file into raw grids, locally and in memory only.
enum XLSXStatementParser {
    static let maxRows = 200_000

    static func parse(data: Data) throws -> [RawSheet] {
        guard data.count <= CSVStatementParser.maxBytes else { throw StatementImportError.fileTooLarge }
        guard !data.isEmpty else { throw StatementImportError.emptyFile }
        let file: XLSXFile
        do { file = try XLSXFile(data: data) } catch { throw StatementImportError.corruptedXLSX }

        do {
            let workbooks = try file.parseWorkbooks()
            let shared = try? file.parseSharedStrings()
            let styles = try? file.parseStyles()
            // CoreXLSX cannot read some style sheets (e.g. conditional formats without a number format); without
            // styles every date cell would come out as a serial number and the whole file would be rejected.
            let fallbackDateStyles: Set<Int>? = styles == nil ? XLSXStyleFallback.dateStyleIndices(in: data) : nil
            var sheets: [RawSheet] = []

            for workbook in workbooks {
                for (index, entry) in try file.parseWorksheetPathsAndNames(workbook: workbook).enumerated() {
                    let worksheet = try file.parseWorksheet(at: entry.path)
                    let grid = grid(from: worksheet, shared: shared, styles: styles, fallbackDateStyles: fallbackDateStyles)
                    guard grid.contains(where: { $0.contains { !$0.isEmpty } }) else { continue }
                    sheets.append(RawSheet(name: entry.name ?? loc("Sheet %d", index + 1), rows: grid, numbersAreCanonical: true))
                }
            }
            guard !sheets.isEmpty else { throw StatementImportError.noWorksheets }
            return sheets
        } catch let error as StatementImportError {
            throw error
        } catch {
            throw StatementImportError.corruptedXLSX
        }
    }

    private static func grid(from worksheet: Worksheet, shared: SharedStrings?, styles: Styles?, fallbackDateStyles: Set<Int>?) -> [[String]] {
        var grid: [[String]] = []
        for row in (worksheet.data?.rows ?? []).prefix(maxRows) {
            let rowIndex = Int(row.reference) - 1
            guard rowIndex >= 0 else { continue }
            while grid.count <= rowIndex { grid.append([]) }
            var cells: [String] = []
            for cell in row.cells {
                let column = columnIndex(cell.reference.column.value)
                while cells.count <= column { cells.append("") }
                cells[column] = text(of: cell, shared: shared, styles: styles, fallbackDateStyles: fallbackDateStyles)
            }
            grid[rowIndex] = cells
        }
        return grid
    }

    private static func text(of cell: Cell, shared: SharedStrings?, styles: Styles?, fallbackDateStyles: Set<Int>?) -> String {
        switch cell.type {
        case .sharedString:
            if let shared, let value = cell.stringValue(shared) { return value.trimmingCharacters(in: .whitespacesAndNewlines) }
            return ""
        case .inlineStr:
            return (cell.inlineString?.text ?? cell.value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        case .string, .error:
            return (cell.value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        case .bool:
            return cell.value == "1" ? "TRUE" : "FALSE"
        case .date:
            return String((cell.value ?? "").prefix(10))
        case .number, .none:
            guard let value = cell.value, !value.isEmpty else { return "" }
            if let styles, let serial = Double(value), isDate(cell, styles: styles) {
                return isoDate(fromSerial: serial)
            }
            if let fallbackDateStyles, let index = cell.styleIndex, fallbackDateStyles.contains(index), let serial = Double(value) {
                return isoDate(fromSerial: serial)
            }
            return value
        }
    }

    private static func isDate(_ cell: Cell, styles: Styles) -> Bool {
        guard let id = cell.format(in: styles)?.numberFormatId else { return false }
        if (14...22).contains(id) || (27...36).contains(id) || (45...47).contains(id) || (50...58).contains(id) { return true }
        guard let code = styles.numberFormats?.items.first(where: { $0.id == id })?.formatCode else { return false }
        return looksLikeDateFormat(code)
    }

    static func looksLikeDateFormat(_ code: String) -> Bool {
        var stripped = code.lowercased()
        stripped = stripped.replacingOccurrences(of: "\"[^\"]*\"", with: "", options: .regularExpression)
        stripped = stripped.replacingOccurrences(of: "\\[[^\\]]*\\]", with: "", options: .regularExpression)
        stripped = stripped.replacingOccurrences(of: "\\\\.", with: "", options: .regularExpression)
        return stripped.contains("y") || stripped.contains("d")
    }

    /// Excel serial day number (1900 system) → `yyyy-MM-dd`.
    static func isoDate(fromSerial serial: Double) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        var comps = DateComponents(); comps.year = 1899; comps.month = 12; comps.day = 30
        guard let epoch = calendar.date(from: comps),
              let date = calendar.date(byAdding: .day, value: Int(serial.rounded(.down)), to: epoch) else { return "" }
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// "A" → 0, "B" → 1, "AA" → 26.
    static func columnIndex(_ letters: String) -> Int {
        letters.uppercased().unicodeScalars.reduce(0) { $0 * 26 + Int($1.value) - 64 } - 1
    }
}


/// Minimal reader of `xl/styles.xml`, used only when CoreXLSX fails to parse the style sheet: it answers
/// which cell styles (indices into `cellXfs`) are dates.
enum XLSXStyleFallback {
    static func dateStyleIndices(in xlsx: Data) -> Set<Int>? {
        guard let stylesXML = entry(named: "xl/styles.xml", in: xlsx) else { return nil }
        let reader = StyleReader()
        let parser = XMLParser(data: stylesXML)
        parser.delegate = reader
        parser.shouldProcessNamespaces = false
        guard parser.parse() else { return nil }
        var dates = Set<Int>()
        for (index, formatId) in reader.cellFormatIds.enumerated() {
            let builtin = (14...22).contains(formatId) || (27...36).contains(formatId) || (45...47).contains(formatId) || (50...58).contains(formatId)
            if builtin { dates.insert(index) }
            else if let code = reader.customFormats[formatId], XLSXStatementParser.looksLikeDateFormat(code) { dates.insert(index) }
        }
        return dates
    }

    private final class StyleReader: NSObject, XMLParserDelegate {
        var customFormats: [Int: String] = [:]
        var cellFormatIds: [Int] = []
        private var inCellXfs = false

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            switch name {
            case "numFmt":
                if let id = attributes["numFmtId"].flatMap(Int.init), let code = attributes["formatCode"] { customFormats[id] = code }
            case "cellXfs": inCellXfs = true
            case "xf" where inCellXfs: cellFormatIds.append(attributes["numFmtId"].flatMap(Int.init) ?? 0)
            default: break
            }
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            if name == "cellXfs" { inCellXfs = false }
        }
    }

    /// Reads one entry of a ZIP archive (stored or deflated) straight from memory.
    static func entry(named wanted: String, in zip: Data) -> Data? {
        let bytes = [UInt8](zip)
        func u16(_ o: Int) -> Int { o + 2 <= bytes.count ? Int(bytes[o]) | Int(bytes[o + 1]) << 8 : 0 }
        func u32(_ o: Int) -> Int { o + 4 <= bytes.count ? Int(bytes[o]) | Int(bytes[o + 1]) << 8 | Int(bytes[o + 2]) << 16 | Int(bytes[o + 3]) << 24 : 0 }

        // End of central directory record.
        var eocd = -1
        var i = bytes.count - 22
        while i >= max(0, bytes.count - 22 - 65_536) {
            if u32(i) == 0x0605_4b50 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { return nil }
        let count = u16(eocd + 10)
        var offset = u32(eocd + 16)

        for _ in 0..<count {
            guard u32(offset) == 0x0201_4b50 else { return nil }
            let method = u16(offset + 10)
            let compressedSize = u32(offset + 20)
            let nameLength = u16(offset + 28), extraLength = u16(offset + 30), commentLength = u16(offset + 32)
            let localOffset = u32(offset + 42)
            let nameStart = offset + 46
            guard nameStart + nameLength <= bytes.count else { return nil }
            let name = String(decoding: bytes[nameStart..<nameStart + nameLength], as: UTF8.self)
            offset = nameStart + nameLength + extraLength + commentLength
            guard name == wanted else { continue }

            guard u32(localOffset) == 0x0403_4b50 else { return nil }
            let dataStart = localOffset + 30 + u16(localOffset + 26) + u16(localOffset + 28)
            guard dataStart + compressedSize <= bytes.count else { return nil }
            let payload = Data(bytes[dataStart..<dataStart + compressedSize])
            switch method {
            case 0: return payload
            case 8: return try? (payload as NSData).decompressed(using: .zlib) as Data    // raw DEFLATE
            default: return nil
            }
        }
        return nil
    }
}
