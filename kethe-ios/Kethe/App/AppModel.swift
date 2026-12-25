import Foundation
import Observation
import WidgetKit

@MainActor @Observable
final class AppModel {
    enum Screen: Equatable { case starting, login, home, failed(String), removalFailed }
    enum Dashboard: Equatable { case loading, empty, ready(Overview), failed(String) }

    private(set) var screen = Screen.starting
    private(set) var dashboard = Dashboard.loading {
        didSet { publishWidget() }
    }
    var showAmounts = false {
        didSet {
            if let preferenceKey { defaults.set(showAmounts, forKey: preferenceKey + ".widget") }
            publishWidget()
        }
    }

    private func publishWidget() {
        if cachedAt == nil, showAmounts, !privacy.enabled, screen == .home, case .ready(let overview) = dashboard {
            WidgetSummary.current = WidgetSummary(date: Date(), income: "¥" + overview.month.income.input,
                                                  expense: "¥" + overview.month.expense.input)
        } else {
            guard WidgetSummary.current != nil else { return }
            WidgetSummary.current = nil
        }
        WidgetCenter.shared.reloadTimelines(ofKind: "KetheOverview")
    }
    private(set) var ledgers: [Ledger] = []
    private(set) var selected: Ledger?
    private(set) var signingIn = false
    private(set) var loginMessage: String?

    let privacy = Privacy()
    let repository: Repository
    let outbox = Outbox()
    private(set) var cachedAt: Date?

    private func restoreOffline() -> Bool {
        guard let key = repository.owner,
              let (all, updated) = try? repository.offline.read([Ledger].self, key: key + ".ledgers"),
              !all.isEmpty else { return false }
        preferenceKey = key
        ledgers = all.filter { !$0.isArchived }
        archived = all.filter(\.isArchived)
        selected = all.first { $0.id == defaults.string(forKey: key) } ?? ledgers.first ?? archived.first
        outbox.open(repository)
        screen = .home
        balances = []
        balanceError = nil
        cachedAt = updated
        if let selected { showCache(key, selected) }
        return true
    }

    private func showCache(_ key: String, _ ledger: Ledger) {
        if let (summary, updated) = try? repository.offline.read(Overview.self, key: key + ".overview." + ledger.id) {
            cachedAt = updated
            dashboard = .ready(summary)
        } else {
            dashboard = .failed("无法连接服务，暂无该账本概览缓存。")
        }
    }
    private(set) var archived: [Ledger] = []
    private(set) var changes = UUID()
    private(set) var balances: [Account] = []
    private(set) var balanceError: String?

    func refreshCachedOverview() async {
        guard cachedAt != nil, let ledger = selected, let key = preferenceKey else { return }
        let origin = requestID
        guard let summary = try? await repository.overview(ledgerID: ledger.id),
              origin == requestID, !Task.isCancelled,
              summary.recent.list.allSatisfy({ $0.ledgerId == ledger.id }) else { return }
        cachedAt = nil
        try? repository.offline.write(summary, key: key + ".overview." + ledger.id)
        dashboard = .ready(summary)
        await refreshBalances()
        await prepareOfflineOptions(for: ledger)
    }

    func prepareOfflineOptions(for ledger: Ledger, force: Bool = false) async {
        guard !ledger.isArchived, let key = preferenceKey, selected == ledger else { return }
        let session = repository.session
        let cacheKey = key + ".options." + ledger.id
        if !force, let (_, updated) = try? repository.offline.read(EntryOptions.self, key: cacheKey),
           updated.timeIntervalSinceNow > -3600 { return }
        guard let options = try? await repository.options(ledger),
              session == repository.session, key == preferenceKey, !Task.isCancelled else { return }
        try? repository.offline.write(options, key: cacheKey)
    }

    func entriesChanged(in ledger: Ledger) async {
        guard selected == ledger else { return }
        changes = UUID()
        await select(ledger)
    }

    func refreshBalances() async {
        let id = requestID
        do {
            let accounts = try await repository.accounts()
            guard id == requestID else { return }
            balances = accounts.filter { $0.isEnabled && $0.currency == "CNY" }
            balanceError = nil
        } catch {
            guard id == requestID else { return }
            balances = []
            balanceError = error.localizedDescription
        }
    }

    private let defaults: UserDefaults
    private var preferenceKey: String?
    private var requestID = UUID()

    init(repository: Repository, defaults: UserDefaults = .standard) {
        self.repository = repository
        self.defaults = defaults
        repository.onExpired = { [weak self] message in
            self?.reset(message: message)
        }
    }

    func restore() async {
        screen = .starting
        do {
            guard try repository.restore() else { reset(); return }
            await reload()
        } catch {
            screen = .failed(error.localizedDescription)
        }
    }

    func login(email: String, password: String) async {
        await signIn { try await repository.login(email: email, password: password) }
    }

    func signIn(_ authenticate: () async throws -> Void) async {
        guard !signingIn, screen == .login else { return }
        signingIn = true
        loginMessage = nil
        do {
            try await authenticate()
        } catch {
            signingIn = false
            loginMessage = error is CancellationError ? nil : error.localizedDescription
            return
        }
        signingIn = false
        screen = .starting
        await reload()
    }

    func logout(message: String? = nil) {
        reset(message: message)
        do { try repository.logout() }
        catch { screen = .removalFailed }
    }

    private func reset(message: String? = nil) {
        requestID = UUID()
        QuickEntryRequest.shared.pending = false
        showAmounts = false
        outbox.close()
        cachedAt = nil
        preferenceKey = nil
        selected = nil
        ledgers = []
        archived = []
        balances = []
        balanceError = nil
        dashboard = .loading
        loginMessage = message
        screen = .login
    }

    func reload() async {
        let id = UUID()
        requestID = id
        dashboard = .loading
        do {
            let user = try await repository.user()
            guard requestID == id else { return }
            let all = try await repository.ledgers()
            let available = all.filter { !$0.isArchived }
            guard requestID == id else { return }
            let key = "\(repository.api.baseURL.absoluteString).ledger.\(user.id)"
            try repository.bind(key)
            preferenceKey = key
            outbox.open(repository)
            try? repository.offline.write(all, key: key + ".ledgers")
            showAmounts = !privacy.enabled && defaults.bool(forKey: key + ".widget")
            ledgers = available
            archived = all.filter(\.isArchived)
            screen = .home
            let saved = defaults.string(forKey: key)
            let candidates = selected?.isArchived == true ? all : available
            guard let ledger = candidates.first(where: { $0.id == selected?.id })
                    ?? available.first(where: { $0.id == saved })
                    ?? available.first(where: \.isDefault) ?? available.first ?? archived.first else {
                selected = nil
                dashboard = .empty
                return
            }
            await select(ledger)
        } catch {
            guard requestID == id else { return }
            if error is URLError, restoreOffline() { return }
            if screen == .home { dashboard = .failed(error.localizedDescription) }
            else { screen = .failed(error.localizedDescription) }
        }
    }

    // A form may have stayed open while another client archived its ledger.
    // The server still checks the ledger under lock when it commits the write.
    func requireWritable(_ ledger: Ledger, keepSelection: Bool = false) async throws {
        guard selected == ledger, !ledger.isArchived else { throw EntryError.readOnly }
        let all = try await repository.ledgers()
        guard selected == ledger, let current = all.first(where: { $0.id == ledger.id }) else {
            throw EntryError.readOnly
        }
        if keepSelection && current.name != ledger.name { throw EntryError.ledgerChanged }
        if current.isArchived {
            if !keepSelection { await applyLedger(current, created: false) }
            throw EntryError.readOnly
        }
    }

    func applyLedger(_ updated: Ledger, created: Bool) async {
        var all = ledgers + archived
        if let index = all.firstIndex(where: { $0.id == updated.id }) { all[index] = updated }
        else { all.append(updated) }
        ledgers = all.filter { !$0.isArchived }
        archived = all.filter(\.isArchived)
        if let key = preferenceKey { try? repository.offline.write(all, key: key + ".ledgers") }
        let target = created ? updated : (selected?.id == updated.id ? updated : selected)
        if let target, target.isArchived && target.id == updated.id {
            if let fallback = ledgers.first(where: \.isDefault) ?? ledgers.first {
                await select(fallback)
            } else { await reload() }
        } else if let target {
            await select(target)
        } else { await reload() }
    }

    func select(_ ledger: Ledger) async {
        guard let key = preferenceKey, (ledgers + archived).contains(ledger) else { return }
        let id = UUID()
        requestID = id
        selected = ledger
        cachedAt = nil
        if !ledger.isArchived { defaults.set(ledger.id, forKey: key) }
        balances = []
        balanceError = nil
        dashboard = .loading
        async let balancesRefresh: Void = refreshBalances()
        do {
            let summary = try await repository.overview(ledgerID: ledger.id)
            guard requestID == id else { return }
            guard summary.recent.list.allSatisfy({ $0.ledgerId == ledger.id }) else {
                throw APIError.invalidResponse
            }
            try? repository.offline.write(summary, key: key + ".overview." + ledger.id)
            dashboard = .ready(summary)
        } catch {
            guard requestID == id else { return }
            if error is URLError { showCache(key, ledger) }
            else { dashboard = .failed(error.localizedDescription) }
        }
        await balancesRefresh
    }
}
