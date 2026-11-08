import Foundation
import SwiftData
import Observation

/// Drives the whole import wizard. Nothing is written to the database until `commit`.
@MainActor
@Observable
final class ImportViewModel {
    enum Step { case pickFile, loading, chooseSheet, mapping, preview, investmentPreview, review, result }

    var step: Step = .pickFile
    var fileName = ""
    var errorMessage: String?

    var candidates: [SheetCandidate] = []
    var table: SpreadsheetTable?
    var mapping = StatementColumnMapping()
    var bankName: String?
    var accountIdentifier = ""
    var transactions: [ImportedTransaction] = []
    var investmentPreview: InvestmentStatementPreview?
    var skippedRows = 0
    var result: ImportCommitResult?

    /// Manual exchange rates (base units per 1 foreign unit) for statements with several currencies.
    var fxRates: [String: Double] = ExchangeRates.load()

    private(set) var reviewedIDs = Set<UUID>()
    private(set) var learnIDs = Set<UUID>()
    private var rawSheets: [RawSheet] = []
    private var storedContext: ImportCommitService.Context?

    static let knownBanks = StatementBankDetector.knownBanks

    // MARK: Step 1 — file

    func load(url: URL, context: ModelContext) async {
        step = .loading
        errorMessage = nil
        fileName = url.lastPathComponent
        do {
            storedContext = try ImportCommitService.loadContext(context)
            let analysis = try await Task.detached(priority: .userInitiated) { () -> ([RawSheet], [SheetCandidate]) in
                let sheets = try BankStatementImportService.loadSheets(from: url)
                return (sheets, BankStatementImportService.candidates(from: sheets))
            }.value
            rawSheets = analysis.0
            candidates = analysis.1
            if let investmentTable = rawSheets.lazy.compactMap({ ColumnDetector.buildTable(from: $0) }).first(where: { InvestmentStatementImportService.kind(of: $0) != nil }) {
                let parsed = try InvestmentStatementImportService.parse(table: investmentTable, fileName: fileName)
                investmentPreview = InvestmentStatementImportService.markDuplicates(parsed, fileName: fileName, existing: try context.fetch(FetchDescriptor<InvestmentTransaction>()))
                step = .investmentPreview
                return
            }

            if candidates.isEmpty {
                // Maybe the structure is just unrecognised: let the user map columns by hand.
                if let table = rawSheets.lazy.compactMap({ ColumnDetector.buildTable(from: $0) }).first {
                    self.table = table
                    mapping = ColumnDetector.detectMapping(for: table)
                    bankName = StatementBankDetector.detect(table: table, fileName: fileName)
                    errorMessage = StatementImportError.missingColumns([loc("Date"), loc("Amount")]).errorDescription
                    step = .mapping
                } else {
                    throw StatementImportError.noTransactionData
                }
            } else if candidates.count > 1 {
                step = .chooseSheet
            } else {
                select(candidates[0])
            }
        } catch {
            fail(error)
        }
    }

    func select(_ candidate: SheetCandidate) {
        table = candidate.table
        bankName = StatementBankDetector.detect(table: candidate.table, fileName: fileName)
        if let remembered = MappingProfileStore.load(for: candidate.table) {
            mapping = remembered
            parse()
        } else {
            mapping = candidate.mapping
            if mapping.needsConfirmation { step = .mapping } else { parse() }
        }
    }

    // MARK: Step 2 — mapping & parsing

    func confirmMapping() {
        guard let table else { return }
        MappingProfileStore.save(mapping, for: table, bankName: bankName)
        parse()
    }

    /// Parses off the main actor; the preview only appears once everything is categorised.
    func parse() {
        guard let table, let storedContext else { return }
        step = .loading
        errorMessage = nil
        var options = ParseOptions()
        options.bankName = bankName
        options.accountIdentifier = accountIdentifier
        options.userRules = storedContext.rules
        options.learner = storedContext.learner
        options.existingFingerprints = storedContext.fingerprints
        options.storedMovements = storedContext.stored
        options.fxRates = fxRates
        let mapping = mapping
        let opts = options
        Task {
            do {
                let parsed = try await Task.detached(priority: .userInitiated) {
                    try BankStatementImportService.parse(table: table, mapping: mapping, options: opts)
                }.value
                transactions = parsed.transactions
                skippedRows = parsed.skipped.count
                reviewedIDs = []; learnIDs = []
                step = .preview
            } catch {
                fail(error, backTo: .mapping)
            }
        }
    }

    private func fail(_ error: Error, backTo: Step = .pickFile) {
        ErrorLog.shared.record(.warning, "import", "A statement could not be imported (step: \(step)).", error: error)
        errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        step = backTo
    }

    // MARK: Foreign currencies

    struct ForeignCurrency: Identifiable, Equatable {
        let code: String
        let count: Int
        let rate: Double?
        var id: String { code }
    }

    /// Currencies other than the base one found in the statement, with the rate in use (if any).
    var foreignCurrencies: [ForeignCurrency] {
        let grouped = Dictionary(grouping: transactions.filter(\.isForeignCurrency), by: { $0.originalCurrencyCode ?? "" })
        return grouped.map { ForeignCurrency(code: $0.key, count: $0.value.count, rate: $0.value.first?.fxRate) }.sorted { $0.code < $1.code }
    }

    /// Selected movements still counted at face value because their currency has no rate.
    var pendingRateCount: Int { transactions.filter { $0.shouldImport && !$0.isDuplicate && $0.needsFXRate }.count }

    func setRate(_ code: String, _ rate: Double) {
        guard rate.isFinite, rate > 0 else { return }
        fxRates[code] = rate
        ExchangeRates.remember(rate, for: code)
        for index in transactions.indices where transactions[index].originalCurrencyCode == code {
            guard let original = transactions[index].originalAmount else { continue }
            var converted = ExchangeRates.convert(original, rate: rate)
            if converted == 0 { converted = original < 0 ? -0.01 : 0.01 }
            transactions[index].amount = converted
            transactions[index].fxRate = rate
        }
    }

    // MARK: Step 3 — editing

    var summary: ImportSummary { ImportSummary.make(fileName: fileName, transactions) }

    var reviewQueue: [ImportedTransaction] {
        transactions.filter { $0.needsReview && !$0.isDuplicate && $0.shouldImport }
    }

    func update(_ id: UUID, _ change: (inout ImportedTransaction) -> Void) {
        guard let index = transactions.firstIndex(where: { $0.id == id }) else { return }
        change(&transactions[index])
    }

    func toggleImport(_ id: UUID) { update(id) { $0.shouldImport.toggle() } }

    func setTransfer(_ id: UUID, _ isTransfer: Bool) {
        update(id) {
            $0.isInternalTransfer = isTransfer
            $0.needsReview = false
            $0.transferReason = isTransfer ? loc("Marked by you") : nil
            if isTransfer { $0.category = .transfers } else if $0.category == .transfers { $0.category = .other; $0.needsReview = true }
        }
        reviewedIDs.insert(id)
    }

    /// Changes the category; with `always`, also remembers a rule and applies it to look-alikes in this file.
    func setCategory(_ id: UUID, _ category: FinanceCategory, always: Bool) {
        guard let current = transactions.first(where: { $0.id == id }) else { return }
        let key = TransactionFingerprint.normalize(current.merchantName)
        update(id) {
            $0.categoryWasConfirmed = true
            $0.category = category; $0.confidence = 1; $0.needsReview = false
            $0.categorySource = .userRule; $0.categoryReason = loc("Chosen by you")
            if $0.isInternalTransfer && category != .transfers { $0.isInternalTransfer = false }
        }
        reviewedIDs.insert(id)
        guard always, !key.isEmpty else { return }
        learnIDs.insert(id)
        for index in transactions.indices where transactions[index].id != id
            && TransactionFingerprint.normalize(transactions[index].merchantName) == key
            && transactions[index].categorySource != .userRule {
            transactions[index].category = category
            transactions[index].categoryWasConfirmed = true
            transactions[index].confidence = 1
            transactions[index].needsReview = false
            transactions[index].categorySource = .userRule
            transactions[index].categoryReason = loc("Your rule for “%@”", current.merchantName)
        }
    }

    func markReviewed(_ id: UUID) { reviewedIDs.insert(id); update(id) { $0.needsReview = false; $0.categoryWasConfirmed = true } }

    func selectAll(_ value: Bool) {
        for index in transactions.indices where !transactions[index].isDuplicate { transactions[index].shouldImport = value }
    }

    // MARK: Step 4 — commit

    func commit(context: ModelContext) {
        if let investmentPreview {
            do {
                result = try InvestmentStatementImportService.commit(investmentPreview, fileName: fileName, in: context)
                step = .result
            } catch { errorMessage = error.localizedDescription }
            return
        }
        let learned = transactions.filter { learnIDs.contains($0.id) }
            .map { LearnedRule(merchantPattern: $0.merchantName, category: $0.category) }
        do {
            result = try ImportCommitService.commit(transactions, learnedRules: learned, reviewedCount: reviewedIDs.count, in: context)
            step = .result
        } catch {
            ErrorLog.shared.record(.error, "import", "Saving an import failed; nothing was stored.", error: error)
            errorMessage = loc("The import could not be completed and nothing was saved: %@", error.localizedDescription)
        }
    }

    func reset() {
        self.step = .pickFile; errorMessage = nil; candidates = []; table = nil; transactions = []
        accountIdentifier = ""; investmentPreview = nil; result = nil; reviewedIDs = []; learnIDs = []; rawSheets = []; skippedRows = 0
    }
}
