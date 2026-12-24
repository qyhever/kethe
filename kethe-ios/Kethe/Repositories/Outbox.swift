import Foundation
import Observation

@MainActor @Observable
final class Outbox {
    private(set) var items: [LocalEntry] = []
    private(set) var warning: String?
    private var key: String?
    private var sending = Set<UUID>()

    func close() {
        key = nil
        items = []
        warning = nil
        sending.removeAll()
    }

    func open(_ repo: Repository) {
        guard let owner = repo.owner else { close(); return }
        let scope = owner + ".outbox"
        guard key != scope else { return }
        close()
        do {
            items = try repo.offline.read([LocalEntry].self, key: scope)?.0 ?? []
            key = scope
        } catch { warning = "无法读取本地流水，请检查设备存储后刷新。" }
    }

    private func commit(_ next: [LocalEntry], _ repo: Repository) throws {
        guard let owner = repo.owner, let key, key == owner + ".outbox" else { throw OfflineError.unavailable }
        try repo.offline.write(next, key: key)
        items = next
        warning = nil
    }

    func enqueue(_ body: EntryBody, amount: String, ledger: Ledger, repo: Repository) throws -> UUID {
        guard body.transactionType != .transfer, !ledger.isArchived else { throw EntryError.readOnly }
        var request = body
        let id = UUID()
        request.clientRequestId = id
        let item = LocalEntry(id: id, ledger: ledger, body: request, amount: amount)
        try commit(items + [item], repo)
        return id
    }

    func sync(_ model: AppModel, only: UUID? = nil) async {
        let repo = model.repository
        let session = repo.session
        var changed = Set<String>()
        for item in items {
            guard let owner = repo.owner, key == owner + ".outbox",
                  repo.session == session, model.screen == .home, !Task.isCancelled,
                  !model.privacy.locked else { return }
            guard item.receipt == nil, only.map({ $0 == item.id }) ?? (item.issue == nil),
                  items.contains(where: { $0.id == item.id && $0.receipt == nil }),
                  sending.insert(item.id).inserted else { continue }
            defer { sending.remove(item.id) }
            var result = item
            do {
                result.receipt = try await repo.save(item.body, original: nil, ledger: item.ledger)
                result.issue = nil
                changed.insert(item.ledger.id)
            // The API wraps validation failures in HTTP 200 with success=false.
            } catch APIError.server(let status, let message) where [200, 400, 403, 404, 409, 422].contains(status) {
                result.issue = message.isEmpty ? "请检查原账本、账户和分类。" : message
            } catch { continue }
            guard repo.session == session, let index = items.firstIndex(where: { $0.id == item.id }) else { return }
            var next = items
            next[index] = result
            // Keep only the latest receipt per ledger. Unconfirmed drafts never expire.
            if result.receipt != nil {
                next.removeAll { $0.ledger.id == item.ledger.id && $0.receipt != nil && $0.id != item.id }
            }
            do { try commit(next, repo) }
            catch { warning = "同步状态保存失败，将使用原请求编号重试。" }
        }
        if repo.session == session, let current = model.selected, changed.contains(current.id) {
            await model.entriesChanged(in: current)
        }
    }
}
