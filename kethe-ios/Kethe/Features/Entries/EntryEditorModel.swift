import Foundation
import Observation

@Observable @MainActor
final class EntryEditorModel {
    var draft = EntryDraft()
    var accountName = ""
    var categoryName = ""
    private(set) var options: EntryOptions?
    private(set) var cachedAt: Date?
    private var session: UUID?
    private var lastCreate: EntryBody?
    private(set) var busy = false
    private(set) var error: String?
    private(set) var pending: EntryBody?
    private(set) var candidates: [Entry]?
    private(set) var count = 0

    private var baseline: EntryDraft?
    private var submitted = false
    private var lastNotice: String?
    var notice: String? { dirty ? nil : lastNotice }

    var dirty: Bool {
        guard let baseline else { return false }
        return draft != baseline || !accountName.isEmpty || !categoryName.isEmpty
    }

    var tree: CategoryTree<Category> {
        CategoryTree(options?.categories ?? [], kind: draft.kind)
    }

    func changeKind(_ kind: EntryKind) {
        guard draft.kind != kind else { return }
        lastNotice = nil
        draft.kind = kind
        draft.categoryId = tree.roots.first?.id ?? ""
        categoryName = ""
        if kind == .transfer { selectSource(draft.accountId) }
    }

    func selectSource(_ id: String) {
        draft.accountId = id
        if draft.kind == .transfer && (draft.targetAccountId == id || draft.targetAccountId.isEmpty) {
            draft.targetAccountId = options?.accounts.first { $0.id != id }?.id ?? ""
        }
    }

    private func reset() {
        draft = EntryDraft()
        draft.accountId = options?.accounts.first?.id ?? ""
        draft.categoryId = tree.roots.first?.id ?? ""
        baseline = draft
        accountName = ""
        categoryName = ""
        lastCreate = nil
    }

    var valid: Bool {
        guard cachedAt == nil || draft.kind != .transfer else { return false }
        guard let options, EntryBody(draft) != nil,
              options.accounts.contains(where: { $0.id == draft.accountId }) else { return false }
        if draft.kind == .transfer {
            return options.accounts.contains { $0.id == draft.targetAccountId }
        }
        return tree.node(draft.categoryId) != nil
    }

    func load(_ repo: Repository, ledger: Ledger, original: Entry?) async {
        guard !busy, options == nil else { return }
        busy = true
        defer { busy = false }
        do {
            guard !ledger.isArchived, original == nil || original?.ledgerId == ledger.id else {
                throw EntryError.readOnly
            }
            if let original { draft = try EntryDraft(original) }
            let origin = repo.session
            let key = repo.owner.map { $0 + ".options." + ledger.id }
            let result: EntryOptions
            do {
                result = try await repo.options(ledger)
                guard origin == repo.session else { return }
                if let key { try? repo.offline.write(result, key: key) }
            } catch let failure as URLError {
                guard original == nil, origin == repo.session, let key,
                      let cached = try repo.offline.read(EntryOptions.self, key: key) else { throw failure }
                result = cached.0
                cachedAt = cached.1
            }
            session = origin
            options = result
            if original == nil { reset() }
            else { baseline = draft }
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    func create(account: Bool, model: AppModel, ledger: Ledger) async {
        let value = (account ? accountName : categoryName).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !busy, model.selected == ledger, (1...(account ? 50 : 12)).contains(value.utf16.count) else { return }
        busy = true
        defer { busy = false }
        do {
            try await model.requireWritable(ledger)
            if account {
                let item = try await model.repository.createCash(value, ledger: ledger)
                options?.accounts.append(item)
                if draft.kind == .transfer && !draft.accountId.isEmpty { draft.targetAccountId = item.id }
                else { draft.accountId = item.id }
                await model.refreshBalances()
            } else {
                let item = try await model.repository.createCategory(value, kind: draft.kind, ledger: ledger)
                options?.categories.append(item)
                draft.categoryId = item.id
            }
            if account { accountName = "" } else { categoryName = "" }
            error = nil
        } catch { self.error = error.localizedDescription }
    }

    func save(model: AppModel, ledger: Ledger, original: Entry?, quick: Bool = false, more: Bool = false) async -> Bool {
        guard session == model.repository.session, !busy, !submitted, pending == nil, model.selected == ledger, valid,
              var body = EntryBody(draft) else { return false }
        busy = true
        error = nil
        defer { busy = false }
        lastNotice = nil
        func finish(_ message: String) -> Bool {
            if more && original == nil && !quick {
                reset()
                lastNotice = message
            } else {
                submitted = true
            }
            return true
        }
        let canQueue = original == nil && !quick && draft.kind != .transfer
        do {
            do {
                if !canQueue || cachedAt == nil {
                    try await model.requireWritable(ledger, keepSelection: quick)
                }
            } catch is URLError where canQueue {
                // The server will validate the original ledger under lock on replay.
            }
            guard session == model.repository.session, model.selected == ledger else { return false }
            if canQueue {
                let id = try model.outbox.enqueue(body, amount: draft.amount, ledger: ledger, repo: model.repository)
                await model.outbox.sync(model, only: id)
                let queued = model.outbox.items.first { $0.id == id }
                return finish(queued?.receipt != nil ? "已保存" : queued?.issue ?? "已保存在本机，待同步")
            }
            if quick {
                let accounts = try await model.repository.accounts()
                let ids = draft.kind == .transfer ? [draft.accountId, draft.targetAccountId] : [draft.accountId]
                guard model.screen == .home, model.selected == ledger,
                      model.privacy.active, !model.privacy.locked else { throw EntryError.readOnly }
                guard ids.allSatisfy({ id in
                    let name = options?.accounts.first { $0.id == id }?.name
                    return accounts.contains { $0.id == id && $0.isEnabled && $0.currency == "CNY" && $0.name == name }
                }) else {
                    error = "账户已变更或不可用，请重新打开记账表单。"
                    return false
                }
            }
        }
        catch {
            self.error = error.localizedDescription
            return false
        }
        do {
            if original == nil {
                // A manual retry after an ambiguous online response must use the same ID.
                body.clientRequestId = lastCreate?.clientRequestId
                if body != lastCreate { body.clientRequestId = UUID() }
                lastCreate = body
            }
            try await model.repository.save(body, original: original, ledger: ledger)
            await model.entriesChanged(in: ledger)
            return finish("已保存")
        } catch {
            if EntryError.needsCheck(error) {
                pending = body
                busy = false
                await check(model: model, ledger: ledger, original: original)
            } else {
                self.error = error.localizedDescription
            }
            return false
        }
    }

    func check(model: AppModel, ledger: Ledger, original: Entry?) async {
        guard !busy, let pending, model.selected == ledger else { return }
        busy = true
        defer { busy = false }
        do {
            if let original {
                let current = try await model.repository.entry(original.id, ledger: ledger)
                candidates = [current]
                count = 1
            } else {
                let result = try await model.repository.entries(EntryQuery(checking: pending), ledger: ledger)
                candidates = result.list
                count = result.total
            }
            error = nil
            await model.entriesChanged(in: ledger)
        } catch { self.error = error.localizedDescription }
    }

    func resumeEditing() {
        guard !busy, candidates != nil else { return }
        pending = nil
        candidates = nil
        error = nil
    }
}
