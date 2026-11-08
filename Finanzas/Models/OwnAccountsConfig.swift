import Foundation

/// Describes the user's own bank accounts so movements between them are not read as income/expenses.
struct OwnAccountsConfig: Equatable {
    struct Bank: Equatable {
        let name: String
        /// Uppercase tokens that identify this bank inside another bank's descriptions.
        let keywords: [String]
    }

    var banks: [Bank]
    /// Names of the account holder as they appear in transfer descriptions ("ALEJANDRO FONCUBIERTA").
    var ownNames: [String]

    static let defaultBanks = [
        Bank(name: "BBVA", keywords: ["BBVA"]),
        Bank(name: "Revolut", keywords: ["REVOLUT"])
    ]

    static let ownNamesKey = "ownAccountHolderNames"

    static func current() -> OwnAccountsConfig {
        let raw = UserDefaults.standard.string(forKey: ownNamesKey) ?? ""
        let names = raw.split(separator: ",").map { TransactionFingerprint.normalize(String($0)) }.filter { $0.count >= 4 }
        return OwnAccountsConfig(banks: defaultBanks, ownNames: names)
    }
}
