import Foundation
import SwiftData

enum OfflineError: LocalizedError {
    case unavailable
    var errorDescription: String? { "本地存储不可用，流水未保存。请检查设备剩余空间。" }
}

@Model
final class OfflineRecord {
    @Attribute(.unique) var key: String
    var data: Data
    var updated: Date

    init(key: String, data: Data) {
        self.key = key
        self.data = data
        updated = Date()
    }
}

struct LocalEntry: Codable, Identifiable {
    let id: UUID
    let ledger: Ledger
    let body: EntryBody
    let amount: String
    var issue: String?
    var receipt: Entry?
}

@MainActor
final class OfflineStore {
    private let container: ModelContainer?

    init(memoryOnly: Bool) {
        container = try? ModelContainer(for: OfflineRecord.self,
                                       configurations: ModelConfiguration(isStoredInMemoryOnly: memoryOnly))
    }

    private func record(_ key: String) throws -> OfflineRecord? {
        guard let container else { throw OfflineError.unavailable }
        let query = FetchDescriptor<OfflineRecord>(predicate: #Predicate { $0.key == key })
        return try container.mainContext.fetch(query).first
    }

    func read<T: Decodable>(_ type: T.Type, key: String) throws -> (T, Date)? {
        guard let item = try record(key) else { return nil }
        return (try JSONDecoder().decode(type, from: item.data), item.updated)
    }

    func write<T: Encodable>(_ value: T, key: String) throws {
        guard let context = container?.mainContext else { throw OfflineError.unavailable }
        let data = try JSONEncoder().encode(value)
        if let item = try record(key) {
            item.data = data
            item.updated = Date()
        } else {
            context.insert(OfflineRecord(key: key, data: data))
        }
        do { try context.save() }
        catch { context.rollback(); throw error }
    }
}
