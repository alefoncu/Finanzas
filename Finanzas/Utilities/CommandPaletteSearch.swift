import Foundation

/// Matching for the ⌘K palette: every word typed must appear in the command text, ignoring case and accents.
enum CommandPaletteSearch {
    static func normalized(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
    }

    static func matches(_ query: String, in text: String) -> Bool {
        let words = normalized(query).split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let haystack = normalized(text)
        return words.allSatisfy { haystack.contains($0) }
    }
}
