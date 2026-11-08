import Foundation
import SwiftData

struct ImportCommitResult: Equatable {
    var imported = 0
    var duplicatesIgnored = 0
    var transfersMarked = 0
    var reviewed = 0
    var rulesLearned = 0
}

struct LearnedRule: Equatable {
    let merchantPattern: String
    let category: FinanceCategory
}

/// Reads what the importer needs from the store and writes the confirmed movements as one operation.
enum ImportCommitService {

    struct Context {
        var fingerprints: [String?]
        var stored: [StoredMovement]
        var rules: [CategoryRule]
        var learner: CategoryLearner = .empty
    }

    static func loadContext(_ context: ModelContext) throws -> Context {
        let transactions = try context.fetch(FetchDescriptor<FinanceTransaction>())
        let rules = try context.fetch(FetchDescriptor<MerchantCategoryRule>()).compactMap(\.asCategoryRule)
        let stored = transactions.compactMap { tx -> StoredMovement? in
            guard tx.bankName != nil else { return nil }
            return StoredMovement(id: tx.id, date: tx.date, signedAmount: tx.signedAmount, bankName: tx.bankName, isInternalTransfer: tx.isInternalTransfer, accountIdentifier: tx.accountIdentifier, originalDescription: tx.originalDescription ?? tx.note)
        }
        return Context(fingerprints: transactions.map(\.importFingerprint), stored: stored, rules: rules, learner: CategoryAdvisor.learner(from: transactions))
    }

    /// All-or-nothing: if saving fails, nothing from this import remains.
    static func commit(
        _ items: [ImportedTransaction],
        learnedRules: [LearnedRule],
        reviewedCount: Int = 0,
        in context: ModelContext
    ) throws -> ImportCommitResult {
        var result = ImportCommitResult()
        result.reviewed = reviewedCount
        let existing = DuplicateDetector(existingFingerprints: try context.fetch(FetchDescriptor<FinanceTransaction>()).map(\.importFingerprint))

        do {
            for item in items where item.shouldImport {
                // The statement may have been imported meanwhile: re-check unless the user chose to keep it.
                if !item.isDuplicate, existing.isDuplicate(item.fingerprint) { result.duplicatesIgnored += 1; continue }
                let transaction = FinanceTransaction(
                    amount: abs(item.amount), date: item.date, note: "", category: item.isInternalTransfer && item.categorySource != .userRule ? .transfers : item.category,
                    type: item.type, originalDescription: item.originalDescription, merchantName: item.merchantName,
                    importFingerprint: item.fingerprint, source: .bankImport, accountIdentifier: item.accountIdentifier,
                    bankName: item.bankName, isInternalTransfer: item.isInternalTransfer
                )
                if let code = item.originalCurrencyCode, let original = item.originalAmount, let rate = item.fxRate {
                    transaction.originalCurrencyCode = code
                    transaction.originalAmount = abs(original)
                    transaction.fxRateToBase = rate
                }
                transaction.categoryWasConfirmed = item.categoryWasConfirmed
                transaction.allocationMonth = item.allocationMonth
                context.insert(transaction)
                result.imported += 1
                if item.isInternalTransfer { result.transfersMarked += 1 }
            }
            result.duplicatesIgnored += items.filter { $0.isDuplicate && !$0.shouldImport }.count

            // The other half of a paired transfer, imported earlier from the other bank, becomes a transfer too.
            let pairedIDs = Set(items.filter { $0.shouldImport && $0.isInternalTransfer }.compactMap(\.pairedExistingID))
            if !pairedIDs.isEmpty {
                for tx in try context.fetch(FetchDescriptor<FinanceTransaction>()) where pairedIDs.contains(tx.id) && !tx.isInternalTransfer {
                    tx.isInternalTransfer = true
                    tx.category = .transfers
                    tx.touch()
                    result.transfersMarked += 1
                }
            }

            let rules = try context.fetch(FetchDescriptor<MerchantCategoryRule>())
            for learned in learnedRules {
                let pattern = TransactionFingerprint.normalize(learned.merchantPattern)
                guard !pattern.isEmpty else { continue }
                if let current = rules.first(where: { $0.merchantPattern == pattern }) {
                    current.category = learned.category
                    current.lastUsedAt = Date()
                } else {
                    context.insert(MerchantCategoryRule(merchantPattern: pattern, category: learned.category))
                }
                result.rulesLearned += 1
            }
            try context.save()
            return result
        } catch {
            context.rollback()
            throw error
        }
    }
}
