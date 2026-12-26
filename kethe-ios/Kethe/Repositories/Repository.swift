import Foundation

@MainActor
final class Repository {
    let api: API
    private let store: any TokenStore
    private var tokens: Tokens?
    let offline: OfflineStore
    var owner: String? { tokens?.offlineOwner }

    func bind(_ key: String) throws {
        guard var pair = tokens else { throw APIError.expired }
        guard pair.offlineOwner != key else { return }
        pair.offlineOwner = key
        try store.save(pair)
        tokens = pair
    }
    private var refreshTask: Task<Void, Error>?
    private var revision = 0
    private(set) var session = UUID()
    var onExpired: ((String) -> Void)?

    init(api: API, store: any TokenStore, offline: OfflineStore = OfflineStore(memoryOnly: false)) {
        self.offline = offline
        self.api = api
        self.store = store
    }

    func restore() throws -> Bool {
        tokens = try store.load()
        return tokens != nil
    }

    func login(email: String, password: String) async throws {
        let body = LoginBody(email: email, password: password)
        try await authenticate("auth/login", body: JSONEncoder().encode(body))
    }

    func authenticate(_ path: String, body: Data) async throws {
        let origin = session
        let pair: Tokens = try await api.request(path, body: body, deviceModel: DeviceInfo.modelIdentifier)
        guard session == origin else { throw CancellationError() }
        let fresh = Tokens(accessToken: pair.accessToken, refreshToken: pair.refreshToken)
        try store.save(fresh)
        session = UUID()
        tokens = fresh
    }

    func logout() throws {
        let old = tokens
        clearSession()
        if let old {
            Task { [api] in
                _ = try? await api.request("auth/logout", token: old.accessToken,
                                           body: Data("{}".utf8), as: EmptyResponse.self)
            }
        }
        try store.remove()
    }

    private func clearSession() {
        session = UUID()
        refreshTask?.cancel()
        refreshTask = nil
        tokens = nil
    }

    private func expire() {
        clearSession()
        do {
            try store.remove()
            onExpired?(APIError.expired.localizedDescription)
        } catch {
            onExpired?(error.localizedDescription)
        }
    }

    func user() async throws -> CurrentUser { try await authorized("user/me") }
    func ledgers() async throws -> [Ledger] { try await authorized("ledgers") }
    func overview(ledgerID: String) async throws -> Overview {
        try await authorized("dashboard/overview", ledgerID: ledgerID)
    }

    func authorized<T: Decodable & Sendable>(
        _ path: String, ledgerID: String? = nil, body: Data? = nil, method: String? = nil,
        query: [URLQueryItem] = [], contentType: String = "application/json"
    ) async throws -> T {
        guard let pair = tokens else { throw APIError.expired }
        let origin = session
        let sentRevision = revision
        let value: T
        do {
            value = try await api.request(path, token: pair.accessToken, ledgerID: ledgerID,
                                          body: body, method: method, query: query, contentType: contentType)
        } catch APIError.server(401, _) {
            guard origin == session else { throw CancellationError() }
            // A delayed 401 from the previous access token can reuse the rotated pair.
            if sentRevision == revision { try await refresh(pair, origin: origin) }
            guard origin == session, let latest = tokens else { throw CancellationError() }
            let retryRevision = revision
            do {
                value = try await api.request(path, token: latest.accessToken, ledgerID: ledgerID,
                                              body: body, method: method, query: query, contentType: contentType)
            } catch APIError.server(401, _) {
                if origin == session && retryRevision == revision { expire() }
                throw APIError.expired
            }
        }
        guard origin == session else { throw CancellationError() }
        return value
    }

    private func refresh(_ old: Tokens, origin: UUID) async throws {
        if let refreshTask { return try await refreshTask.value }
        // Commit rotated credentials once, independently of any one caller's cancellation.
        let task = Task {
            defer { if session == origin { refreshTask = nil } }
            do {
                let body = RefreshBody(refreshToken: old.refreshToken)
                var next: Tokens = try await api.request(
                    "auth/refresh", body: JSONEncoder().encode(body), deviceModel: DeviceInfo.modelIdentifier
                )
                guard session == origin else { throw CancellationError() }
                next.offlineOwner = owner
                try store.save(next)
                tokens = next
                revision += 1
            } catch let APIError.server(code, _) where code == 401 || code == 403 {
                if session == origin { expire() }
                throw APIError.expired
            }
        }
        refreshTask = task
        try await task.value
    }
}
