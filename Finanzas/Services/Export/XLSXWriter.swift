import Foundation

// Minimal, dependency-free .xlsx writer (SpreadsheetML + stored ZIP). UI-free so it can be unit tested.

// MARK: - Style

struct XLSXBorder: Hashable {
    var style: String   // thin, medium, thick, hair
    var color: String   // RRGGBB
}

enum XLSXHAlign: String { case general, left, center, right }

struct XLSXStyle: Hashable {
    var fontName = "Arial"
    var fontSize: Double = 10
    var bold = false
    var italic = false
    var fontColor = "17181C"
    var fill: String?
    var numFmt: String?          // custom format code
    var builtinNumFmt: Int?      // e.g. 14 = locale short date
    var h: XLSXHAlign = .general
    var wrap = false
    var indent = 0
    var top: XLSXBorder?
    var bottom: XLSXBorder?
    var left: XLSXBorder?
    var right: XLSXBorder?
}

private final class XLSXStyleSheet {
    private var fonts: [String] = []
    private var fills: [String] = ["<fill><patternFill patternType=\"none\"/></fill>", "<fill><patternFill patternType=\"gray125\"/></fill>"]
    private var borders: [String] = ["<border><left/><right/><top/><bottom/><diagonal/></border>"]
    private var numFmts: [String: Int] = [:]
    private var xfs: [String] = []
    private var cache: [XLSXStyle: Int] = [:]

    init() { _ = index(XLSXStyle()) }

    private func slot(_ xml: String, in list: inout [String]) -> Int {
        if let i = list.firstIndex(of: xml) { return i }
        list.append(xml); return list.count - 1
    }

    func index(_ s: XLSXStyle) -> Int {
        if let i = cache[s] { return i }
        let font = "<font>\(s.bold ? "<b/>" : "")\(s.italic ? "<i/>" : "")<sz val=\"\(s.fontSize)\"/><color rgb=\"FF\(s.fontColor)\"/><name val=\"\(s.fontName)\"/><family val=\"2\"/></font>"
        let fontId = slot(font, in: &fonts)
        var fillId = 0
        if let f = s.fill { fillId = slot("<fill><patternFill patternType=\"solid\"><fgColor rgb=\"FF\(f)\"/><bgColor indexed=\"64\"/></patternFill></fill>", in: &fills) }
        func edge(_ tag: String, _ b: XLSXBorder?) -> String {
            guard let b else { return "<\(tag)/>" }
            return "<\(tag) style=\"\(b.style)\"><color rgb=\"FF\(b.color)\"/></\(tag)>"
        }
        let borderXML = "<border>\(edge("left", s.left))\(edge("right", s.right))\(edge("top", s.top))\(edge("bottom", s.bottom))<diagonal/></border>"
        let borderId = slot(borderXML, in: &borders)
        var fmtId = s.builtinNumFmt ?? 0
        if let code = s.numFmt {
            if let id = numFmts[code] { fmtId = id } else { fmtId = 164 + numFmts.count; numFmts[code] = fmtId }
        }
        let align = "<alignment horizontal=\"\(s.h.rawValue)\" vertical=\"center\"\(s.wrap ? " wrapText=\"1\"" : "")\(s.indent > 0 ? " indent=\"\(s.indent)\"" : "")/>"
        let xf = "<xf numFmtId=\"\(fmtId)\" fontId=\"\(fontId)\" fillId=\"\(fillId)\" borderId=\"\(borderId)\" xfId=\"0\" applyNumberFormat=\"1\" applyFont=\"1\" applyFill=\"1\" applyBorder=\"1\" applyAlignment=\"1\">\(align)</xf>"
        xfs.append(xf)
        cache[s] = xfs.count - 1
        return xfs.count - 1
    }

    /// Differential styles used by conditional formatting; the order is part of the contract (see `XLSXDxf`).
    private static let dxfs = [
        "<dxf><font><color rgb=\"FFD9605A\"/></font></dxf>",
        "<dxf><font><color rgb=\"FF1F9E7E\"/></font></dxf>",
        "<dxf><fill><patternFill patternType=\"solid\"><fgColor rgb=\"FFF5F5F2\"/><bgColor rgb=\"FFF5F5F2\"/></patternFill></fill></dxf>",
        "<dxf><font><b/><color rgb=\"FFC0392B\"/></font><fill><patternFill patternType=\"solid\"><fgColor rgb=\"FFFBE4E2\"/><bgColor rgb=\"FFFBE4E2\"/></patternFill></fill></dxf>"
    ]

    var xml: String {
        let fmts = numFmts.sorted { $0.value < $1.value }.map { "<numFmt numFmtId=\"\($0.value)\" formatCode=\"\(XLSXEscape.attr($0.key))\"/>" }.joined()
        return "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><styleSheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\">"
            + (fmts.isEmpty ? "" : "<numFmts count=\"\(numFmts.count)\">\(fmts)</numFmts>")
            + "<fonts count=\"\(fonts.count)\">\(fonts.joined())</fonts><fills count=\"\(fills.count)\">\(fills.joined())</fills>"
            + "<borders count=\"\(borders.count)\">\(borders.joined())</borders>"
            + "<cellStyleXfs count=\"1\"><xf numFmtId=\"0\" fontId=\"0\" fillId=\"0\" borderId=\"0\"/></cellStyleXfs>"
            + "<cellXfs count=\"\(xfs.count)\">\(xfs.joined())</cellXfs>"
            + "<cellStyles count=\"1\"><cellStyle name=\"Normal\" xfId=\"0\" builtinId=\"0\"/></cellStyles>"
            + "<dxfs count=\"\(Self.dxfs.count)\">\(Self.dxfs.joined())</dxfs></styleSheet>"
    }
}

enum XLSXDxf { static let red = 0, green = 1, band = 2, alert = 3 }

enum XLSXEscape {
    static func text(_ s: String) -> String {
        var out = ""
        for ch in s.unicodeScalars {
            switch ch {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            default:
                // XML 1.0 forbids most control characters.
                if ch.value < 0x20 && ch != "\n" && ch != "\t" && ch != "\r" { continue }
                out.unicodeScalars.append(ch)
            }
        }
        return out
    }
    static func attr(_ s: String) -> String { text(s).replacingOccurrences(of: "\"", with: "&quot;") }
}

// MARK: - Cells

struct XLSXRun { var text: String; var color: String?; var bold = false }

enum XLSXValue {
    case blank
    case text(String)
    case rich([XLSXRun])
    case number(Double)
    case date(Date)
}

struct XLSXCell {
    var value: XLSXValue
    var style: XLSXStyle
    /// Excel formula without the leading "="; `value` is then the cached result.
    var formula: String?
}

enum XLSXRef {
    static func column(_ index: Int) -> String {   // 1-based
        var n = index, s = ""
        while n > 0 { let r = (n - 1) % 26; s = String(UnicodeScalar(UInt8(65 + r))) + s; n = (n - 1) / 26 }
        return s
    }
    static func cell(_ row: Int, _ col: Int, absolute: Bool = false) -> String {
        absolute ? "$\(column(col))$\(row)" : "\(column(col))\(row)"
    }
    static func serial(_ date: Date) -> Double {
        let offset = Double(TimeZone.current.secondsFromGMT(for: date))
        return (date.timeIntervalSince1970 + offset) / 86_400 + 25_569
    }
}

// MARK: - Charts

struct XLSXChartSeries {
    var name: String
    var nameRef: String
    var categoriesRef: String
    var valuesRef: String
    var categories: [String]
    var values: [Double]
    var color: String
    var pointColors: [String]?
}

struct XLSXChart {
    enum Kind { case column, bar }
    var kind: Kind
    var title: String
    var series: [XLSXChartSeries]
    /// Zero-based anchor: from (col,row) to (col,row).
    var from: (col: Int, row: Int)
    var to: (col: Int, row: Int)
    var valueFormat = "#,##0"
}

// MARK: - Sheet

final class XLSXSheet {
    let name: String
    var tabColor: String?
    var showGridLines = false
    var zoom = 100
    var columnWidths: [Int: Double] = [:]
    var rowHeights: [Int: Double] = [:]
    var cells: [Int: [Int: XLSXCell]] = [:]
    var merges: [String] = []
    var freezeRows = 0
    var autoFilter: String?
    var conditionals: [(sqref: String, rules: [String])] = []   // "%P" is replaced by the priority
    var validations: [String] = []
    var charts: [XLSXChart] = []

    init(name: String) { self.name = name }

    var quotedName: String { "'" + name.replacingOccurrences(of: "'", with: "''") + "'" }

    func set(_ row: Int, _ col: Int, _ value: XLSXValue, _ style: XLSXStyle = XLSXStyle(), formula: String? = nil) {
        cells[row, default: [:]][col] = XLSXCell(value: value, style: style, formula: formula)
    }

    func merge(_ r1: Int, _ c1: Int, _ r2: Int, _ c2: Int, style: XLSXStyle) {
        for r in r1...r2 { for c in c1...c2 where cells[r]?[c] == nil { set(r, c, .blank, style) } }
        merges.append("\(XLSXRef.cell(r1, c1)):\(XLSXRef.cell(r2, c2))")
    }

    func addList(_ sqref: String, formula: String) {
        validations.append("<dataValidation type=\"list\" allowBlank=\"1\" showErrorMessage=\"1\" sqref=\"\(sqref)\"><formula1>\(XLSXEscape.text(formula))</formula1></dataValidation>")
    }

    func addWholeYearList(_ sqref: String, years: [Int]) {
        addList(sqref, formula: "\"" + years.map(String.init).joined(separator: ",") + "\"")
    }

    fileprivate func xml(styles: XLSXStyleSheet, drawingRId: String?) -> String {
        var rows = ""
        let maxRow = cells.keys.max() ?? 1
        var maxCol = 1
        for r in cells.keys.sorted() {
            let cols = cells[r]!
            maxCol = max(maxCol, cols.keys.max() ?? 1)
            let ht = rowHeights[r].map { " ht=\"\($0)\" customHeight=\"1\"" } ?? ""
            rows += "<row r=\"\(r)\"\(ht)>"
            for c in cols.keys.sorted() { rows += cellXML(r, c, cols[c]!, styles) }
            rows += "</row>"
        }
        // Rows that only carry a custom height.
        let colsXML = columnWidths.isEmpty ? "" : "<cols>" + columnWidths.sorted { $0.key < $1.key }
            .map { "<col min=\"\($0.key)\" max=\"\($0.key)\" width=\"\($0.value)\" customWidth=\"1\"/>" }.joined() + "</cols>"

        var pane = ""
        if freezeRows > 0 {
            pane = "<pane ySplit=\"\(freezeRows)\" topLeftCell=\"A\(freezeRows + 1)\" activePane=\"bottomLeft\" state=\"frozen\"/><selection pane=\"bottomLeft\"/>"
        }
        var out = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><worksheet xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\">"
        out += "<sheetPr>\(tabColor.map { "<tabColor rgb=\"FF\($0)\"/>" } ?? "")<pageSetUpPr fitToPage=\"1\"/></sheetPr>"
        out += "<dimension ref=\"A1:\(XLSXRef.cell(maxRow, maxCol))\"/>"
        out += "<sheetViews><sheetView \(showGridLines ? "" : "showGridLines=\"0\" ")zoomScale=\"\(zoom)\" zoomScaleNormal=\"\(zoom)\" workbookViewId=\"0\">\(pane)</sheetView></sheetViews>"
        out += "<sheetFormatPr defaultRowHeight=\"15\"/>\(colsXML)<sheetData>\(rows)</sheetData>"
        if let autoFilter { out += "<autoFilter ref=\"\(autoFilter)\"/>" }
        if !merges.isEmpty { out += "<mergeCells count=\"\(merges.count)\">" + merges.map { "<mergeCell ref=\"\($0)\"/>" }.joined() + "</mergeCells>" }
        var priority = 1
        for cf in conditionals {
            out += "<conditionalFormatting sqref=\"\(cf.sqref)\">"
            for rule in cf.rules { out += rule.replacingOccurrences(of: "%P", with: String(priority)); priority += 1 }
            out += "</conditionalFormatting>"
        }
        if !validations.isEmpty { out += "<dataValidations count=\"\(validations.count)\">\(validations.joined())</dataValidations>" }
        out += "<pageMargins left=\"0.5\" right=\"0.5\" top=\"0.6\" bottom=\"0.6\" header=\"0.3\" footer=\"0.3\"/>"
        out += "<pageSetup paperSize=\"9\" orientation=\"landscape\" fitToWidth=\"1\" fitToHeight=\"0\"/>"
        if let drawingRId { out += "<drawing r:id=\"\(drawingRId)\"/>" }
        return out + "</worksheet>"
    }

    private func cellXML(_ r: Int, _ c: Int, _ cell: XLSXCell, _ styles: XLSXStyleSheet) -> String {
        let ref = XLSXRef.cell(r, c)
        let s = styles.index(cell.style)
        let f = cell.formula.map { "<f>\(XLSXEscape.text($0))</f>" } ?? ""
        switch cell.value {
        case .blank:
            return "<c r=\"\(ref)\" s=\"\(s)\"/>"
        case .number(let n):
            guard n.isFinite else { return "<c r=\"\(ref)\" s=\"\(s)\"/>" }
            return "<c r=\"\(ref)\" s=\"\(s)\">\(f)<v>\(n)</v></c>"
        case .date(let d):
            return "<c r=\"\(ref)\" s=\"\(s)\">\(f)<v>\(XLSXRef.serial(d))</v></c>"
        case .text(let t):
            if cell.formula != nil { return "<c r=\"\(ref)\" s=\"\(s)\" t=\"str\">\(f)<v>\(XLSXEscape.text(t))</v></c>" }
            return "<c r=\"\(ref)\" s=\"\(s)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(XLSXEscape.text(t))</t></is></c>"
        case .rich(let runs):
            let body = runs.map { run -> String in
                var rpr = "<rPr>"
                if run.bold || cell.style.bold { rpr += "<b/>" }
                rpr += "<sz val=\"\(cell.style.fontSize)\"/><color rgb=\"FF\(run.color ?? cell.style.fontColor)\"/><rFont val=\"\(cell.style.fontName)\"/></rPr>"
                return "<r>\(rpr)<t xml:space=\"preserve\">\(XLSXEscape.text(run.text))</t></r>"
            }.joined()
            return "<c r=\"\(ref)\" s=\"\(s)\" t=\"inlineStr\"><is>\(body)</is></c>"
        }
    }
}

// MARK: - Workbook

final class XLSXWorkbook {
    var title = ""
    var creator = "Finanzas"
    private(set) var sheets: [XLSXSheet] = []

    func addSheet(_ name: String) -> XLSXSheet {
        let sheet = XLSXSheet(name: String(name.prefix(31)))
        sheets.append(sheet)
        return sheet
    }

    func data() -> Data {
        let styles = XLSXStyleSheet()
        var zip = XLSXZip()
        let header = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>"
        let nsR = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"

        var overrides = ""
        var sheetEntries = "", workbookRels = ""
        var chartCounter = 0, drawingCounter = 0
        var sheetParts: [(String, String)] = []
        var extraParts: [(String, String)] = []

        for (i, sheet) in sheets.enumerated() {
            let n = i + 1
            var drawingRId: String?
            if !sheet.charts.isEmpty {
                drawingCounter += 1
                drawingRId = "rId1"
                var anchors = "", drawingRels = ""
                for (k, chart) in sheet.charts.enumerated() {
                    chartCounter += 1
                    let rid = "rId\(k + 1)"
                    drawingRels += "<Relationship Id=\"\(rid)\" Type=\"\(nsR)/chart\" Target=\"../charts/chart\(chartCounter).xml\"/>"
                    extraParts.append(("xl/charts/chart\(chartCounter).xml", Self.chartXML(chart, sheet: sheet)))
                    overrides += "<Override PartName=\"/xl/charts/chart\(chartCounter).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.drawingml.chart+xml\"/>"
                    anchors += "<xdr:twoCellAnchor><xdr:from><xdr:col>\(chart.from.col)</xdr:col><xdr:colOff>95250</xdr:colOff><xdr:row>\(chart.from.row)</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:from><xdr:to><xdr:col>\(chart.to.col)</xdr:col><xdr:colOff>0</xdr:colOff><xdr:row>\(chart.to.row)</xdr:row><xdr:rowOff>0</xdr:rowOff></xdr:to><xdr:graphicFrame macro=\"\"><xdr:nvGraphicFramePr><xdr:cNvPr id=\"\(k + 2)\" name=\"Chart \(k + 1)\"/><xdr:cNvGraphicFramePr/></xdr:nvGraphicFramePr><xdr:xfrm><a:off x=\"0\" y=\"0\"/><a:ext cx=\"0\" cy=\"0\"/></xdr:xfrm><a:graphic><a:graphicData uri=\"http://schemas.openxmlformats.org/drawingml/2006/chart\"><c:chart xmlns:c=\"http://schemas.openxmlformats.org/drawingml/2006/chart\" r:id=\"\(rid)\"/></a:graphicData></a:graphic></xdr:graphicFrame><xdr:clientData/></xdr:twoCellAnchor>"
                }
                extraParts.append(("xl/drawings/drawing\(drawingCounter).xml", header + "<xdr:wsDr xmlns:xdr=\"http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing\" xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\" xmlns:r=\"\(nsR)\">\(anchors)</xdr:wsDr>"))
                extraParts.append(("xl/drawings/_rels/drawing\(drawingCounter).xml.rels", header + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">\(drawingRels)</Relationships>"))
                extraParts.append(("xl/worksheets/_rels/sheet\(n).xml.rels", header + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"\(nsR)/drawing\" Target=\"../drawings/drawing\(drawingCounter).xml\"/></Relationships>"))
                overrides += "<Override PartName=\"/xl/drawings/drawing\(drawingCounter).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.drawing+xml\"/>"
            }
            sheetParts.append(("xl/worksheets/sheet\(n).xml", sheet.xml(styles: styles, drawingRId: drawingRId)))
            overrides += "<Override PartName=\"/xl/worksheets/sheet\(n).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
            sheetEntries += "<sheet name=\"\(XLSXEscape.attr(sheet.name))\" sheetId=\"\(n)\" r:id=\"rId\(n)\"/>"
            workbookRels += "<Relationship Id=\"rId\(n)\" Type=\"\(nsR)/worksheet\" Target=\"worksheets/sheet\(n).xml\"/>"
        }
        workbookRels += "<Relationship Id=\"rId\(sheets.count + 1)\" Type=\"\(nsR)/styles\" Target=\"styles.xml\"/>"

        // Filtered ranges need a hidden defined name for Excel to keep the filter buttons consistent.
        var definedNames = ""
        for (i, s) in sheets.enumerated() {
            if let af = s.autoFilter {
                let parts = af.split(separator: ":").map(String.init)
                func absolute(_ ref: String) -> String {
                    let letters = ref.prefix { $0.isLetter }, digits = ref.drop { $0.isLetter }
                    return "$\(letters)$\(digits)"
                }
                definedNames += "<definedName name=\"_xlnm._FilterDatabase\" localSheetId=\"\(i)\" hidden=\"1\">\(XLSXEscape.text(s.quotedName))!\(absolute(parts[0])):\(absolute(parts[1]))</definedName>"
            }
        }

        let now = ISO8601DateFormatter().string(from: Date())
        zip.add("[Content_Types].xml", header + "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\"><Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/><Override PartName=\"/xl/workbook.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml\"/><Override PartName=\"/xl/styles.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml\"/><Override PartName=\"/docProps/core.xml\" ContentType=\"application/vnd.openxmlformats-package.core-properties+xml\"/>\(overrides)</Types>")
        zip.add("_rels/.rels", header + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\"><Relationship Id=\"rId1\" Type=\"\(nsR)/officeDocument\" Target=\"xl/workbook.xml\"/><Relationship Id=\"rId2\" Type=\"http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties\" Target=\"docProps/core.xml\"/></Relationships>")
        zip.add("docProps/core.xml", header + "<cp:coreProperties xmlns:cp=\"http://schemas.openxmlformats.org/package/2006/metadata/core-properties\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\" xmlns:dcterms=\"http://purl.org/dc/terms/\" xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\"><dc:title>\(XLSXEscape.text(title))</dc:title><dc:creator>\(XLSXEscape.text(creator))</dc:creator><dcterms:created xsi:type=\"dcterms:W3CDTF\">\(now)</dcterms:created></cp:coreProperties>")
        zip.add("xl/workbook.xml", header + "<workbook xmlns=\"http://schemas.openxmlformats.org/spreadsheetml/2006/main\" xmlns:r=\"\(nsR)\"><bookViews><workbookView activeTab=\"0\"/></bookViews><sheets>\(sheetEntries)</sheets>\(definedNames.isEmpty ? "" : "<definedNames>\(definedNames)</definedNames>")<calcPr calcId=\"191029\" fullCalcOnLoad=\"1\"/></workbook>")
        zip.add("xl/_rels/workbook.xml.rels", header + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">\(workbookRels)</Relationships>")
        for (path, xml) in sheetParts { zip.add(path, xml) }
        zip.add("xl/styles.xml", styles.xml)   // after sheets: styles are registered while serialising them
        for (path, xml) in extraParts { zip.add(path, xml) }
        return zip.finish()
    }

    // MARK: Chart XML

    private static func chartXML(_ chart: XLSXChart, sheet: XLSXSheet) -> String {
        let font = "<a:latin typeface=\"Arial\"/>"
        func txPr(size: Int, color: String, bold: Bool = false) -> String {
            "<c:txPr><a:bodyPr/><a:lstStyle/><a:p><a:pPr><a:defRPr sz=\"\(size)\" b=\"\(bold ? 1 : 0)\"><a:solidFill><a:srgbClr val=\"\(color)\"/></a:solidFill>\(font)</a:defRPr></a:pPr><a:endParaRPr lang=\"en-US\"/></a:p></c:txPr>"
        }
        let horizontal = chart.kind == .bar
        var sers = ""
        for (i, s) in chart.series.enumerated() {
            var pts = ""
            for (k, color) in (s.pointColors ?? []).enumerated() {
                pts += "<c:dPt><c:idx val=\"\(k)\"/><c:invertIfNegative val=\"0\"/><c:bubble3D val=\"0\"/><c:spPr><a:solidFill><a:srgbClr val=\"\(color)\"/></a:solidFill></c:spPr></c:dPt>"
            }
            let labels = horizontal
                ? "<c:dLbls><c:numFmt formatCode=\"\(XLSXEscape.attr(chart.valueFormat))\" sourceLinked=\"0\"/><c:spPr><a:noFill/><a:ln><a:noFill/></a:ln></c:spPr>\(txPr(size: 800, color: "5F6368"))<c:showLegendKey val=\"0\"/><c:showVal val=\"1\"/><c:showCatName val=\"0\"/><c:showSerName val=\"0\"/><c:showPercent val=\"0\"/><c:showBubbleSize val=\"0\"/></c:dLbls>"
                : ""
            let cat = s.categories.enumerated().map { "<c:pt idx=\"\($0.offset)\"><c:v>\(XLSXEscape.text($0.element))</c:v></c:pt>" }.joined()
            let val = s.values.enumerated().map { "<c:pt idx=\"\($0.offset)\"><c:v>\($0.element)</c:v></c:pt>" }.joined()
            sers += "<c:ser><c:idx val=\"\(i)\"/><c:order val=\"\(i)\"/><c:tx><c:strRef><c:f>\(XLSXEscape.text(s.nameRef))</c:f><c:strCache><c:ptCount val=\"1\"/><c:pt idx=\"0\"><c:v>\(XLSXEscape.text(s.name))</c:v></c:pt></c:strCache></c:strRef></c:tx>"
                + "<c:spPr><a:solidFill><a:srgbClr val=\"\(s.color)\"/></a:solidFill></c:spPr><c:invertIfNegative val=\"0\"/>\(pts)\(labels)"
                + "<c:cat><c:strRef><c:f>\(XLSXEscape.text(s.categoriesRef))</c:f><c:strCache><c:ptCount val=\"\(s.categories.count)\"/>\(cat)</c:strCache></c:strRef></c:cat>"
                + "<c:val><c:numRef><c:f>\(XLSXEscape.text(s.valuesRef))</c:f><c:numCache><c:formatCode>General</c:formatCode><c:ptCount val=\"\(s.values.count)\"/>\(val)</c:numCache></c:numRef></c:val></c:ser>"
        }
        let axLine = "<c:spPr><a:ln w=\"9525\"><a:solidFill><a:srgbClr val=\"D3D3CE\"/></a:solidFill></a:ln></c:spPr>"
        let catAx = "<c:catAx><c:axId val=\"50010\"/><c:scaling><c:orientation val=\"\(horizontal ? "maxMin" : "minMax")\"/></c:scaling><c:delete val=\"0\"/><c:axPos val=\"\(horizontal ? "l" : "b")\"/><c:numFmt formatCode=\"General\" sourceLinked=\"0\"/><c:majorTickMark val=\"none\"/><c:minorTickMark val=\"none\"/><c:tickLblPos val=\"low\"/>\(axLine)\(txPr(size: 800, color: "5F6368"))<c:crossAx val=\"50020\"/><c:crosses val=\"autoZero\"/><c:auto val=\"1\"/><c:lblAlgn val=\"ctr\"/><c:lblOffset val=\"100\"/><c:noMultiLvlLbl val=\"0\"/></c:catAx>"
        let grid = horizontal ? "" : "<c:majorGridlines><c:spPr><a:ln w=\"6350\"><a:solidFill><a:srgbClr val=\"E9E9E4\"/></a:solidFill></a:ln></c:spPr></c:majorGridlines>"
        let valAx = "<c:valAx><c:axId val=\"50020\"/><c:scaling><c:orientation val=\"minMax\"/></c:scaling><c:delete val=\"\(horizontal ? 1 : 0)\"/><c:axPos val=\"\(horizontal ? "b" : "l")\"/>\(grid)<c:numFmt formatCode=\"\(XLSXEscape.attr(chart.valueFormat))\" sourceLinked=\"0\"/><c:majorTickMark val=\"none\"/><c:minorTickMark val=\"none\"/><c:tickLblPos val=\"nextTo\"/><c:spPr><a:ln><a:noFill/></a:ln></c:spPr>\(txPr(size: 800, color: "5F6368"))<c:crossAx val=\"50010\"/><c:crosses val=\"autoZero\"/><c:crossBetween val=\"between\"/></c:valAx>"
        let legend = chart.series.count > 1 ? "<c:legend><c:legendPos val=\"b\"/><c:overlay val=\"0\"/>\(txPr(size: 900, color: "17181C"))</c:legend>" : ""
        let title = "<c:title><c:tx><c:rich><a:bodyPr/><a:lstStyle/><a:p><a:pPr><a:defRPr sz=\"1100\" b=\"1\"/></a:pPr><a:r><a:rPr lang=\"en-US\" sz=\"1100\" b=\"1\"><a:solidFill><a:srgbClr val=\"2E2A7A\"/></a:solidFill>\(font)</a:rPr><a:t>\(XLSXEscape.text(chart.title))</a:t></a:r></a:p></c:rich></c:tx><c:overlay val=\"0\"/></c:title>"
        return "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?><c:chartSpace xmlns:c=\"http://schemas.openxmlformats.org/drawingml/2006/chart\" xmlns:a=\"http://schemas.openxmlformats.org/drawingml/2006/main\" xmlns:r=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships\"><c:roundedCorners val=\"0\"/><c:chart>\(title)<c:autoTitleDeleted val=\"0\"/><c:plotArea><c:layout/><c:barChart><c:barDir val=\"\(horizontal ? "bar" : "col")\"/><c:grouping val=\"clustered\"/><c:varyColors val=\"0\"/>\(sers)<c:gapWidth val=\"\(horizontal ? 40 : 70)\"/><c:axId val=\"50010\"/><c:axId val=\"50020\"/></c:barChart>\(catAx)\(valAx)<c:spPr><a:noFill/></c:spPr></c:plotArea>\(legend)<c:plotVisOnly val=\"1\"/><c:dispBlanksAs val=\"gap\"/></c:chart><c:spPr><a:solidFill><a:srgbClr val=\"FFFFFF\"/></a:solidFill><a:ln w=\"9525\"><a:solidFill><a:srgbClr val=\"E9E9E4\"/></a:solidFill></a:ln></c:spPr>\(txPr(size: 900, color: "17181C"))</c:chartSpace>"
    }
}

// MARK: - ZIP (stored, no compression)

struct XLSXZip {
    private var body = Data()
    private var central = Data()
    private var count: UInt16 = 0

    private static let crcTable: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func crc32(_ data: Data) -> UInt32 {
        var c: UInt32 = 0xFFFFFFFF
        for b in data { c = crcTable[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFFFFFF
    }

    private func le16(_ v: UInt16) -> Data { Data([UInt8(v & 0xFF), UInt8(v >> 8)]) }
    private func le32(_ v: UInt32) -> Data { Data([UInt8(v & 0xFF), UInt8((v >> 8) & 0xFF), UInt8((v >> 16) & 0xFF), UInt8(v >> 24)]) }

    mutating func add(_ path: String, _ text: String) { add(path, Data(text.utf8)) }

    mutating func add(_ path: String, _ data: Data) {
        let name = Data(path.utf8)
        let crc = Self.crc32(data)
        let offset = UInt32(body.count)
        let dosTime: UInt16 = 0, dosDate: UInt16 = (46 << 9) | (1 << 5) | 1   // 2026-01-01
        var local = Data()
        local += le32(0x04034B50); local += le16(20); local += le16(0x0800); local += le16(0)
        local += le16(dosTime); local += le16(dosDate); local += le32(crc)
        local += le32(UInt32(data.count)); local += le32(UInt32(data.count))
        local += le16(UInt16(name.count)); local += le16(0); local += name
        body += local; body += data

        central += le32(0x02014B50); central += le16(20); central += le16(20); central += le16(0x0800); central += le16(0)
        central += le16(dosTime); central += le16(dosDate); central += le32(crc)
        central += le32(UInt32(data.count)); central += le32(UInt32(data.count))
        central += le16(UInt16(name.count)); central += le16(0); central += le16(0); central += le16(0); central += le16(0)
        central += le32(0); central += le32(offset); central += name
        count += 1
    }

    func finish() -> Data {
        var out = body
        let cdOffset = UInt32(body.count)
        out += central
        out += le32(0x06054B50); out += le16(0); out += le16(0)
        out += le16(count); out += le16(count)
        out += le32(UInt32(central.count)); out += le32(cdOffset); out += le16(0)
        return out
    }
}
