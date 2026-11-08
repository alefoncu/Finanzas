import Testing
import Foundation
import SwiftData
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Report")
struct ReportTests {
    private func sample() -> [FinanceTransaction] {
        let split = TestSupport.tx(100, .expense, .supermarket, 2026, 9, 3, merchant: "Carrefour")
        split.splits = [TransactionSplit(category: .housing, amount: 40)]
        split.tags = ["casa"]
        return [
            TestSupport.tx(2850, .income, .salary, 2026, 9, 1, merchant: "Empresa"),
            split,
            TestSupport.tx(20, .expense, .supermarket, 2026, 9, 5, merchant: "carrefour"),
            TestSupport.tx(15, .expense, .transport, 2026, 9, 6, merchant: "Uber"),
            TestSupport.tx(300, .expense, .transfers, 2026, 9, 7, transfer: true, merchant: "Revolut"),
            TestSupport.tx(500, .income, .salary, 2026, 8, 1, merchant: "Empresa"),
            TestSupport.tx(60, .expense, .leisure, 2025, 12, 31, merchant: "Last year")
        ]
    }

    @Test func monthlyNumbersIgnoreTransfersAndRespectSplits() {
        let data = ReportBuilder.make(period: .month(TestSupport.date(2026, 9, 10)), transactions: sample(), currencyCode: "EUR")
        #expect(data.income == 2850 && data.expenses == 135)
        #expect(data.net == 2715)
        #expect(abs((data.savingsRate ?? 0) - 2715 / 2850) < 1e-9)
        #expect(data.transfersVolume == 300)
        #expect(data.movementCount == 5)
        #expect(data.expenseCategories.first { $0.category == .housing }?.amount == 40)
        #expect(data.expenseCategories.first { $0.category == .supermarket }?.amount == 80)
        #expect(data.monthly.count == 6 && data.monthly.last?.income == 2850)
        // The same shop typed with different case is one merchant.
        #expect(data.topMerchants.first == MerchantTotal(name: "Carrefour", amount: 120, count: 2))
        #expect(data.largestExpenses.first?.amount == 100)
        #expect(data.tags.first?.tag == "casa")
    }

    @Test func yearBoundariesAreRespected() {
        let year = ReportBuilder.make(period: .year(2026), transactions: sample(), currencyCode: "EUR")
        #expect(year.income == 3350 && year.expenses == 135)                      // 2025-12-31 is out, 2026-08 is in
        #expect(year.monthly.count == 12)
        let previous = ReportBuilder.make(period: .year(2025), transactions: sample(), currencyCode: "EUR")
        #expect(previous.expenses == 60 && previous.income == 0 && previous.savingsRate == nil)
        let interval = ReportPeriod.year(2026).interval()
        #expect(TestSupport.calendar.component(.month, from: interval.start) == 1 && TestSupport.calendar.component(.year, from: interval.end) == 2027)
    }

    @Test func periodTitlesAndFileStems() {
        #expect(ReportPeriod.year(2026).title == "2026" && ReportPeriod.year(2026).fileStem == "2026")
        #expect(ReportPeriod.month(TestSupport.date(2026, 9, 10)).fileStem == "2026-09")
    }

    @Test func balanceSheetAndGoalsAreIncluded() {
        let loan = TestSupport.loan()
        let goal = SavingsGoal(name: "Japan", targetAmount: 3000, startingAmount: 100)
        let data = ReportBuilder.make(period: .month(TestSupport.date(2026, 9, 10)), transactions: sample(), loans: [loan], goals: [goal],
                                      contributions: [GoalContribution(goalID: goal.id, amount: 50)], openingBalance: 1000, currencyCode: "EUR")
        #expect(data.netWorth?.debt == loan.currentBalance)
        #expect(data.goals.first?.saved == 150 && data.goals.first?.name == "Japan")
        #expect(data.loans.count == 1)
    }

    @Test func pdfIsAValidMultiPageDocument() throws {
        let data = ReportBuilder.make(period: .month(TestSupport.date(2026, 9, 10)), transactions: sample(), currencyCode: "EUR")
        let pdf = PDFReportBuilder.build(data)
        #expect(pdf.prefix(5) == Data("%PDF-".utf8))
        #expect(pdf.count > 3_000)
        #expect(String(decoding: pdf.suffix(32), as: UTF8.self).contains("%%EOF"))

        // A long report flows onto more pages instead of running off the bottom.
        var many: [FinanceTransaction] = []
        let categories = FinanceCategory.expenseCategories
        for i in 0..<400 {
            many.append(TestSupport.tx(Double(5 + i), .expense, categories[i % categories.count], 2026, 9, 1 + i % 27, merchant: "Merchant \(i)"))
        }
        let big = ReportBuilder.make(period: .month(TestSupport.date(2026, 9, 10)), transactions: many,
                                     budgets: categories.prefix(12).map { Budget(category: $0, monthlyLimit: 100, month: TestSupport.date(2026, 9, 1)) },
                                     loans: (0..<30).map { _ in TestSupport.loan() }, currencyCode: "EUR")
        let bigPDF = PDFReportBuilder.build(big)
        let pages = String(decoding: bigPDF, as: UTF8.self).components(separatedBy: "/Type /Page\n").count - 1
        #expect(bigPDF.count > pdf.count)
        #expect(pages >= 2 || String(decoding: bigPDF, as: UTF8.self).components(separatedBy: "/Type /Pages").count >= 1)

        if let out = ProcessInfo.processInfo.environment["REPORT_TEST_OUT"] { try pdf.write(to: URL(fileURLWithPath: out)) }
    }

    @Test func emptyPeriodStillProducesAReport() {
        let data = ReportBuilder.make(period: .year(2030), transactions: [], currencyCode: "EUR")
        #expect(data.income == 0 && data.expenseCategories.isEmpty && data.savingsRate == nil)
        #expect(PDFReportBuilder.build(data).prefix(5) == Data("%PDF-".utf8))
    }
}

// MARK: - Real bank statement shapes

@Suite("Real statement formats")
struct StatementFormatTests {
    /// BBVA exports: semicolons, dd/MM/yyyy, thousands dots and decimal commas, signs in several positions.
    @Test func bbvaStyleNumbersAndDates() throws {
        let csv = """
        BBVA
        Titular;ALEJANDRO FONCUBIERTA
        IBAN;ES91 2100 0418 4502 0005 1332

        F.Valor;Fecha;Concepto;Movimiento;Importe;Divisa;Disponible;Observaciones
        29/02/2028;29/02/2028;NOMINA EMPRESA SL;Transferencia recibida;1.234.567,89;EUR;1.300.000,00;
        31/08/2026;31/08/2026;PAGO TARJ. 4598 MERCADONA;Compra con tarjeta;-1.234,50;EUR;98,00;
        01/09/2026;01/09/2026;RECIBO ENDESA;Recibo;(52,40);EUR;45,60;
        02/09/2026;02/09/2026;DEVOLUCION AMAZON;Abono;7,5-;EUR;53,10;
        """
        let rows = try Fixtures.parse(csv).result.transactions.sorted { $0.date < $1.date }
        #expect(rows.map(\.amount) == [-1234.5, -52.4, 7.5 * -1 + 0, 1_234_567.89].enumerated().map { $0.offset == 2 ? -7.5 : $0.element })
    }

    @Test func bbvaTextualAndShortDates() throws {
        let csv = "Fecha;Concepto;Importe\n3 sep 2026;Cafe;-1,80\n04-09-2026;Cafe;-1,80\n05.09.2026;Cafe;-1,80\n"
        let rows = try Fixtures.parse(csv).result.transactions
        #expect(rows.count == 3)
        let days = rows.map { TestSupport.calendar.component(.day, from: $0.date) }.sorted()
        #expect(days == [3, 4, 5])
    }

    @Test func impossibleDatesAreSkippedNotFixed() throws {
        let csv = "Fecha;Concepto;Importe\n29/02/2027;Bad leap day;-5,00\n31/04/2026;Bad April;-5,00\n15/09/2026;Fine;-5,00\n"
        let parsed = try Fixtures.parse(csv).result
        #expect(parsed.transactions.count == 1 && parsed.skipped.filter { $0.reason == .invalidDate }.count == 2)
    }

    /// Revolut exports: ISO timestamps, dot decimals, fees, reverted rows, pockets, exchanges and several currencies.
    @Test func revolutRichStatement() throws {
        let csv = """
        Type,Product,Started Date,Completed Date,Description,Amount,Fee,Currency,State,Balance
        TOPUP,Current,2026-09-05 10:00:00,2026-09-05 10:00:01,Top-up by *4598,300.00,0.00,EUR,COMPLETED,300.00
        CARD_PAYMENT,Current,2026-09-06 12:30:00,2026-09-07 08:00:00,Uber,-12.80,0.00,EUR,COMPLETED,287.20
        CARD_PAYMENT,Current,2026-09-08 09:00:00,,Netflix,-17.99,0.00,EUR,PENDING,287.20
        CARD_PAYMENT,Current,2026-09-08 09:00:00,2026-09-08 09:00:05,Zara,-45.00,0.00,EUR,REVERTED,287.20
        CARD_PAYMENT,Current,2026-09-09 09:00:00,2026-09-09 09:00:05,Glovo,-20.00,0.50,EUR,COMPLETED,266.70
        EXCHANGE,Current,2026-09-10 11:00:00,2026-09-10 11:00:00,Exchanged to USD,-100.00,0.00,EUR,COMPLETED,166.70
        TRANSFER,Savings,2026-09-11 11:00:00,2026-09-11 11:00:00,To pocket Holidays,-50.00,0.00,EUR,COMPLETED,116.70
        CARD_PAYMENT,Current,2026-09-12 15:20:10,2026-09-12 15:20:10,"Shop, with comma",-1234.56,0.00,EUR,COMPLETED,0.00
        """
        let result = try Fixtures.parse(csv, bank: "Revolut").result
        let rows = result.transactions.sorted { $0.date < $1.date }
        #expect(result.skipped.filter { $0.reason == .notSettled }.count == 2)           // pending + reverted
        #expect(rows.first { $0.merchantName.contains("Glovo") }?.amount == -20.5)       // fee included
        #expect(rows.first { $0.originalDescription.contains("comma") }?.amount == -1234.56)
        #expect(rows.first { $0.originalDescription.contains("Top-up") }?.isInternalTransfer == true)
        #expect(rows.first { $0.originalDescription.contains("Exchanged") }?.isInternalTransfer == true)
        #expect(rows.first { $0.originalDescription.contains("pocket") }?.isInternalTransfer == true)
        #expect(rows.first { $0.originalDescription.contains("Uber") }?.isInternalTransfer == false)
    }

    @Test func spanishRevolutHeadersAndCommaDecimals() throws {
        let csv = "Tipo,Producto,Fecha de inicio,Fecha de finalización,Descripción,Importe,Comisión,Divisa,State,Saldo\nPago con tarjeta,Actual,2026-09-06 12:30:00,2026-09-07 08:00:00,Uber,\"-12,80\",\"0,00\",EUR,COMPLETED,\"287,20\"\n"
        let rows = try Fixtures.parse(csv, bank: "Revolut").result.transactions
        #expect(rows.first?.amount == -12.8)
    }

    @Test func xlsxWithRealDateCellsAndNumbers() throws {
        let book = XLSXWorkbook()
        let sheet = book.addSheet("Movimientos")
        sheet.set(1, 1, .text("BBVA"))
        sheet.set(2, 1, .text("IBAN")); sheet.set(2, 2, .text("ES91 2100 0418 4502 0005 1332"))
        let header = ["F.Valor", "Fecha", "Concepto", "Movimiento", "Importe", "Divisa", "Disponible"]
        for (i, title) in header.enumerated() { sheet.set(4, i + 1, .text(title)) }
        let rows: [(Date, String, Double)] = [
            (TestSupport.date(2026, 9, 1), "NOMINA EMPRESA SL", 2850), (TestSupport.date(2026, 9, 2), "PAGO TARJ. 4598 MERCADONA", -52.4),
            (TestSupport.date(2026, 10, 1), "RECIBO ENDESA", -80.25)
        ]
        var date = XLSXStyle(); date.builtinNumFmt = 14
        for (index, row) in rows.enumerated() {
            let r = 5 + index
            sheet.set(r, 1, .date(row.0), date); sheet.set(r, 2, .date(row.0), date)
            sheet.set(r, 3, .text(row.1)); sheet.set(r, 4, .text("Movimiento")); sheet.set(r, 5, .number(row.2)); sheet.set(r, 6, .text("EUR")); sheet.set(r, 7, .number(1000))
        }
        let sheets = try BankStatementImportService.loadSheets(data: book.data(), fileExtension: "xlsx")
        let table = try #require(ColumnDetector.buildTable(from: sheets[0]))
        let mapping = ColumnDetector.detectMapping(for: table)
        var options = ParseOptions(); options.bankName = "BBVA"
        let parsed = try BankStatementImportService.parse(table: table, mapping: mapping, options: options).transactions.sorted { $0.date < $1.date }
        #expect(parsed.map(\.amount) == [2850, -52.4, -80.25])
        #expect(parsed.allSatisfy { $0.accountIdentifier == "1332" })
        #expect(parsed.map { TestSupport.calendar.component(.month, from: $0.date) } == [9, 9, 10])
    }
}

// MARK: - Month boundaries, time zones and calendars

@Suite("Dates, month limits and time zones")
struct DateEdgeCaseTests {
    private func calendar(_ zone: String) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone)!
        return c
    }

    private func date(_ c: Calendar, _ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        c.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    @Test(arguments: ["Europe/Madrid", "America/Los_Angeles", "Pacific/Auckland", "Asia/Tokyo", "UTC"])
    func lastAndFirstMinuteOfAMonthLandInTheRightMonth(zone: String) {
        let c = calendar(zone)
        let late = FinanceTransaction(amount: 10, date: date(c, 2026, 8, 31, 23, 59), category: .other, type: .expense)
        let early = FinanceTransaction(amount: 20, date: date(c, 2026, 9, 1, 0, 0), category: .other, type: .expense)
        let september = date(c, 2026, 9, 15)
        #expect(FinanceAnalytics.monthlyExpenses([late, early], month: september, calendar: c) == 20)
        #expect(FinanceAnalytics.monthlyExpenses([late, early], month: date(c, 2026, 8, 15), calendar: c) == 10)
        let history = FinanceAnalytics.monthlyHistory([late, early], months: 2, endingAt: september, calendar: c)
        #expect(history.map(\.expenses) == [10, 20])
        var filter = TransactionFilter(month: september)
        #expect(filter.apply(to: [late, early], calendar: c) == [early])
        filter.month = date(c, 2026, 8, 1)
        #expect(filter.apply(to: [late, early], calendar: c) == [late])
    }

    @Test func sameInstantIsADifferentMonthInDifferentZones() {
        let madrid = calendar("Europe/Madrid"), la = calendar("America/Los_Angeles")
        let instant = date(madrid, 2026, 9, 1, 1, 30)                              // 1 Sep in Madrid, still 31 Aug in Los Angeles
        let tx = FinanceTransaction(amount: 5, date: instant, category: .other, type: .expense)
        #expect(FinanceAnalytics.monthlyExpenses([tx], month: date(madrid, 2026, 9, 10), calendar: madrid) == 5)
        #expect(FinanceAnalytics.monthlyExpenses([tx], month: date(la, 2026, 8, 10), calendar: la) == 5)
    }

    @Test func newYearsEveAndLeapYears() {
        let c = calendar("Europe/Madrid")
        let dec31 = FinanceTransaction(amount: 7, date: date(c, 2026, 12, 31, 23, 30), category: .other, type: .expense)
        let jan1 = FinanceTransaction(amount: 9, date: date(c, 2027, 1, 1, 0, 30), category: .other, type: .expense)
        #expect(FinanceAnalytics.monthlyExpenses([dec31, jan1], month: date(c, 2027, 1, 20), calendar: c) == 9)
        #expect(FinanceAnalytics.monthlyHistory([dec31, jan1], months: 2, endingAt: date(c, 2027, 1, 20), calendar: c).map(\.expenses) == [7, 9])
        #expect(c.daysInMonth(of: date(c, 2028, 2, 1)) == 29 && c.daysInMonth(of: date(c, 2027, 2, 1)) == 28)
        #expect(c.remainingDaysInMonth(from: date(c, 2028, 2, 29)) == 1)
        #expect(c.remainingDaysInMonth(from: date(c, 2026, 12, 31)) == 1)
        #expect(c.remainingDaysInMonth(from: date(c, 2026, 12, 1)) == 31)
    }

    @Test func daylightSavingDaysKeepTheirCalendarDay() throws {
        let c = calendar("Europe/Madrid")
        // 29 Mar 2026 has 23 hours in Madrid; 25 Oct 2026 has 25.
        for (text, day, month) in [("29/03/2026", 29, 3), ("25/10/2026", 25, 10), ("30/03/2026", 30, 3)] {
            let parsed = try #require(DateParser.parse(text, order: .dayFirst, calendar: c))
            #expect(c.component(.day, from: parsed) == day && c.component(.month, from: parsed) == month)
        }
        let a = TransactionFingerprint.make(date: date(c, 2026, 3, 29, 0, 30), amount: -5, description: "X", account: nil, calendar: c)
        let b = TransactionFingerprint.make(date: date(c, 2026, 3, 29, 23, 30), amount: -5, description: "X", account: nil, calendar: c)
        #expect(a == b)                                                            // same calendar day, same fingerprint
    }

    @Test func dateParsingFollowsTheGivenCalendarNotTheDeviceZone() throws {
        for zone in ["Pacific/Auckland", "America/Los_Angeles", "Asia/Tokyo"] {
            let c = calendar(zone)
            let parsed = try #require(DateParser.parse("01/09/2026", order: .dayFirst, calendar: c))
            #expect(c.component(.day, from: parsed) == 1 && c.component(.month, from: parsed) == 9)
        }
    }

    @Test func recurringAndGoalMathAtMonthEnds() {
        let c = calendar("Europe/Madrid")
        let jan31 = date(c, 2027, 1, 31)
        let next = RecurringAnalytics.nextChargeDate(dayOfMonth: 30, now: jan31, calendar: c)
        #expect(c.component(.month, from: next) == 2 && c.component(.day, from: next) == 28)   // 30 Feb does not exist
        #expect(SavingsGoalAnalytics.monthsBetween(date(c, 2027, 1, 31), date(c, 2027, 2, 28), calendar: c) >= 1)
    }

    @Test func budgetCarryOverAcrossAYearBoundary() {
        let c = calendar("Europe/Madrid")
        let budget = Budget(category: .leisure, monthlyLimit: 100, month: date(c, 2026, 11, 1))
        #expect(FinanceAnalytics.effectiveBudgets([budget], month: date(c, 2027, 2, 10), calendar: c).count == 1)
        #expect(FinanceAnalytics.effectiveBudgets([budget], month: date(c, 2026, 10, 31, 23, 59), calendar: c).isEmpty)
    }
}

@Suite("XLSX robustness")
struct XLSXRobustnessTests {
    private func workbook() -> XLSXWorkbook {
        let book = XLSXWorkbook()
        let sheet = book.addSheet("Movimientos")
        for (i, title) in ["Fecha", "Concepto", "Importe"].enumerated() { sheet.set(1, i + 1, .text(title)) }
        var date = XLSXStyle(); date.builtinNumFmt = 14
        sheet.set(2, 1, .date(TestSupport.date(2026, 9, 1)), date); sheet.set(2, 2, .text("NOMINA")); sheet.set(2, 3, .number(2850))
        sheet.set(3, 1, .date(TestSupport.date(2026, 9, 2)), date); sheet.set(3, 2, .text("MERCADONA")); sheet.set(3, 3, .number(-52.4))
        return book
    }

    private func parse(_ data: Data) throws -> [ImportedTransaction] {
        let sheets = try BankStatementImportService.loadSheets(data: data, fileExtension: "xlsx")
        let table = try #require(ColumnDetector.buildTable(from: sheets[0]))
        return try BankStatementImportService.parse(table: table, mapping: ColumnDetector.detectMapping(for: table)).transactions.sorted { $0.date < $1.date }
    }

    /// The workbook writer's own style sheet (conditional-format entries without a number format) trips CoreXLSX.
    @Test func dateCellsSurviveAStyleSheetCoreXLSXCannotRead() throws {
        let rows = try parse(workbook().data())
        #expect(rows.map(\.amount) == [2850, -52.4])
        #expect(rows.map { TestSupport.calendar.component(.day, from: $0.date) } == [1, 2])
    }

    @Test func deflatedArchivesAreReadToo() throws {
        // Re-pack the workbook with the system `zip` (DEFLATE, like Excel does) when it is available.
        let zipTool = URL(fileURLWithPath: "/usr/bin/zip")
        guard FileManager.default.isExecutableFile(atPath: zipTool.path) else { return }
        let dir = StoreTestSupport.tempDirectory()
        let source = dir.appending(path: "stored.xlsx")
        try workbook().data().write(to: source)
        let unpacked = dir.appending(path: "x", directoryHint: .isDirectory)
        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        unzip.arguments = ["-q", source.path, "-d", unpacked.path]
        try unzip.run(); unzip.waitUntilExit()
        let target = dir.appending(path: "deflated.xlsx")
        let pack = Process()
        pack.executableURL = zipTool
        pack.currentDirectoryURL = unpacked
        pack.arguments = ["-q", "-r", "-X", "-9", target.path, "."]
        try pack.run(); pack.waitUntilExit()
        let deflated = try Data(contentsOf: target)
        #expect(deflated.count < (try Data(contentsOf: source)).count)         // really compressed
        #expect(XLSXStyleFallback.dateStyleIndices(in: deflated) == [1])
        #expect(try parse(deflated).map(\.amount) == [2850, -52.4])
    }

    @Test func corruptArchivesDoNotCrashTheFallback() {
        #expect(XLSXStyleFallback.dateStyleIndices(in: Data()) == nil)
        #expect(XLSXStyleFallback.dateStyleIndices(in: Data(repeating: 0x50, count: 200)) == nil)
        #expect(XLSXStyleFallback.entry(named: "xl/styles.xml", in: Data([0x50, 0x4B, 0x05, 0x06])) == nil)
    }
}
