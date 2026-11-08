import Foundation

/// Manually entered exchange rates (no network): base-currency units per 1 unit of a foreign currency.
/// The last rate used for each currency is remembered to prefill the next movement.
enum ExchangeRates {
    static func storageKey(base: String) -> String { "fxRates.\(base.uppercased())" }

    static func load(base: String = AppPreferences.currencyCode, defaults: UserDefaults = .standard) -> [String: Double] {
        (defaults.dictionary(forKey: storageKey(base: base)) as? [String: Double]) ?? [:]
    }

    static func remember(_ rate: Double, for code: String, base: String = AppPreferences.currencyCode, defaults: UserDefaults = .standard) {
        guard rate.isFinite, rate > 0, code.uppercased() != base.uppercased() else { return }
        var all = load(base: base, defaults: defaults)
        all[code.uppercased()] = rate
        defaults.set(all, forKey: storageKey(base: base))
    }

    static func rate(for code: String, base: String = AppPreferences.currencyCode, defaults: UserDefaults = .standard) -> Double? {
        if code.uppercased() == base.uppercased() { return 1 }
        return load(base: base, defaults: defaults)[code.uppercased()]
    }

    static func convert(_ amount: Double, rate: Double) -> Double {
        CurrencyFormatter.roundedCents(amount * rate)
    }

    /// Currencies offered in the entry form: the base one, the common ones and any already used.
    static func choices(base: String = AppPreferences.currencyCode, defaults: UserDefaults = .standard) -> [String] {
        var seen = Set<String>()
        return ([base.uppercased()] + AppPreferences.supportedCurrencies + ["JPY", "CAD", "AUD", "SEK", "NOK", "DKK", "PLN", "MXN"] + load(base: base, defaults: defaults).keys.sorted())
            .filter { seen.insert($0).inserted }
    }
}
