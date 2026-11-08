import Foundation
import SwiftData

/// Where and how often automatic backups are made. Stored in `UserDefaults`.
enum BackupPreferences {
    static let enabledKey = "autoBackupEnabled"
    static let intervalDaysKey = "autoBackupIntervalDays"
    static let keepCountKey = "autoBackupKeepCount"
    static let warnAfterDaysKey = "autoBackupWarnAfterDays"
    static let folderBookmarkKey = "autoBackupFolderBookmark"

    static let defaultIntervalDays = 7
    static let defaultKeepCount = 8
    static let defaultWarnAfterDays = 14

    static func isEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? true
    }
    static func intervalDays(_ defaults: UserDefaults = .standard) -> Int {
        let value = defaults.integer(forKey: intervalDaysKey)
        return value > 0 ? value : defaultIntervalDays
    }
    static func keepCount(_ defaults: UserDefaults = .standard) -> Int {
        let value = defaults.integer(forKey: keepCountKey)
        return value > 0 ? value : defaultKeepCount
    }
    static func warnAfterDays(_ defaults: UserDefaults = .standard) -> Int {
        let value = defaults.integer(forKey: warnAfterDaysKey)
        return value > 0 ? value : defaultWarnAfterDays
    }
}

struct BackupFile: Identifiable, Equatable {
    enum Kind: String { case automatic = "auto", manual = "manual", safety = "safety" }
    let url: URL
    let date: Date
    let kind: Kind
    let size: Int
    var id: URL { url }
}

enum BackupStatus: Equatable {
    /// Nothing to protect yet (no records) or backups are disabled.
    case notNeeded
    case never
    case recent(Date)
    /// Older than the warning threshold.
    case stale(Date, days: Int)
}

/// Writes rotating JSON copies of all data to a folder and reports how fresh they are.
final class AutoBackupService {
    let folder: URL
    private let defaults: UserDefaults
    private let calendar: Calendar

    static let fileExtension = "json"
    private static let prefix = "finanzas-backup"

    init(folder: URL, defaults: UserDefaults = .standard, calendar: Calendar = .current) {
        self.folder = folder
        self.defaults = defaults
        self.calendar = calendar
    }

    /// Default folder inside the app container (visible from Settings → "Show in Finder").
    static var defaultFolder: URL {
        URL.applicationSupportDirectory.appending(path: "Finanzas", directoryHint: .isDirectory).appending(path: "Backups", directoryHint: .isDirectory)
    }

    // MARK: Listing

    func files() -> [BackupFile] {
        let manager = FileManager.default
        guard let urls = try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey]) else { return [] }
        return urls.compactMap { url -> BackupFile? in
            guard url.pathExtension == Self.fileExtension, url.lastPathComponent.hasPrefix(Self.prefix) else { return nil }
            let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            let kind: BackupFile.Kind = url.lastPathComponent.contains("-safety-") ? .safety : (url.lastPathComponent.contains("-manual-") ? .manual : .automatic)
            return BackupFile(url: url, date: Self.dateFromName(url.lastPathComponent) ?? values?.contentModificationDate ?? .distantPast,
                              kind: kind, size: values?.fileSize ?? 0)
        }
        .sorted { $0.date > $1.date }
    }

    // MARK: Creating

    /// Writes a backup. `kind` decides the retention bucket; rotation only ever deletes older files of the same kind.
    @discardableResult
    func createBackup(from context: ModelContext, kind: BackupFile.Kind = .automatic, now: Date = Date()) throws -> BackupFile {
        let data = try DataExportService.exportAll(from: context, defaults: defaults)
        return try write(data, kind: kind, now: now)
    }

    @discardableResult
    func write(_ data: Data, kind: BackupFile.Kind, now: Date = Date()) throws -> BackupFile {
        let manager = FileManager.default
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: "\(Self.prefix)-\(kind.rawValue)-\(Self.nameStamp(now)).\(Self.fileExtension)")
        try data.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen])
        // Read it back: a backup that cannot be decoded is worse than none.
        guard (try? BackupRestoreService.decode(data)) != nil else {
            try? manager.removeItem(at: url)
            throw BackupError.unreadable
        }
        rotate(kind: kind)
        return BackupFile(url: url, date: now, kind: kind, size: data.count)
    }

    func rotate(kind: BackupFile.Kind) {
        let keep = kind == .automatic ? BackupPreferences.keepCount(defaults) : (kind == .safety ? 5 : 20)
        let sameKind = files().filter { $0.kind == kind }
        for old in sameKind.dropFirst(keep) { try? FileManager.default.removeItem(at: old.url) }
    }

    // MARK: Scheduling & status

    /// Whether an automatic backup is due: enabled, there is data, and the newest copy is older than the interval.
    func isDue(hasData: Bool, now: Date = Date()) -> Bool {
        guard BackupPreferences.isEnabled(defaults), hasData else { return false }
        guard let newest = files().first(where: { $0.kind == .automatic }) else { return true }
        return Self.daysBetween(newest.date, now, calendar: calendar) >= BackupPreferences.intervalDays(defaults)
    }

    /// Makes a backup if one is due. Returns the new file, or nil when nothing was needed.
    @discardableResult
    func backupIfDue(from context: ModelContext, now: Date = Date()) throws -> BackupFile? {
        let hasData = ((try? context.fetchCount(FetchDescriptor<FinanceTransaction>())) ?? 0) > 0
            || ((try? context.fetchCount(FetchDescriptor<Loan>())) ?? 0) > 0
            || ((try? context.fetchCount(FetchDescriptor<InvestmentPosition>())) ?? 0) > 0
            || ((try? context.fetchCount(FetchDescriptor<SavingsGoal>())) ?? 0) > 0
            || ((try? context.fetchCount(FetchDescriptor<PlanningRecord>())) ?? 0) > 0
        guard isDue(hasData: hasData, now: now) else { return nil }
        return try createBackup(from: context, kind: .automatic, now: now)
    }

    /// Freshness of the newest copy of any kind, for the warning banner.
    func status(hasData: Bool, now: Date = Date()) -> BackupStatus {
        guard hasData else { return .notNeeded }
        guard let newest = files().first else { return .never }
        let days = Self.daysBetween(newest.date, now, calendar: calendar)
        return days >= BackupPreferences.warnAfterDays(defaults) ? .stale(newest.date, days: days) : .recent(newest.date)
    }

    // MARK: Helpers

    static func daysBetween(_ from: Date, _ to: Date, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
    }

    private static func nameStamp(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: date)
    }

    private static func dateFromName(_ name: String) -> Date? {
        guard let range = name.range(of: "\\d{8}-\\d{6}", options: .regularExpression) else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.date(from: String(name[range]))
    }
}

/// Remembers a user-chosen backup folder across launches (security-scoped bookmark, needed by the sandbox).
enum BackupFolderStore {
    static func save(_ url: URL, defaults: UserDefaults = .standard) throws {
        let bookmark = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        defaults.set(bookmark, forKey: BackupPreferences.folderBookmarkKey)
    }

    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: BackupPreferences.folderBookmarkKey)
    }

    /// The chosen folder (access already started — call `stop` when done) or the default one.
    static func resolve(defaults: UserDefaults = .standard) -> (url: URL, stop: () -> Void, isCustom: Bool) {
        guard let data = defaults.data(forKey: BackupPreferences.folderBookmarkKey) else { return (AutoBackupService.defaultFolder, {}, false) }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope, relativeTo: nil, bookmarkDataIsStale: &stale),
              url.startAccessingSecurityScopedResource() else {
            ErrorLog.shared.record(.warning, "backup", "The chosen backup folder is no longer accessible; using the default one.")
            return (AutoBackupService.defaultFolder, {}, false)
        }
        if stale { try? save(url, defaults: defaults) }
        return (url, { url.stopAccessingSecurityScopedResource() }, true)
    }
}
