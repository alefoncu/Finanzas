import Foundation
import SwiftData
import CryptoKit

enum SchemaRegistry {
    static let models: [any PersistentModel.Type] = [
        FinanceTransaction.self,
        Budget.self,
        Loan.self,
        LoanPayment.self,
        InvestmentPosition.self,
        InvestmentTransaction.self,
        PriceEntry.self,
        MerchantCategoryRule.self,
        RecurringPayment.self,
        SavingsGoal.self,
        GoalContribution.self,
        PlanningRecord.self
    ]

    static var schema: Schema { Schema(models) }

    /// SwiftData's default location, which the installed app has always used. Never change it: the data lives here.
    static var defaultStoreURL: URL { URL.applicationSupportDirectory.appending(path: "default.store") }

    /// Local-only store. Switching `cloudKitDatabase` later enables sync; every model already
    /// has default values and no unique constraints, as CloudKit requires.
    ///
    /// New models and new properties with a default value are migrated automatically (lightweight migration), so no
    /// versioned-schema plan is declared: an undeclared plan would refuse stores written by earlier builds.
    static func makeContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let configuration: ModelConfiguration
        if let url {
            configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        } else {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    /// Identity of the data layout: changes whenever a model or one of its properties is added, removed or renamed.
    static func layoutFingerprint(of schema: Schema = SchemaRegistry.schema) -> String {
        let description = schema.entities
            .map { entity in entity.name + ":" + entity.properties.map(\.name).sorted().joined(separator: ",") }
            .sorted().joined(separator: ";")
        return SHA256.hash(data: Data(description.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// Copies the store aside before the app opens it with a changed data layout, so a failed migration can be undone.
enum StoreSnapshot {
    static let fingerprintKey = "storeLayoutFingerprint"

    static var defaultDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "Finanzas", directoryHint: .isDirectory).appending(path: "StoreSnapshots", directoryHint: .isDirectory)
    }

    /// Returns the snapshot folder when one was taken. Call before opening the container.
    @discardableResult
    static func takeIfLayoutChanged(
        storeURL: URL = SchemaRegistry.defaultStoreURL,
        directory: URL = defaultDirectory,
        fingerprint: String = SchemaRegistry.layoutFingerprint(),
        keep: Int = 3,
        defaults: UserDefaults = .standard,
        now: Date = Date()
    ) -> URL? {
        let manager = FileManager.default
        guard manager.fileExists(atPath: storeURL.path) else { return nil }
        guard defaults.string(forKey: fingerprintKey) != fingerprint else { return nil }

        let stamp = ISO8601DateFormatter().string(from: now).replacingOccurrences(of: ":", with: "")
        let target = directory.appending(path: "store-\(stamp)", directoryHint: .isDirectory)
        do {
            try manager.createDirectory(at: target, withIntermediateDirectories: true)
            for suffix in ["", "-wal", "-shm"] {
                let source = URL(fileURLWithPath: storeURL.path + suffix)
                guard manager.fileExists(atPath: source.path) else { continue }
                try manager.copyItem(at: source, to: target.appending(path: source.lastPathComponent))
            }
            prune(directory: directory, keep: keep)
            return target
        } catch {
            ErrorLog.shared.record(.warning, "store", "Could not snapshot the store before a layout change.", error: error)
            try? manager.removeItem(at: target)
            return nil
        }
    }

    /// Call once the container opened fine with this layout.
    static func markOpened(fingerprint: String = SchemaRegistry.layoutFingerprint(), defaults: UserDefaults = .standard) {
        defaults.set(fingerprint, forKey: fingerprintKey)
    }

    private static func prune(directory: URL, keep: Int) {
        let manager = FileManager.default
        guard let folders = try? manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter({ $0.lastPathComponent.hasPrefix("store-") }).sorted(by: { $0.lastPathComponent > $1.lastPathComponent }) else { return }
        for old in folders.dropFirst(keep) { try? manager.removeItem(at: old) }
    }
}
