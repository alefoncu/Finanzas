import Testing
import Foundation
import SwiftData
#if canImport(FinanceLogic)
@testable import FinanceLogic
#else
@testable import Finanzas
#endif

@Suite("Confirmed personal learning")
struct PersonalLearningTests {
    func example(_ category: FinanceCategory, confirmed: Bool = true, income: Bool = false) -> CategoryExample {
        CategoryExample(text: "Amazon", merchant: "Amazon", category: category, isIncome: income, isUserConfirmed: confirmed)
    }

    @Test func personalCorrectionOutranksCatalogAndAutomaticHistory() {
        var history = Array(repeating: example(.shopping, confirmed: false), count: 50)
        history.append(example(.education))
        let prediction = TransactionCategorizer.categorize(description: "AMAZON EU", merchant: "Amazon", amount: -30, learner: CategoryLearner(examples: history))
        #expect(prediction.category == .education)
        #expect(prediction.source == .learned)
        #expect(!prediction.needsReview)
    }

    @Test func conflictingChoicesNeedReviewEvenWithAnUnequalMajority() {
        var history = Array(repeating: example(.shopping), count: 20)
        history.append(example(.education))
        let prediction = TransactionCategorizer.categorize(description: "Amazon", merchant: "Amazon", amount: -30, learner: CategoryLearner(examples: history))
        #expect(prediction.needsReview)
        #expect(prediction.source == .learned)
        let resolved = TransactionCategorizer.categorize(description: "Amazon", merchant: "Amazon", amount: -30,
            userRules: [CategoryRule(pattern: "Amazon", category: .education)], learner: CategoryLearner(examples: history))
        #expect(resolved.category == .education && !resolved.needsReview)
    }

    @Test func directionsStaySeparateAndOtherCanBeAnExplicitChoice() {
        let learner = CategoryLearner(examples: [example(.education), example(.other, income: true)])
        let expense = TransactionCategorizer.categorize(description: "Amazon", merchant: "Amazon", amount: -30, learner: learner)
        let income = TransactionCategorizer.categorize(description: "Amazon", merchant: "Amazon", amount: 30, learner: learner)
        #expect(expense.category == .education)
        #expect(income.category == .other && !income.needsReview)
        #expect(!CategoryLearner(examples: [example(.other)]).isEmpty)
    }

    @Test func tiesAreDeterministicAndUnrelatedMerchantsKeepDefaults() {
        let a = CategoryLearner(examples: [example(.shopping), example(.education)])
        let b = CategoryLearner(examples: [example(.education), example(.shopping)])
        #expect(a.predict("Amazon", merchant: "Amazon", isIncome: false) == b.predict("Amazon", merchant: "Amazon", isIncome: false))
        #expect(TransactionCategorizer.categorize(description: "Mercadona", merchant: "Mercadona", amount: -30, learner: a).category == .supermarket)
    }

    @Test @MainActor func editingCategoryTeachesButEditingNoteDoesNot() {
        let tx = FinanceTransaction(amount: 30, category: .shopping, type: .expense, merchantName: "Amazon", source: .bankImport)
        var draft = TransactionDraft(tx)
        draft.note = "Receipt checked"
        draft.apply(to: tx)
        #expect(!tx.categoryWasConfirmed)
        draft.choose(.education)
        draft.apply(to: tx)
        #expect(tx.categoryWasConfirmed)
        let learner = CategoryAdvisor.learner(from: [tx])
        #expect(learner.predict("Amazon", merchant: "Amazon", isIncome: false)?.category == .education)
        tx.splits = [TransactionSplit(category: .shopping, amount: 10)]
        #expect(CategoryAdvisor.learner(from: [tx]).isEmpty)
        tx.splits = []; tx.isInternalTransfer = true
        #expect(CategoryAdvisor.learner(from: [tx]).isEmpty)
    }

    @Test @MainActor func confirmationSurvivesImportAndBackupWithoutConfirmingGuesses() throws {
        let store = try StoreTestSupport.memory()
        var item = ImportedTransaction(date: Date(), originalDescription: "Amazon", merchantName: "Amazon", amount: -30,
            category: .education, confidence: 1, fingerprint: "personal-learning-test")
        item.categoryWasConfirmed = true
        _ = try ImportCommitService.commit([item], learnedRules: [], in: store.context)
        let tx = try #require(store.context.fetch(FetchDescriptor<FinanceTransaction>()).first)
        #expect(tx.categoryWasConfirmed)
        let backup = try DataExportService.exportAll(from: store.context, defaults: StoreTestSupport.defaults())
        let copy = try StoreTestSupport.memory()
        try BackupRestoreService.restore(backup, into: copy.context, mode: .merge, restorePreferences: false)
        let restored = try #require(copy.context.fetch(FetchDescriptor<FinanceTransaction>()).first)
        #expect(restored.categoryWasConfirmed)
        var bundle = try BackupRestoreService.decode(backup)
        bundle.transactions[0].categoryWasConfirmed = nil
        let old = try #require(BackupRestoreService.build(bundle).transactions.first)
        #expect(!old.categoryWasConfirmed)
    }
}

@Suite("Transfer ambiguity")
struct TransferAmbiguityTests {
    @Test func equalCandidatesRequireReviewInsteadOfAnArbitraryMatch() {
        let date = TestSupport.date(2026, 9, 5)
        let incoming = ImportedTransaction(date: date, originalDescription: "Transfer received", merchantName: "Transfer", amount: 100,
            category: .other, confidence: 0.2, fingerprint: "ambiguous-transfer")
        let stored = [
            StoredMovement(id: UUID(), date: date, signedAmount: -100, bankName: "BBVA", isInternalTransfer: true),
            StoredMovement(id: UUID(), date: date.addingTimeInterval(60), signedAmount: -100, bankName: "BBVA", isInternalTransfer: true)
        ]
        let result = InternalTransferDetector.apply(to: [incoming], bankName: "Revolut", stored: stored, config: OwnAccountsConfig(banks: [], ownNames: []))[0]
        #expect(result.pairedExistingID == nil)
        #expect(!result.isInternalTransfer && result.needsReview)
        #expect(result.categoryReason != nil)
    }

    @Test func clearOwnTransferRemainsNeutralWithoutClaimingACounterpart() {
        let date = TestSupport.date(2026, 9, 5)
        let incoming = ImportedTransaction(date: date, originalDescription: "Top-up by card", merchantName: "Top-up", amount: 100,
            category: .other, confidence: 0.2, fingerprint: "own-transfer")
        let stored = (0..<2).map { _ in StoredMovement(id: UUID(), date: date, signedAmount: -100, bankName: "BBVA", isInternalTransfer: true) }
        let result = InternalTransferDetector.apply(to: [incoming], bankName: "Revolut", stored: stored, config: OwnAccountsConfig(banks: [], ownNames: []))[0]
        #expect(result.isInternalTransfer)
        #expect(result.pairedExistingID == nil)
    }
}
