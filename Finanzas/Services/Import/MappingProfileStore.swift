import Foundation

/// Remembers confirmed column mappings by file shape, so the same bank export needs no questions next time.
/// Prepared to be keyed also by bank or account later (`StatementMappingProfile.bankName`).
enum MappingProfileStore {
    private static let key = "statementMappingProfiles"

    static func signature(for table: SpreadsheetTable) -> String {
        table.headers.map(ColumnDetector.normalizeHeader).joined(separator: "|")
    }

    static func load(for table: SpreadsheetTable, defaults: UserDefaults = .standard) -> StatementColumnMapping? {
        profiles(defaults).first { $0.signature == signature(for: table) }?.mapping
    }

    static func save(_ mapping: StatementColumnMapping, for table: SpreadsheetTable, bankName: String?, defaults: UserDefaults = .standard) {
        var all = profiles(defaults).filter { $0.signature != signature(for: table) }
        var stored = mapping
        stored.confidence = 1
        all.append(StatementMappingProfile(signature: signature(for: table), bankName: bankName, mapping: stored))
        if let data = try? JSONEncoder().encode(all.suffix(30)) { defaults.set(data, forKey: key) }
    }

    private static func profiles(_ defaults: UserDefaults) -> [StatementMappingProfile] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([StatementMappingProfile].self, from: data)) ?? []
    }

    static func clear(defaults: UserDefaults = .standard) { defaults.removeObject(forKey: key) }
}
