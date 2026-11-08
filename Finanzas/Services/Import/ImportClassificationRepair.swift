import Foundation
import SwiftData

/// Repairs only machine-assigned labels; documented holdings and personal category confirmations remain authoritative.
enum ImportClassificationRepair {
    @discardableResult
    static func repair(context: ModelContext, config: OwnAccountsConfig = .current(), beforeRepair: () throws -> Void) throws -> Int {
        // A rollback must never discard an unrelated edit still being entered.
        guard !context.hasChanges else { return 0 }
        let movements = try context.fetch(FetchDescriptor<FinanceTransaction>())
        let activities = try context.fetch(FetchDescriptor<InvestmentTransaction>()).filter(CryptoHoldings.isCryptoActivity)
        let positions = try context.fetch(FetchDescriptor<InvestmentPosition>())
        let crypto = positions.filter { position in
            position.assetType == .other && activities.contains {
                $0.positionID == position.id || ($0.positionID == nil && $0.symbol == position.symbol && $0.currencyCode == position.currencyCode)
            }
        }
        let rent = movements.filter { tx in
            guard tx.source == .bankImport, tx.type == .expense, !tx.categoryWasConfirmed,
                  let text = tx.originalDescription, RecurringDetector.isRent(text) else { return false }
            if !tx.isInternalTransfer { return tx.category != .housing }
            // Revisit the old account-holder-name heuristic, not manually labelled transfers or bank-to-bank pairs.
            let normalized = MerchantCatalog.tokenized(text)
            return config.ownNames.contains { !$0.isEmpty && normalized.contains(MerchantCatalog.tokenized($0)) }
                && InternalTransferDetector.textVerdict(description: text, bankName: tx.bankName, config: config) == nil
        }
        guard !crypto.isEmpty || !rent.isEmpty else { return 0 }
        try beforeRepair()
        do {
            for position in crypto { position.assetType = .crypto }
            for tx in rent { tx.category = .housing; tx.isInternalTransfer = false; tx.touch() }
            try context.save()
            return crypto.count + rent.count
        } catch { context.rollback(); throw error }
    }
}
