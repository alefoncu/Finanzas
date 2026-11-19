import Foundation

/// Language the user can force inside the app.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, es, en
    var id: String { rawValue }
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case system, dark, light
    var id: String { rawValue }
}

/// Central place for the keys of the values stored in `UserDefaults` / `@AppStorage`.
enum AppPreferences {
    static let currencyKey = "currencyCode"
    static let appearanceKey = "appearance"
    static let languageKey = "appLanguage"
    static let openingBalanceKey = "openingBalance"
    static let savingsTargetKey = "monthlySavingsTarget"
    static let onboardingDoneKey = "onboardingDone"
    /// When on, amounts shown by `CurrencyText` are replaced by a mask (screen sharing, public places).
    static let hideAmountsKey = "hideAmounts"

    static let defaultCurrency = "EUR"
    static let supportedCurrencies = ["EUR", "USD", "GBP", "CHF"]

    static var currencyCode: String {
        UserDefaults.standard.string(forKey: currencyKey) ?? defaultCurrency
    }

    static var language: AppLanguage {
        AppLanguage(rawValue: UserDefaults.standard.string(forKey: languageKey) ?? "") ?? .system
    }

    static var openingBalance: Double { UserDefaults.standard.double(forKey: openingBalanceKey) }
    static var savingsTarget: Double { UserDefaults.standard.double(forKey: savingsTargetKey) }

    /// Locale used for number / date formatting, honouring the in-app language override.
    static var locale: Locale {
        switch language {
        case .system: return .autoupdatingCurrent
        case .es: return Locale(identifier: "es_ES")
        case .en: return Locale(identifier: "en_US")
        }
    }
}
