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
        if showAmounts, !privacy.enabled, screen == .home, case .ready(let overview) = dashboard {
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
    private(set) var archived: [Ledger] = []
    private(set) var changes = UUID()
    private(set) var balances: [Account] = []
    private(set) var balanceError: String?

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

    func logout() {
        reset()
        do { try repository.logout() }
        catch { screen = .removalFailed }
    }

    private func reset(message: String? = nil) {
        requestID = UUID()
        QuickEntryRequest.shared.pending = false
        showAmounts = false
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
            preferenceKey = key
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
            dashboard = .ready(summary)
        } catch {
            guard requestID == id else { return }
            dashboard = .failed(error.localizedDescription)
        }
        await balancesRefresh
    }
}
