import Foundation
import Observation

@MainActor @Observable
final class AppModel {
    enum Screen: Equatable { case starting, login, home, failed(String), removalFailed }
    enum Dashboard: Equatable { case loading, empty, ready(Overview), failed(String) }

    private(set) var screen = Screen.starting
    private(set) var dashboard = Dashboard.loading
    private(set) var ledgers: [Ledger] = []
    private(set) var selected: Ledger?
    private(set) var signingIn = false
    private(set) var loginMessage: String?

    private let repository: Repository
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
        guard !signingIn, screen == .login else { return }
        signingIn = true
        loginMessage = nil
        do {
            try await repository.login(email: email, password: password)
        } catch {
            signingIn = false
            loginMessage = error.localizedDescription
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
        preferenceKey = nil
        selected = nil
        ledgers = []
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
            let available = try await repository.ledgers().filter { !$0.isArchived }
            guard requestID == id else { return }
            let key = "\(repository.api.baseURL.absoluteString).ledger.\(user.id)"
            preferenceKey = key
            ledgers = available
            screen = .home
            let saved = defaults.string(forKey: key)
            guard let ledger = available.first(where: { $0.id == saved })
                    ?? available.first(where: \.isDefault) ?? available.first else {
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

    func select(_ ledger: Ledger) async {
        guard let key = preferenceKey, ledgers.contains(ledger) else { return }
        let id = UUID()
        requestID = id
        selected = ledger
        defaults.set(ledger.id, forKey: key)
        dashboard = .loading
        do {
            let summary = try await repository.overview(ledgerID: ledger.id)
            guard requestID == id else { return }
            dashboard = .ready(summary)
        } catch {
            guard requestID == id else { return }
            dashboard = .failed(error.localizedDescription)
        }
    }
}
