import Foundation

/// Which spreadsheet column holds which piece of a bank movement. `nil` = not present.
struct StatementColumnMapping: Codable, Equatable {
    var dateColumn: Int?
    var valueDateColumn: Int?
    var descriptionColumn: Int?
    var amountColumn: Int?
    var debitColumn: Int?
    var creditColumn: Int?
    var balanceColumn: Int?
    var currencyColumn: Int?
    var accountColumn: Int?
    /// Revolut-style fee column (subtracted from the amount).
    var feeColumn: Int?
    /// Completed / reverted / pending… rows that are not settled are skipped.
    var statusColumn: Int?
    /// Extra text columns (type, observations…) appended to the description so nothing is lost.
    var detailColumns: [Int] = []
    /// 0…1, how sure the detector is. Below `confirmationThreshold` the user must confirm.
    var confidence: Double = 0

    static let confirmationThreshold = 0.8

    var hasAmountSource: Bool { amountColumn != nil || debitColumn != nil || creditColumn != nil }
    var isUsable: Bool { dateColumn != nil && hasAmountSource }
    var needsConfirmation: Bool { !isUsable || descriptionColumn == nil || confidence < Self.confirmationThreshold }
}

/// A remembered mapping, keyed by the shape of the file (header signature). Prepared so it can later
/// also be associated with a bank name or account.
struct StatementMappingProfile: Codable, Equatable {
    let signature: String
    var bankName: String?
    var mapping: StatementColumnMapping
}
