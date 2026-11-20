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

extension Localizer {
    /// Table keys that may hold a singular variant of `key`, in order of preference. An argument that is the
    /// integer 1 selects `"<key> [one]"` when it is the first argument and `"<key> [one:N]"` when it is the
    /// N-th (counting from 1), so a count that is not the first placeholder can still be made singular.
    static func singularKeys(for key: String, arguments: [CVarArg]) -> [String] {
        arguments.enumerated().compactMap { index, argument in
            guard let count = argument as? Int, count == 1 else { return nil }
            return index == 0 ? key + " [one]" : key + " [one:\(index + 1)]"
        }
    }
}

/// Formats a localized string. When an argument is the integer 1 and a singular variant of the key exists in the
/// table (see `Localizer.singularKeys`), that variant is used ("1 movement" instead of "1 movements").
func loc(_ key: String, _ arguments: CVarArg...) -> String {
    var format = loc(key)
    for singularKey in Localizer.singularKeys(for: key, arguments: arguments) {
        let singular = Localizer.bundle.localizedString(forKey: singularKey, value: nil, table: nil)
        if singular != singularKey { format = singular; break }
    }
    return String(format: format, locale: AppPreferences.locale, arguments: arguments)
}
