import Foundation

/// Resolves user-facing strings. Keys are the English text, so a missing translation
/// degrades gracefully to English instead of showing a technical key.
enum Localizer {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var cache: [String: Bundle] = [:]

    static var bundle: Bundle {
        let language = AppPreferences.language
        guard language != .system else { return .main }
        lock.lock(); defer { lock.unlock() }
        if let cached = cache[language.rawValue] { return cached }
        let resolved = Bundle.main.path(forResource: language.rawValue, ofType: "lproj")
            .flatMap(Bundle.init(path:)) ?? .main
        cache[language.rawValue] = resolved
        return resolved
    }
}

func loc(_ key: String) -> String {
    Localizer.bundle.localizedString(forKey: key, value: key, table: nil)
}

/// Formats a localized string. When the first argument is the integer 1 and a singular variant
/// (`"<key> [one]"`) exists in the table, that variant is used ("1 movement" instead of "1 movements").
func loc(_ key: String, _ arguments: CVarArg...) -> String {
    var format = loc(key)
    if let count = arguments.first as? Int, count == 1 {
        let singularKey = key + " [one]"
        let singular = Localizer.bundle.localizedString(forKey: singularKey, value: nil, table: nil)
        if singular != singularKey { format = singular }
    }
    return String(format: format, locale: AppPreferences.locale, arguments: arguments)
}
