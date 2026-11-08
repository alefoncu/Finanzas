import Foundation
import CoreGraphics
import CoreText

/// Draws the report as a multi-page A4 PDF with CoreGraphics / CoreText. No UI framework, no network.
enum PDFReportBuilder {
    static let pageSize = CGSize(width: 595.28, height: 841.89)

    static func build(_ data: ReportData) -> Data {
        let output = NSMutableData()
        var box = CGRect(origin: .zero, size: pageSize)
        guard let consumer = CGDataConsumer(data: output as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, [
                kCGPDFContextTitle as String: "Finanzas — \(data.period.title)",
                kCGPDFContextCreator as String: "Finanzas"
              ] as CFDictionary) else { return Data() }
        var page = Page(context: context, data: data)
        page.render()
        page.finish()
        return output as Data
    }

    // MARK: Drawing

    private struct Palette {
        static let ink = CGColor(srgbRed: 0.055, green: 0.106, blue: 0.122, alpha: 1)
        static let muted = CGColor(srgbRed: 0.337, green: 0.412, blue: 0.431, alpha: 1)
        static let accent = CGColor(srgbRed: 0.043, green: 0.478, blue: 0.459, alpha: 1)
        static let positive = CGColor(srgbRed: 0.18, green: 0.545, blue: 0.239, alpha: 1)
        static let negative = CGColor(srgbRed: 0.784, green: 0.251, blue: 0.247, alpha: 1)
        static let rule = CGColor(srgbRed: 0.83, green: 0.878, blue: 0.878, alpha: 1)
        static let tint = CGColor(srgbRed: 0.945, green: 0.961, blue: 0.961, alpha: 1)
    }

    private struct Page {
        let context: CGContext
        let data: ReportData
        let margin: CGFloat = 40
        var y: CGFloat = 0
        var pageNumber = 0
        var width: CGFloat { PDFReportBuilder.pageSize.width }
        var height: CGFloat { PDFReportBuilder.pageSize.height }
        var contentWidth: CGFloat { width - margin * 2 }
        let bottomLimit: CGFloat = 790

        init(context: CGContext, data: ReportData) { self.context = context; self.data = data }

        mutating func render() {
            newPage()
            header()
            kpis()
            categories()
            monthlyChart()
            if !data.topMerchants.isEmpty { merchants() }
            if !data.largestExpenses.isEmpty { largest() }
            if !data.budgets.isEmpty { budgets() }
            if !data.tags.isEmpty { tags() }
            balanceSheet()
            disclaimer()
        }

        // MARK: Page management

        mutating func newPage() {
            if pageNumber > 0 { footer(); context.endPDFPage() }
            context.beginPDFPage(nil)
            // Flip to a top-left origin so layout reads naturally.
            context.translateBy(x: 0, y: height)
            context.scaleBy(x: 1, y: -1)
            pageNumber += 1
            y = margin
        }

        mutating func finish() { footer(); context.endPDFPage(); context.closePDF() }

        mutating func ensure(_ needed: CGFloat) { if y + needed > bottomLimit { newPage() } }

        private func footer() {
            let left = loc("Generated on this Mac · %@", DateFormat.full(data.generatedAt))
            draw(left, size: 8, color: Palette.muted, x: margin, y: 812)
            draw("\(pageNumber)", size: 8, color: Palette.muted, x: width - margin, y: 812, align: .right)
            line(from: margin, to: width - margin, at: 804)
        }

        // MARK: Primitives

        enum Align { case left, right, center }

        @discardableResult
        func draw(_ text: String, size: CGFloat, bold: Bool = false, color: CGColor = Palette.ink, x: CGFloat, y: CGFloat,
                  align: Align = .left, maxWidth: CGFloat? = nil) -> CGFloat {
            let font = CTFontCreateWithName((bold ? "Helvetica-Bold" : "Helvetica") as CFString, size, nil)
            let shown = maxWidth.map { fit(text, font: font, width: $0) } ?? text
            let attributed = NSAttributedString(string: shown, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color
            ])
            let line = CTLineCreateWithAttributedString(attributed)
            let textWidth = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
            let originX: CGFloat
            switch align {
            case .left: originX = x
            case .right: originX = x - textWidth
            case .center: originX = x - textWidth / 2
            }
            context.saveGState()
            context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            context.textPosition = CGPoint(x: originX, y: y + size)
            CTLineDraw(line, context)
            context.restoreGState()
            return textWidth
        }

        private func fit(_ text: String, font: CTFont, width: CGFloat) -> String {
            func measure(_ s: String) -> CGFloat {
                let a = NSAttributedString(string: s, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
                return CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(a), nil, nil, nil))
            }
            guard measure(text) > width else { return text }
            var chars = Array(text)
            while !chars.isEmpty, measure(String(chars) + "…") > width { chars.removeLast() }
            return String(chars) + "…"
        }

        func rect(_ r: CGRect, fill: CGColor, radius: CGFloat = 0) {
            context.setFillColor(fill)
            if radius > 0 { context.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)); context.fillPath() }
            else { context.fill(r) }
        }

        func line(from x1: CGFloat, to x2: CGFloat, at y: CGFloat, color: CGColor = Palette.rule) {
            context.setStrokeColor(color); context.setLineWidth(0.5)
            context.move(to: CGPoint(x: x1, y: y)); context.addLine(to: CGPoint(x: x2, y: y)); context.strokePath()
        }

        func money(_ value: Double, signed: Bool = false) -> String {
            CurrencyFormatter.string(value, code: data.currencyCode, signed: signed)
        }

        mutating func section(_ title: String, needs: CGFloat = 90) {
            ensure(needs)
            y += 14
            draw(title.uppercased(), size: 8.5, bold: true, color: Palette.accent, x: margin, y: y)
            y += 16
            line(from: margin, to: width - margin, at: y - 4)
        }

        // MARK: Sections

        mutating func header() {
            rect(CGRect(x: 0, y: 0, width: width, height: 96), fill: Palette.accent)
            draw("Finanzas", size: 11, bold: true, color: CGColor(gray: 1, alpha: 0.85), x: margin, y: 28)
            draw(data.period.isYear ? loc("Annual report") : loc("Monthly report"), size: 24, bold: true, color: CGColor(gray: 1, alpha: 1), x: margin, y: 44)
            draw(data.period.title, size: 13, color: CGColor(gray: 1, alpha: 0.9), x: width - margin, y: 52, align: .right)
            y = 116
        }

        mutating func kpis() {
            let items: [(String, String, CGColor)] = [
                (loc("Income"), money(data.income), Palette.positive),
                (loc("Expenses"), money(data.expenses), Palette.ink),
                (loc("Net"), money(data.net, signed: true), data.net >= 0 ? Palette.positive : Palette.negative),
                (loc("Savings rate"), data.savingsRate.map { CurrencyFormatter.percent($0, digits: 0) } ?? "—", Palette.ink)
            ]
            let gap: CGFloat = 8
            let boxWidth = (contentWidth - gap * 3) / 4
            for (index, item) in items.enumerated() {
                let x = margin + CGFloat(index) * (boxWidth + gap)
                rect(CGRect(x: x, y: y, width: boxWidth, height: 56), fill: Palette.tint, radius: 8)
                draw(item.0.uppercased(), size: 7.5, bold: true, color: Palette.muted, x: x + 10, y: y + 10)
                draw(item.1, size: 14, bold: true, color: item.2, x: x + 10, y: y + 28, maxWidth: boxWidth - 16)
            }
            y += 64
            let extra = loc("%d movements", data.movementCount)
                + (data.transfersVolume > 0 ? " · " + loc("%@ moved between your own accounts (not counted)", money(data.transfersVolume)) : "")
            draw(extra, size: 8.5, color: Palette.muted, x: margin, y: y)
            y += 12
        }

        mutating func categories() {
            section(loc("Expenses by category"), needs: 160)
            guard !data.expenseCategories.isEmpty else {
                draw(loc("No expenses recorded this period."), size: 10, color: Palette.muted, x: margin, y: y); y += 18; return
            }
            let shown = Array(data.expenseCategories.prefix(10))
            let rest = data.expenseCategories.dropFirst(10)
            let barX = margin + 150, barMax = contentWidth - 150 - 120
            let top = shown.first?.amount ?? 1
            for item in shown {
                ensure(20)
                draw(item.category.displayName, size: 10, x: margin, y: y, maxWidth: 140)
                let color = hexColor(item.category.accentHex)
                rect(CGRect(x: barX, y: y + 1, width: max(2, barMax * CGFloat(item.amount / top)), height: 9), fill: color, radius: 3)
                draw(money(item.amount), size: 10, x: width - margin - 44, y: y, align: .right)
                draw(CurrencyFormatter.percent(item.share, digits: 0), size: 9, color: Palette.muted, x: width - margin, y: y + 0.5, align: .right)
                y += 18
            }
            if !rest.isEmpty {
                draw(loc("Other categories"), size: 10, color: Palette.muted, x: margin, y: y)
                draw(money(rest.reduce(0) { $0 + $1.amount }), size: 10, color: Palette.muted, x: width - margin - 44, y: y, align: .right)
                y += 18
            }
        }

        mutating func monthlyChart() {
            section(data.period.isYear ? loc("Month by month") : loc("Last six months"), needs: 190)
            guard data.monthly.contains(where: { $0.income > 0 || $0.expenses > 0 }) else {
                draw(loc("No history yet."), size: 10, color: Palette.muted, x: margin, y: y); y += 18; return
            }
            let chartHeight: CGFloat = 110
            let peak = max(data.monthly.map { max($0.income, $0.expenses) }.max() ?? 1, 1)
            let slot = contentWidth / CGFloat(data.monthly.count)
            let barWidth = min(18, slot / 2 - 3)
            let base = y + chartHeight
            line(from: margin, to: width - margin, at: base, color: Palette.rule)
            for (index, month) in data.monthly.enumerated() {
                let center = margin + slot * (CGFloat(index) + 0.5)
                let incomeHeight = chartHeight * CGFloat(month.income / peak)
                let expenseHeight = chartHeight * CGFloat(month.expenses / peak)
                rect(CGRect(x: center - barWidth - 1, y: base - incomeHeight, width: barWidth, height: incomeHeight), fill: Palette.positive.copy(alpha: 0.75) ?? Palette.positive, radius: 2)
                rect(CGRect(x: center + 1, y: base - expenseHeight, width: barWidth, height: expenseHeight), fill: Palette.accent, radius: 2)
                draw(DateFormat.shortMonth(month.month).capitalized, size: 8, color: Palette.muted, x: center, y: base + 5, align: .center)
            }
            y = base + 22
            rect(CGRect(x: margin, y: y + 2, width: 8, height: 8), fill: Palette.positive.copy(alpha: 0.75) ?? Palette.positive, radius: 2)
            draw(loc("Income"), size: 8.5, color: Palette.muted, x: margin + 13, y: y)
            rect(CGRect(x: margin + 70, y: y + 2, width: 8, height: 8), fill: Palette.accent, radius: 2)
            draw(loc("Expenses"), size: 8.5, color: Palette.muted, x: margin + 83, y: y)
            y += 14
        }

        mutating func merchants() {
            section(loc("Where the money went"), needs: 60 + CGFloat(data.topMerchants.count) * 17)
            for item in data.topMerchants {
                ensure(17)
                draw(item.name, size: 10, x: margin, y: y, maxWidth: contentWidth - 150)
                draw(loc("%d payments", item.count), size: 9, color: Palette.muted, x: width - margin - 80, y: y + 0.5, align: .right)
                draw(money(item.amount), size: 10, x: width - margin, y: y, align: .right)
                y += 17
            }
        }

        mutating func largest() {
            section(loc("Largest expenses"), needs: 60 + CGFloat(data.largestExpenses.count) * 17)
            for item in data.largestExpenses {
                ensure(17)
                draw(DateFormat.dayMonth(item.date), size: 9, color: Palette.muted, x: margin, y: y + 0.5)
                draw(item.title, size: 10, x: margin + 56, y: y, maxWidth: contentWidth - 230)
                draw(item.category.displayName, size: 9, color: Palette.muted, x: width - margin - 80, y: y + 0.5, align: .right)
                draw(money(item.amount), size: 10, x: width - margin, y: y, align: .right)
                y += 17
            }
        }

        mutating func budgets() {
            section(loc("Budgets"), needs: 60 + CGFloat(data.budgets.count) * 22)
            for item in data.budgets {
                ensure(22)
                draw(item.category.displayName, size: 10, x: margin, y: y, maxWidth: 140)
                let barX = margin + 150, barWidth = contentWidth - 150 - 150
                rect(CGRect(x: barX, y: y + 2, width: barWidth, height: 8), fill: Palette.rule, radius: 4)
                rect(CGRect(x: barX, y: y + 2, width: max(2, barWidth * CGFloat(min(item.fraction, 1))), height: 8), fill: item.isOver ? Palette.negative : Palette.accent, radius: 4)
                draw("\(money(item.spent)) / \(money(item.limit))", size: 9.5, color: item.isOver ? Palette.negative : Palette.ink, x: width - margin, y: y, align: .right)
                y += 22
            }
        }

        mutating func tags() {
            section(loc("Tags"), needs: 60 + CGFloat(data.tags.count) * 17)
            for item in data.tags {
                ensure(17)
                draw("#\(item.tag)", size: 10, x: margin, y: y, maxWidth: contentWidth - 150)
                draw(loc("%d movements", item.count), size: 9, color: Palette.muted, x: width - margin - 80, y: y + 0.5, align: .right)
                draw(money(item.expenses), size: 10, x: width - margin, y: y, align: .right)
                y += 17
            }
        }

        mutating func balanceSheet() {
            guard let worth = data.netWorth else { return }
            section(loc("Net worth today"), needs: 110)
            let rows: [(String, Double)] = [(loc("Cash"), worth.cash), (loc("Investments"), worth.investments), (loc("Debt"), -worth.debt)]
            for row in rows {
                draw(row.0, size: 10, x: margin, y: y)
                draw(money(row.1), size: 10, x: width - margin, y: y, align: .right)
                y += 16
            }
            line(from: margin, to: width - margin, at: y)
            y += 4
            draw(loc("Net worth"), size: 10.5, bold: true, x: margin, y: y)
            draw(money(worth.netWorth), size: 10.5, bold: true, x: width - margin, y: y, align: .right)
            y += 18
            if !data.loans.isEmpty {
                draw(loc("Loans"), size: 9, bold: true, color: Palette.muted, x: margin, y: y); y += 14
                for loan in data.loans {
                    ensure(16)
                    draw(loan.name, size: 10, x: margin, y: y, maxWidth: contentWidth - 200)
                    draw(loc("%@ per month", money(loan.monthlyPayment)), size: 9, color: Palette.muted, x: width - margin - 90, y: y + 0.5, align: .right)
                    draw(money(loan.currentBalance), size: 10, x: width - margin, y: y, align: .right)
                    y += 16
                }
            }
            if !data.goals.isEmpty {
                ensure(30)
                y += 4
                draw(loc("Savings goals"), size: 9, bold: true, color: Palette.muted, x: margin, y: y); y += 14
                for goal in data.goals {
                    ensure(16)
                    draw(goal.name, size: 10, x: margin, y: y, maxWidth: contentWidth - 200)
                    draw("\(money(goal.saved)) / \(money(goal.target))", size: 10, x: width - margin, y: y, align: .right)
                    y += 16
                }
            }
        }

        mutating func disclaimer() {
            ensure(40)
            y += 18
            draw(loc("Finanzas tracks your finances. It is not a broker and does not give financial advice."), size: 8, color: Palette.muted, x: margin, y: y)
        }

        func hexColor(_ hex: UInt32) -> CGColor {
            CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
    }
}
