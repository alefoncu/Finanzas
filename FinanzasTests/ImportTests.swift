import Testing
import Foundation
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Amount parsing")
struct AmountParsingTests {
    @Test(arguments: [
        ("1234.56", 1234.56), ("1,234.56", 1234.56), ("1.234,56", 1234.56), ("-123,45", -123.45),
        ("123,45-", -123.45), ("€123,45", 123.45), ("123.45 EUR", 123.45), ("(52.40)", -52.40),
        ("2.850,00", 2850), ("-1,000", -1000), ("0,50", 0.5), ("1.234.567,89", 1234567.89),
        ("1,234,567.89", 1234567.89), ("+12,5", 12.5), ("  -52,40 € ", -52.40)
    ])
    func parsesEuropeanAndUSFormats(_ input: String, _ expected: Double) throws {
        let value = try #require(AmountParser.parse(input))
        #expect(abs(value - expected) < 1e-9)
    }

    @Test(arguments: ["", "   ", "abc", "2026-09-01", "12-34-56", "--5"])
    func rejectsNonAmounts(_ input: String) {
        #expect(AmountParser.parse(input) == nil)
    }

    @Test func decimalHintResolvesAmbiguity() {
        #expect(AmountParser.parse("1.234", hint: .dot) == 1.234)
        #expect(AmountParser.parse("1.234", hint: .comma) == 1234)
        #expect(AmountParser.detectHint(samples: ["12,50", "3,05", "1.234,56"]) == .comma)
        #expect(AmountParser.detectHint(samples: ["12.50", "3.05"]) == .dot)
    }
}

@Suite("Date parsing")
struct DateParsingTests {
    let cal = Calendar.current
    func parts(_ d: Date?) -> [Int]? {
        d.map { [cal.component(.year, from: $0), cal.component(.month, from: $0), cal.component(.day, from: $0)] }
    }

    @Test func commonFormats() {
        #expect(parts(DateParser.parse("01/09/2026", order: .dayFirst)) == [2026, 9, 1])
        #expect(parts(DateParser.parse("01-09-2026", order: .dayFirst)) == [2026, 9, 1])
        #expect(parts(DateParser.parse("2026-09-01")) == [2026, 9, 1])
        #expect(parts(DateParser.parse("01/09/26", order: .dayFirst)) == [2026, 9, 1])
        #expect(parts(DateParser.parse("09/01/2026", order: .monthFirst)) == [2026, 9, 1])
        #expect(parts(DateParser.parse("2026-09-05 14:33:12")) == [2026, 9, 5])
        #expect(parts(DateParser.parse("20260905")) == [2026, 9, 5])
        #expect(parts(DateParser.parse("5 sep 2026")) == [2026, 9, 5])
    }

    @Test func impossibleDatesAreRejected() {
        #expect(DateParser.parse("31/02/2026", order: .dayFirst) == nil)
        #expect(DateParser.parse("32/01/2026", order: .dayFirst) == nil)
        #expect(DateParser.parse("13/13/2026", order: .dayFirst) == nil)
        #expect(DateParser.parse("hello") == nil)
    }

    @Test func orderIsDetectedFromUnambiguousValues() {
        #expect(DateParser.detectOrder(samples: ["03/04/2026", "25/04/2026"]) == .dayFirst)
        #expect(DateParser.detectOrder(samples: ["04/03/2026", "04/25/2026"]) == .monthFirst)
        #expect(DateParser.detectOrder(samples: ["03/04/2026"]) == nil)
    }

    @Test func excelSerialConversion() {
        #expect(XLSXStatementParser.isoDate(fromSerial: 46_266) == "2026-09-01")
        #expect(XLSXStatementParser.columnIndex("A") == 0)
        #expect(XLSXStatementParser.columnIndex("AA") == 26)
        #expect(XLSXStatementParser.looksLikeDateFormat("dd/mm/yyyy"))
        #expect(!XLSXStatementParser.looksLikeDateFormat("#,##0.00 \"days\""))
    }
}

enum Fixtures {
    static let bbva = """
    BBVA
    Titular;ALEJANDRO FONCUBIERTA
    IBAN;ES91 2100 0418 4502 0005 1332

    F.Valor;Fecha;Concepto;Movimiento;Importe;Divisa;Disponible;Observaciones
    01/09/2026;01/09/2026;NOMINA EMPRESA SL;Transferencia recibida;2.850,00;EUR;3.100,00;
    02/09/2026;02/09/2026;PAGO TARJ. 4598 MERCADONA 0378 SEVILLA ES;Compra con tarjeta;-52,40;EUR;3.047,60;
    05/09/2026;05/09/2026;TRANSFERENCIA A REVOLUT;Transferencia emitida;-300,00;EUR;2.747,60;
    06/09/2026;06/09/2026;TRANSFERENCIA 748292;Transferencia emitida;-45,00;EUR;2.702,60;
    """

    static let revolut = """
    Type,Product,Started Date,Completed Date,Description,Amount,Fee,Currency,State,Balance
    TOPUP,Current,2026-09-05 10:00:00,2026-09-05 10:00:01,Top-up by *4598,300.00,0.00,EUR,COMPLETED,300.00
    CARD_PAYMENT,Current,2026-09-06 12:30:00,2026-09-07 08:00:00,Uber,-12.80,0.00,EUR,COMPLETED,287.20
    CARD_PAYMENT,Current,2026-09-08 09:00:00,2026-09-08 09:00:05,Netflix,-17.99,0.00,EUR,REVERTED,287.20
    CARD_PAYMENT,Current,2026-09-09 09:00:00,2026-09-09 09:00:05,Glovo,-20.00,0.50,EUR,COMPLETED,266.70
    """

    static func parse(_ text: String, ext: String = "csv", bank: String? = nil, name: String = "statement", options: ParseOptions = ParseOptions()) throws -> (table: SpreadsheetTable, mapping: StatementColumnMapping, result: ParseResult, bank: String?) {
        let sheets = try BankStatementImportService.loadSheets(data: Data(text.utf8), fileExtension: ext)
        let table = try #require(ColumnDetector.buildTable(from: sheets[0]))
        let mapping = ColumnDetector.detectMapping(for: table)
        let detected = StatementBankDetector.detect(table: table, fileName: name)
        var opts = options
        opts.bankName = bank ?? detected
        opts.ownAccounts = OwnAccountsConfig(banks: OwnAccountsConfig.defaultBanks, ownNames: ["ALEJANDRO FONCUBIERTA"])
        return (table, mapping, try BankStatementImportService.parse(table: table, mapping: mapping, options: opts), detected)
    }
}

@Suite("Statement structure")
struct StructureTests {
    @Test func csvWithPreambleFindsHeaderRowAndColumns() throws {
        let (table, mapping, _, _) = try Fixtures.parse(Fixtures.bbva)
        #expect(table.headers.first == "F.Valor")
        #expect(table.preamble.count == 3)   // bank, holder, IBAN (blank line dropped)
        #expect(mapping.dateColumn == 1)          // "Fecha", not "F.Valor"
        #expect(mapping.valueDateColumn == 0)
        #expect(mapping.descriptionColumn == 2)   // "Concepto"
        #expect(mapping.amountColumn == 4)
        #expect(mapping.balanceColumn == 6)
        #expect(mapping.detailColumns.contains(3))
        #expect(!mapping.needsConfirmation)
    }

    @Test func columnOrderDoesNotMatter() throws {
        let csv = "Importe,Saldo,Concepto,Fecha operación\n-10,5,100,Cafe,01/09/2026\n"
        let shuffled = "Importe;Saldo;Concepto;Fecha operación\n-10,50;100,00;Cafe;01/09/2026\n"
        _ = csv
        let (_, mapping, result, _) = try Fixtures.parse(shuffled)
        #expect(mapping.dateColumn == 3 && mapping.amountColumn == 0 && mapping.balanceColumn == 1)
        #expect(result.transactions.first?.amount == -10.5)
    }

    @Test func debitCreditColumnsBecomeSignedAmounts() throws {
        let csv = "Fecha;Concepto;Cargo;Abono\n01/09/2026;Compra;52,40;\n02/09/2026;Nomina;;2850\n"
        let (_, mapping, result, _) = try Fixtures.parse(csv)
        #expect(mapping.debitColumn == 2 && mapping.creditColumn == 3)
        let amounts = result.transactions.sorted { $0.date < $1.date }.map(\.amount)
        #expect(amounts == [-52.40, 2850])
    }

    @Test func headerlessDataIsDetectedByPattern() throws {
        let csv = "01/09/2026;Cafe central;-3,20\n02/09/2026;Libreria;-15,00\n03/09/2026;Nomina;1500,00\n"
        let (_, mapping, result, _) = try Fixtures.parse(csv)
        #expect(mapping.isUsable)
        #expect(result.transactions.count == 3)
    }

    @Test func quotedFieldsAndEncodings() throws {
        let csv = "Date,Description,Amount\n2026-09-01,\"Shop, big \"\"sale\"\"\",\"-1,234.50\"\n"
        let (_, _, result, _) = try Fixtures.parse(csv)
        #expect(result.transactions.first?.amount == -1234.5)
        #expect(result.transactions.first?.originalDescription.contains("Shop, big \"sale\"") == true)
        let latin1 = Data("Fecha;Concepto;Importe\n01/09/2026;CAFÉ;-2,00\n".utf8)
        #expect(CSVStatementParser.decode(latin1) != nil)
    }

    @Test func errorsAreHumanReadable() {
        #expect(throws: StatementImportError.emptyFile) { try CSVStatementParser.parse(data: Data()) }
        #expect(throws: StatementImportError.corruptedXLSX) { try XLSXStatementParser.parse(data: Data("not a zip".utf8)) }
        #expect(throws: StatementImportError.unsupportedFile("xls")) { try BankStatementImportService.loadSheets(data: Data("x".utf8), fileExtension: "xls") }
        #expect(throws: StatementImportError.self) { _ = try Fixtures.parse("Fecha;Concepto;Importe\n;;\nTOTAL;;\n") }
        #expect(StatementImportError.corruptedXLSX.errorDescription?.isEmpty == false)
    }

    @Test func badRowsAreSkippedNotFatal() throws {
        let csv = "Fecha;Concepto;Importe\n01/09/2026;Cafe;-2,00\n31/02/2026;Roto;-5,00\n02/09/2026;Sin importe;\nTOTAL;;100\n"
        let (_, _, result, _) = try Fixtures.parse(csv)
        #expect(result.transactions.count == 1)
        #expect(result.skipped.count == 3)
    }
}

@Suite("Normalizer and categorizer")
struct CategorizationTests {
    @Test func repairsMangledBankCharactersInUpperCaseNames() {
        #expect(TransactionNormalizer.repairBankEncoding("TABERNA SANLUQUEãA") == "TABERNA SANLUQUEÑA")
        #expect(TransactionNormalizer.repairBankEncoding("MCDONALDûS") == "MCDONALD'S")
        // Genuine lower-case text is never touched.
        #expect(TransactionNormalizer.repairBankEncoding("Pago a través de Muñoz") == "Pago a través de Muñoz")
        #expect(TransactionNormalizer.repairBankEncoding("São Paulo") == "São Paulo")
        #expect(TransactionNormalizer.merchantName(from: "TABERNA SANLUQUEãA") == "Taberna Sanluquena")
    }

    @Test func merchantNames() {
        #expect(TransactionNormalizer.merchantName(from: "PAGO TARJ. 4598 MERCADONA 0378 SEVILLA ES") == "Mercadona")
        #expect(TransactionNormalizer.merchantName(from: "UBER *TRIP HELP.UBER.COM") == "Uber")
        #expect(TransactionNormalizer.merchantName(from: "APPLE.COM/BILL 35314369001") == "Apple")
        #expect(TransactionNormalizer.merchantName(from: "UBER EATS 123") == "Uber Eats")
        #expect(TransactionNormalizer.merchantName(from: "PAGO TARJ. 4598 BAR EL RINCON 0021 MADRID ES") == "Bar El Rincon Madrid")
    }

    @Test func knownMerchantsAndKeywords() {
        func category(_ text: String, _ amount: Double = -10) -> FinanceCategory {
            TransactionCategorizer.categorize(description: text, amount: amount).category
        }
        for name in ["MERCADONA", "CARREFOUR EXPRESS", "LIDL", "ALDI", "DIA SUPERMERCADOS"] { #expect(category(name) == .supermarket) }
        for name in ["UBER *TRIP", "CABIFY", "RENFE", "REPSOL", "CEPSA"] { #expect(category(name) == .transport) }
        for name in ["NETFLIX", "SPOTIFY", "APPLE.COM/BILL", "ICLOUD", "DISNEY PLUS"] { #expect(category(name) == .subscriptions) }
        for name in ["ZARA", "MANGO", "MASSIMO DUTTI", "BERSHKA", "PULL&BEAR"] { #expect(category(name) == .clothing) }
        for name in ["MCDONALDS", "BURGER KING", "GLOVO", "JUST EAT", "RESTAURANTE LA BARCA"] { #expect(category(name) == .eatingOut) }
        #expect(category("FARMACIA GARCIA") == .health)
        #expect(category("AMAZON EU") == .shopping)
        #expect(category("NOMINA EMPRESA SL", 2850) == .salary)
        #expect(category("PAYROLL ACME", 2000) == .salary)
    }

    @Test func dayIsNotMatchedInsideOtherWords() {
        #expect(TransactionCategorizer.categorize(description: "MEDIA DIARIA SL", amount: -5).category != .supermarket)
    }

    @Test func lowConfidenceNeedsReview() {
        let unknown = TransactionCategorizer.categorize(description: "XQZ 99812", amount: -20)
        #expect(unknown.category == .other && unknown.needsReview)
        let transfer = TransactionCategorizer.categorize(description: "TRANSFERENCIA 748292", amount: -300)
        #expect(transfer.needsReview)
        #expect(!TransactionCategorizer.categorize(description: "MERCADONA", amount: -5).needsReview)
    }

    @Test func userRulesBeatEverythingElse() {
        let rules = [CategoryRule(pattern: "EL CORTE INGLES", category: .clothing)]
        let withRule = TransactionCategorizer.categorize(description: "EL CORTE INGLES SEVILLA", amount: -80, userRules: rules)
        #expect(withRule.category == .clothing && withRule.source == .userRule && withRule.confidence == 1)
        let without = TransactionCategorizer.categorize(description: "EL CORTE INGLES SEVILLA", amount: -80)
        #expect(without.category == .shopping)
        // A user rule also beats a known merchant that would otherwise match.
        let override = TransactionCategorizer.categorize(description: "AMAZON", amount: -9, userRules: [CategoryRule(pattern: "AMAZON", category: .leisure)])
        #expect(override.category == .leisure)
    }
}

@Suite("Learning from history")
struct CategoryLearningTests {
    private func learner() -> CategoryLearner {
        var examples: [CategoryExample] = []
        for _ in 0..<3 { examples.append(CategoryExample(text: "PAGO TARJ. 4598 BAR EL RINCON 0021 MADRID", merchant: "Bar El Rincon Madrid", category: .eatingOut, isIncome: false)) }
        for _ in 0..<3 { examples.append(CategoryExample(text: "COMPRA PANADERIA LA ESPIGA 0310", merchant: "Panaderia La Espiga", category: .supermarket, isIncome: false)) }
        for _ in 0..<2 { examples.append(CategoryExample(text: "CLUB PADEL VALLE 5521", merchant: "Club Padel Valle", category: .leisure, isIncome: false)) }
        examples.append(CategoryExample(text: "ACADEMIA PADEL VALLE", merchant: "Academia Padel Valle", category: .leisure, isIncome: false))
        examples.append(CategoryExample(text: "ZZZ", merchant: "Whatever", category: .other, isIncome: false))
        return CategoryLearner(examples: examples)
    }

    @Test func sameMerchantIsRecognisedEvenWithNoise() {
        let p = TransactionCategorizer.categorize(description: "PAGO TARJ. 9999 BAR EL RINCON 0077 MADRID", merchant: "Bar El Rincon Madrid", amount: -12, learner: learner())
        #expect(p.category == .eatingOut && p.source == .learned && !p.needsReview)
    }

    @Test func similarWordsAreGeneralised() {
        let p = TransactionCategorizer.categorize(description: "PISTA PADEL VALLE NORTE", amount: -18, learner: learner())
        #expect(p.category == .leisure && p.source == .learned)
    }

    @Test func unknownTextStaysUnknownAndOtherIsNotLearned() {
        let p = TransactionCategorizer.categorize(description: "XQZ 99812", amount: -20, learner: learner())
        #expect(p.category == .other && p.needsReview)
        #expect(learner().predict("ZZZ", merchant: "Whatever", isIncome: false) == nil)
    }

    @Test func userRulesAndKnownMerchantsStillWin() {
        let rules = [CategoryRule(pattern: "BAR EL RINCON", category: .leisure)]
        #expect(TransactionCategorizer.categorize(description: "BAR EL RINCON", amount: -5, userRules: rules, learner: learner()).category == .leisure)
        #expect(TransactionCategorizer.categorize(description: "MERCADONA", amount: -5, learner: learner()).source == .knownMerchant)
    }

    @Test func expenseHistoryDoesNotLeakIntoIncome() {
        #expect(learner().predict("BAR EL RINCON", merchant: "Bar El Rincon Madrid", isIncome: true) == nil)
    }

    @Test func advisorSuggestsWhileTypingAndStaysQuietWhenUnsure() {
        let advisor = CategoryAdvisor(rules: [], learner: learner())
        #expect(advisor.suggest(merchant: "Mercadona", type: .expense)?.category == .supermarket)
        #expect(advisor.suggest(merchant: "Bar El Rincon", type: .expense)?.category == .eatingOut)
        #expect(advisor.suggest(merchant: "xqz", type: .expense) == nil)
        #expect(advisor.suggest(merchant: "", type: .expense) == nil)
        #expect(advisor.suggest(merchant: "Nomina empresa", type: .income)?.category == .salary)
    }

    @Test func draftSuggestionNeverOverridesTheUsersChoice() {
        let advisor = CategoryAdvisor()
        var draft = TransactionDraft()
        draft.merchant = "Mercadona"
        draft.applySuggestion(from: advisor)
        #expect(draft.category == .supermarket && draft.suggestionReason != nil)
        draft.choose(.leisure)
        draft.merchant = "Zara"
        draft.applySuggestion(from: advisor)
        #expect(draft.category == .leisure)
    }

    @Test func widerCatalog() {
        func category(_ text: String) -> FinanceCategory { TransactionCategorizer.categorize(description: text, amount: -10).category }
        #expect(category("PAGO TARJ. 1234 PRIMARK MADRID") == .clothing)
        #expect(category("BASIC FIT SEVILLA") == .leisure)
        #expect(category("SANITAS SEGUROS") == .insurance)
        #expect(category("RECIBO DIGI") == .subscriptions)
        #expect(category("HIPERCOR") == .supermarket)
        #expect(category("PELUQUERIA MARI") == .leisure)
        #expect(category("CUOTA PRESTAMO 123") == .loans)
    }
}

@Suite("Duplicates")
struct DuplicateTests {
    let d = TestSupport.date(2026, 9, 2)

    @Test func fingerprintIsDeterministicAndSensitive() {
        let a = TransactionFingerprint.make(date: d, amount: -52.4, description: "Mercadona  Sevilla", account: "4827")
        let b = TransactionFingerprint.make(date: d, amount: -52.4, description: "MERCADONA SEVILLA", account: "4827")
        #expect(a == b)                                    // case / spacing insensitive
        #expect(a.count == 64)                             // SHA-256 hex
        #expect(a != TransactionFingerprint.make(date: d, amount: -52.41, description: "Mercadona Sevilla", account: "4827"))
        #expect(a != TransactionFingerprint.make(date: TestSupport.date(2026, 9, 3), amount: -52.4, description: "Mercadona Sevilla", account: "4827"))
        #expect(a != TransactionFingerprint.make(date: d, amount: -52.4, description: "Mercadona Sevilla", account: "9999"))
        #expect(a != TransactionFingerprint.make(date: d, amount: -52.4, description: "Mercadona Sevilla", account: "4827", occurrence: 2))
    }

    @Test func overlappingStatementsAreNotImportedTwice() throws {
        let first = "Fecha;Concepto;Importe\n01/09/2026;Mercadona;-10,00\n05/09/2026;Zara;-30,00\n"
        let second = "Fecha;Concepto;Importe\n01/09/2026;Mercadona;-10,00\n05/09/2026;Zara;-30,00\n20/09/2026;Lidl;-8,00\n"
        let parsedFirst = try Fixtures.parse(first).result.transactions
        let stored = parsedFirst.map(\.fingerprint)
        var options = ParseOptions(); options.existingFingerprints = stored
        let overlap = try Fixtures.parse(second, options: options).result.transactions
        #expect(overlap.count == 3)
        #expect(overlap.filter(\.isDuplicate).count == 2)
        #expect(overlap.filter(\.shouldImport).map(\.merchantName) == ["Lidl"])
    }

    @Test func identicalMovementsInOneFileAreNotCollapsed() throws {
        let csv = "Fecha;Concepto;Importe\n01/09/2026;Cafe;-1,50\n01/09/2026;Cafe;-1,50\n"
        let txs = try Fixtures.parse(csv).result.transactions
        #expect(Set(txs.map(\.fingerprint)).count == 2)
        // Re-importing the very same file marks both as duplicates, one-to-one.
        var options = ParseOptions(); options.existingFingerprints = txs.map(\.fingerprint)
        let again = try Fixtures.parse(csv, options: options).result.transactions
        #expect(again.allSatisfy { $0.isDuplicate })
    }

    @Test func detectorMarksAndUnselects() {
        let tx = ImportedTransaction(date: d, originalDescription: "X", merchantName: "X", amount: -1, category: .other, confidence: 1, fingerprint: "abc")
        let marked = DuplicateDetector(existingFingerprints: ["abc", nil]).mark([tx])
        #expect(marked[0].isDuplicate && !marked[0].shouldImport)
    }
}

@Suite("Transfers between own accounts")
struct InternalTransferTests {
    @Test func bbvaMentioningRevolutIsATransfer() throws {
        let result = try Fixtures.parse(Fixtures.bbva).result.transactions
        let transfer = try #require(result.first { $0.originalDescription.contains("REVOLUT") })
        #expect(transfer.isInternalTransfer)
        #expect(transfer.category == .transfers)
        #expect(transfer.originalDescription.contains("TRANSFERENCIA A REVOLUT"))   // source text kept
        // Ordinary rows are unaffected, and an unknown generic transfer is not silently treated as own money.
        #expect(result.first { $0.merchantName == "Mercadona" }?.isInternalTransfer == false)
        #expect(result.first { $0.originalDescription.contains("748292") }?.isInternalTransfer == false)
    }

    @Test func revolutTopUpIsFlaggedAndFeesAreApplied() throws {
        let result = try Fixtures.parse(Fixtures.revolut, name: "Revolut-statement").result.transactions
        #expect(result.count == 3)                                        // REVERTED row skipped
        #expect(result.first { $0.originalDescription.contains("Top-up") }?.isInternalTransfer == true)
        #expect(result.first { $0.merchantName == "Glovo" }?.amount == -20.5)   // amount − fee
        #expect(result.first { $0.merchantName == "Uber" }?.category == .transport)
    }

    @Test func oppositeMovementsInDifferentBanksArePaired() throws {
        let bbva = try Fixtures.parse(Fixtures.bbva).result.transactions
        let sent = try #require(bbva.first { $0.amount == -300 })
        let stored = [StoredMovement(id: UUID(), date: sent.date, signedAmount: -300, bankName: "BBVA", isInternalTransfer: true)]
        // A bare Revolut top-up with no bank wording at all is still paired by amount, sign and date.
        let csv = "Type,Product,Started Date,Completed Date,Description,Amount,Fee,Currency,State,Balance\nTRANSFER,Current,2026-09-06 10:00:00,2026-09-06 10:00:00,Alejandro,300.00,0.00,EUR,COMPLETED,300.00\n"
        var options = ParseOptions(); options.storedMovements = stored
        let paired = try Fixtures.parse(csv, name: "Revolut", options: options).result.transactions
        #expect(paired[0].isInternalTransfer)
        #expect(paired[0].pairedExistingID == stored[0].id)
        #expect(paired[0].transferConfidence > 0.9)
    }

    @Test func pairingRespectsBankAmountAndWindow() {
        func imported(_ amount: Double, _ day: Int) -> ImportedTransaction {
            ImportedTransaction(date: TestSupport.date(2026, 9, day), originalDescription: "Foo", merchantName: "Foo", amount: amount, category: .other, confidence: 0.2, fingerprint: "f\(day)")
        }
        let ordinary = StoredMovement(id: UUID(), date: TestSupport.date(2026, 9, 5), signedAmount: -300, bankName: "BBVA", isInternalTransfer: false)
        let config = OwnAccountsConfig(banks: OwnAccountsConfig.defaultBanks, ownNames: [])
        // An unrelated purchase/refund with matching amounts must keep counting in cash flow.
        let unrelated = InternalTransferDetector.apply(to: [imported(300, 6)], bankName: "Revolut", stored: [ordinary], config: config)[0]
        #expect(!unrelated.isInternalTransfer)
        #expect(unrelated.pairedExistingID == nil)
        // A recognised transfer provides the evidence needed to pair its other side.
        let stored = StoredMovement(id: UUID(), date: ordinary.date, signedAmount: ordinary.signedAmount, bankName: ordinary.bankName, isInternalTransfer: true)
        func run(_ tx: ImportedTransaction, bank: String?) -> Bool {
            InternalTransferDetector.apply(to: [tx], bankName: bank, stored: [stored], config: config)[0].isInternalTransfer
        }
        #expect(run(imported(300, 6), bank: "Revolut"))
        #expect(!run(imported(300, 6), bank: "BBVA"))        // same bank: not a transfer between accounts
        #expect(!run(imported(300.01, 6), bank: "Revolut"))  // amount differs
        #expect(!run(imported(300, 20), bank: "Revolut"))    // too far apart
        #expect(!run(imported(-300, 6), bank: "Revolut"))    // same direction
        #expect(!run(imported(300, 6), bank: nil))           // unknown bank
    }

    @Test func revolutInternalOperationsAndOwnName() {
        let config = OwnAccountsConfig(banks: OwnAccountsConfig.defaultBanks, ownNames: ["ALEJANDRO FONCUBIERTA"])
        #expect(InternalTransferDetector.textVerdict(description: "Exchanged to USD", bankName: "Revolut", config: config) != nil)
        #expect(InternalTransferDetector.textVerdict(description: "To pocket Vacaciones", bankName: "Revolut", config: config) != nil)
        #expect(InternalTransferDetector.textVerdict(description: "Transfer to ALEJANDRO FONCUBIERTA", bankName: "BBVA", config: config) != nil)
        #expect(InternalTransferDetector.textVerdict(description: "Transfer to Maria Lopez", bankName: "BBVA", config: config) == nil)
        // A bank's own name inside its own statement is not evidence.
        #expect(InternalTransferDetector.textVerdict(description: "COMISION BBVA", bankName: "BBVA", config: config) == nil)
    }

    @Test func summaryExcludesTransfersFromTotals() throws {
        let txs = try Fixtures.parse(Fixtures.bbva).result.transactions
        let summary = ImportSummary.make(fileName: "bbva.csv", txs)
        #expect(summary.internalTransfers == 1)
        #expect(summary.income == 2850)
        #expect(abs(summary.expenses - 97.4) < 1e-9)      // 52.40 + 45.00, not the 300 transfer
        #expect(summary.transferVolume == 300)
    }

    @Test func bankIsDetectedFromTheFile() throws {
        let bbva = try Fixtures.parse(Fixtures.bbva).bank
        let revolut = try Fixtures.parse(Fixtures.revolut).bank
        let unknown = try Fixtures.parse("Fecha;Concepto;Importe\n01/09/2026;Cafe;-2,00\n").bank
        #expect(bbva == "BBVA")
        #expect(revolut == "Revolut")
        #expect(unknown == nil)
    }

    @Test func accountIsReducedToLastFourDigits() throws {
        let txs = try Fixtures.parse(Fixtures.bbva).result.transactions
        #expect(txs.allSatisfy { $0.accountIdentifier == "1332" })
        #expect(AccountMask.display("1332") == "•••• 1332")
    }
}

@Suite("Transaction draft & filters")
struct DraftAndFilterTests {
    @Test func draftValidation() {
        var draft = TransactionDraft()
        #expect(!draft.isValid)
        draft.amountText = "12,50"
        #expect(draft.parsedAmount == 12.5)
        draft.amountText = "-0"
        #expect(!draft.isValid)
        draft.setType(.income)
        #expect(FinanceCategory.incomeCategories.contains(draft.category))
    }

    @Test func filterAndGrouping() {
        let all = [
            TestSupport.tx(10, .expense, .supermarket, 2026, 9, 3, merchant: "Mercadona"),
            TestSupport.tx(20, .expense, .transport, 2026, 9, 3, merchant: "Uber"),
            TestSupport.tx(900, .income, .salary, 2026, 9, 1, merchant: "Nómina"),
            TestSupport.tx(300, .expense, .transfers, 2026, 9, 5, transfer: true, merchant: "Revolut"),
            TestSupport.tx(5, .expense, .other, 2026, 8, 3)
        ]
        var filter = TransactionFilter(month: TestSupport.date(2026, 9, 15))
        #expect(filter.apply(to: all).count == 4)
        filter.kind = .expense
        #expect(filter.apply(to: all).count == 2)          // transfer excluded from "expenses"
        filter.kind = .transfer
        #expect(filter.apply(to: all).count == 1)
        filter = TransactionFilter(month: TestSupport.date(2026, 9, 15), search: "nomina")
        #expect(filter.apply(to: all).count == 1)          // accent-insensitive search
        let groups = TransactionFilter.groupedByDay(TransactionFilter(month: TestSupport.date(2026, 9, 15)).apply(to: all))
        #expect(groups.map(\.transactions.count) == [1, 2, 1])
    }

    @Test func subscriptionsWithShortHistoryAndLegacyNames() {
        let now = TestSupport.date(2026, 10, 7)
        let claude = TestSupport.tx(22, .expense, .other, 2026, 10, 2, merchant: "CLAUDE* subscription")
        let bevel = TestSupport.tx(6, .expense, .health, 2026, 10, 3, merchant: "Bevel")
        let chat = TestSupport.tx(23, .expense, .subscriptions, 2026, 9, 7, merchant: "OpenAI")
        let credit = TestSupport.tx(10, .expense, .subscriptions, 2026, 9, 14, merchant: "OPENAI* CHATGPT CREDIT")
        let apple = TestSupport.tx(9, .expense, .subscriptions, 2026, 10, 1, merchant: "APPLE.COM/BILL")
        let transfer = TestSupport.tx(22, .expense, .other, 2026, 10, 2, transfer: true, merchant: "Claude")
        let found = RecurringDetector.detect([claude, bevel, chat, credit, apple, transfer], now: now)
        #expect(Set(found.map(\.name)) == ["Anthropic", "Bevel", "OpenAI"])
        #expect(found.allSatisfy { $0.category == .subscriptions && $0.occurrences == 1 })
        #expect(found.first { $0.name == "OpenAI" }?.typicalAmount == 23)
        #expect(RecurringDetector.detect([claude], excluding: ["ANTHROPIC"], now: now).isEmpty)
        #expect(RecurringDetector.detect([claude], now: TestSupport.date(2026, 12, 1)).isEmpty)
    }

    @Test func recurringDetectionNeedsMonthlyRhythm() {
        let now = TestSupport.date(2026, 9, 20)
        let netflix = (0..<4).map { TestSupport.tx(17.99, .expense, .subscriptions, 2026, 9 - $0, 6, merchant: "Netflix") }
        let uber = [TestSupport.tx(12, .expense, .transport, 2026, 9, 1, merchant: "Uber"), TestSupport.tx(30, .expense, .transport, 2026, 9, 9, merchant: "Uber")]
        let found = RecurringDetector.detect(netflix + uber, now: now)
        #expect(found.map(\.name) == ["Netflix"])
        #expect(RecurringDetector.detect(netflix, excluding: ["NETFLIX"], now: now).isEmpty)
    }
}

@Suite("Command palette search")
struct CommandPaletteSearchTests {
    @Test func matchesAllWordsIgnoringCaseAndAccents() {
        #expect(CommandPaletteSearch.matches("", in: "Préstamos"))
        #expect(CommandPaletteSearch.matches("prestamos", in: "Préstamos Compromisos"))
        #expect(CommandPaletteSearch.matches("COMPRO prest", in: "Préstamos Compromisos"))
        #expect(!CommandPaletteSearch.matches("inversiones", in: "Préstamos Compromisos"))
    }
}

@Suite("Month report dates")
struct MonthReportTests {
    private let calendar: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 10))! }

    @Test func opensOnTheClosedMonthDuringTheFirstDays() {
        #expect(MonthReport.defaultMonth(today: date(2027, 1, 3), calendar: calendar) == calendar.startOfMonth(for: date(2026, 12, 1)))
        #expect(MonthReport.defaultMonth(today: date(2026, 12, 22), calendar: calendar) == calendar.startOfMonth(for: date(2026, 12, 1)))
    }

    @Test func pastMonthsAreMeasuredToTheirLastDay() {
        let ref = MonthReport.referenceDate(for: date(2026, 2, 1), today: date(2026, 12, 22), calendar: calendar)
        #expect(calendar.component(.day, from: ref) == 28)
        #expect(MonthReport.referenceDate(for: date(2026, 12, 1), today: date(2026, 12, 22), calendar: calendar) == date(2026, 12, 22))
    }

    @Test func cannotAdvancePastTheCurrentMonth() {
        #expect(MonthReport.canAdvance(from: date(2026, 11, 1), today: date(2026, 12, 22), calendar: calendar))
        #expect(!MonthReport.canAdvance(from: date(2026, 12, 1), today: date(2026, 12, 22), calendar: calendar))
    }
}

@Suite("Mangled bank text end to end")
struct MangledBankTextImportTests {
    @Test func statementWithCorruptedNamesImportsWithRepairedMerchants() throws {
        let csv = """
        Fecha;Concepto;Importe;Saldo
        02/10/2026;COMPRA TARJ. 4598 TABERNA SANLUQUEãA 0021 SEVILLA;-23,40;1.200,00
        03/10/2026;COMPRA TARJ. 4598 MCDONALDûS 0378 SEVILLA;-8,90;1.191,10
        04/10/2026;COMPRA TARJ. 4598 MERCADONA 0378 SEVILLA;-45,10;1.146,00
        """
        let (_, _, result, _) = try Fixtures.parse(csv)
        let byAmount = Dictionary(uniqueKeysWithValues: result.transactions.map { ($0.amount, $0) })
        let taberna = try #require(byAmount[-23.40])
        #expect(taberna.merchantName.contains("ã") == false)
        #expect(taberna.merchantName.lowercased().contains("sanluquena"))
        // The bank's original text is kept untouched, so duplicate detection keeps working.
        #expect(taberna.originalDescription.contains("SANLUQUEãA"))
        let mcdonalds = try #require(byAmount[-8.90])
        #expect(mcdonalds.merchantName.contains("û") == false)
        #expect(try #require(byAmount[-45.10]).merchantName == "Mercadona")
    }
}
