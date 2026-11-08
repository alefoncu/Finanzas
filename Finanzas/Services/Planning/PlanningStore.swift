import Foundation
import SwiftData

enum PlanningStore {
    private struct Envelope<T: Codable>: Codable { var version = 1; var value: T }

    static func decode<T: PlanningDocument>(_ record: PlanningRecord, as type: T.Type = T.self) throws -> T {
        guard record.kind == T.kind else { throw PlanningError.invalid }
        let envelope = try JSONDecoder().decode(Envelope<T>.self, from: record.payload)
        guard envelope.version == 1 else { throw PlanningError.invalid }
        try envelope.value.validate()
        return envelope.value
    }

    static func values<T: PlanningDocument>(_ records: [PlanningRecord], as type: T.Type) throws -> [T] {
        try records.filter { $0.kind == T.kind }.map { try decode($0, as: type) }
    }

    static func value<T: PlanningDocument>(_ records: [PlanningRecord], key: String = "main", as type: T.Type) throws -> T? {
        guard let record = records.first(where: { $0.kind == T.kind && $0.key == key }) else { return nil }
        return try decode(record, as: type)
    }

    @discardableResult
    static func save<T: PlanningDocument>(_ value: T, key: String = "main", in context: ModelContext) throws -> PlanningRecord {
        try saveBatch([(key, value)], in: context)[0]
    }

    /// Validate a multi-payer edit completely and commit it once, so a source cannot be half-renamed.
    @discardableResult
    static func saveBatch<T: PlanningDocument>(_ values: [(String, T)], in context: ModelContext) throws -> [PlanningRecord] {
        guard Set(values.map { $0.0 }).count == values.count else { throw PlanningError.invalid }
        let records = try context.fetch(FetchDescriptor<PlanningRecord>())
        let prepared = try values.map { key, value in
            try value.validate()
            let candidate = PlanningRecord(kind: T.kind, key: key, payload: try JSONEncoder().encode(Envelope(value: value)))
            try validate(candidate)
            if let existing = records.first(where: { $0.kind == T.kind && $0.key == key }) { try validate(existing) }
            return candidate
        }
        var old: [(PlanningRecord, Data, Date)] = []
        var inserted: [PlanningRecord] = []
        var saved: [PlanningRecord] = []
        for candidate in prepared {
            if let record = records.first(where: { $0.kind == T.kind && $0.key == candidate.key }) {
                old.append((record, record.payload, record.updatedAt))
                record.payload = candidate.payload; record.updatedAt = candidate.updatedAt
                saved.append(record)
            } else { context.insert(candidate); inserted.append(candidate); saved.append(candidate) }
        }
        do { try context.save() }
        catch {
            for (record, payload, date) in old { record.payload = payload; record.updatedAt = date }
            for record in inserted { context.delete(record) }
            throw error
        }
        return saved
    }

    static func validate(_ record: PlanningRecord) throws {
        guard !record.key.isEmpty else { throw PlanningError.invalid }
        switch record.kind {
        case SpendingAction.kind:
            guard try decode(record, as: SpendingAction.self).id == record.key else { throw PlanningError.invalid }
        case IncomeSourceRule.kind:
            guard try decode(record, as: IncomeSourceRule.self).merchantKey == record.key else { throw PlanningError.invalid }
        case SavingsPlan.kind:
            guard record.key == "main" else { throw PlanningError.invalid }; _ = try decode(record, as: SavingsPlan.self)
        case DebtPlanSettings.kind:
            guard record.key == "main" else { throw PlanningError.invalid }; _ = try decode(record, as: DebtPlanSettings.self)
        case SalaryPreparation.kind:
            guard record.key == "main" else { throw PlanningError.invalid }; _ = try decode(record, as: SalaryPreparation.self)
        case SideProject.kind:
            guard try decode(record, as: SideProject.self).id.uuidString == record.key else { throw PlanningError.invalid }
        case FinancialIndependencePlan.kind:
            guard record.key == "main" else { throw PlanningError.invalid }; _ = try decode(record, as: FinancialIndependencePlan.self)
        default: throw PlanningError.invalid
        }
    }
}
