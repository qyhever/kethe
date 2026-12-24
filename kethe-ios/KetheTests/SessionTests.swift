import Foundation
import Testing
@testable import Kethe

@MainActor
private final class MemoryStore: TokenStore {
    var pair: Tokens?
    func load() -> Tokens? { pair }
    func save(_ tokens: Tokens) { pair = tokens }
    func remove() { pair = nil }
}

private actor StubServer: Transport {
    enum Mode { case normal, rotate, expired, loginError, unavailable }
    let mode: Mode
    private var user = 1
    private(set) var rotations = 0
    private(set) var requested: [String] = []
    private var pause: CheckedContinuation<Void, Never>?
    private var shouldPause = false
    private let started = AsyncStream<Void>.makeStream()

    init(_ mode: Mode) { self.mode = mode }

    func delayNextOverview() -> AsyncStream<Void> {
        shouldPause = true
        return started.stream
    }

    func resume() {
        pause?.resume()
        pause = nil
    }

    func finishWaiting() {
        started.continuation.finish()
    }

    func send(_ request: URLRequest) async throws -> (Data, Int) {
        let url = try #require(request.url)
        let auth = request.value(forHTTPHeaderField: "Authorization")
        let unauthorized = (Data(#"{"success":false,"data":null,"message":"令牌失效"}"#.utf8), 401)
        func success(_ json: String) -> (Data, Int) {
            (Data(#"{"success":true,"data":\#(json),"message":"成功"}"#.utf8), 200)
        }
        switch url.path {
        case "/api/auth/login":
            #expect(request.httpMethod == "POST")
            let body = try JSONDecoder().decode([String: String].self, from: request.httpBody ?? Data())
            #expect(body["password"] == "sample")
            if mode == .loginError {
                return (Data(#"{"success":false,"data":null,"message":"邮箱或密码错误"}"#.utf8), 200)
            }
            user = body["email"] == "second@example.com" ? 2 : 1
            return success(#"{"accessToken":"new","refreshToken":"next"}"#)
        case "/api/auth/logout":
            return success("null")
        case "/api/auth/refresh":
            rotations += 1
            #expect(auth == nil)
            if mode == .expired { return unauthorized }
            if mode == .unavailable { throw URLError(.notConnectedToInternet) }
            return success(#"{"accessToken":"new","refreshToken":"next"}"#)
        default:
            if auth == "Bearer old" && mode != .normal { return unauthorized }
            #expect(auth == "Bearer new" || auth == "Bearer old")
        }
        switch url.path {
        case "/api/user/me":
            return success(#"{"id":\#(user),"nickname":"测试"}"#)
        case "/api/ledgers":
            return success("""
                [{"id":"2","name":"B","isDefault":false,"isArchived":false},
                 {"id":"1","name":"A","isDefault":true,"isArchived":false},
                 {"id":"3","name":"C","isDefault":false,"isArchived":true}]
                """)
        case "/api/dashboard/overview":
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            let id = try #require(query?.first(where: { $0.name == "ledgerId" })?.value)
            requested.append(id)
            if shouldPause {
                shouldPause = false
                await withCheckedContinuation { continuation in
                    pause = continuation
                    started.continuation.yield(())
                    started.continuation.finish()
                }
            }
            let summary = id == "1"
                ? #"{"income":"10000","expense":"3520","balance":"6480"}"#
                : #"{"income":"0","expense":"510","balance":"-510"}"#
            return success(#"{"month":\#(summary),"today":\#(summary),"week":\#(summary),"recent":{"list":[]}}"#)
        default:
            throw URLError(.badURL)
        }
    }
}

@MainActor
struct SessionTests {
    private let store = MemoryStore()
    private let suite = "KetheTests." + UUID().uuidString
    private var defaults: UserDefaults { UserDefaults(suiteName: suite)! }

    private func repository(_ server: StubServer) -> Repository {
        let api = API(baseURL: URL(string: "https://example.com/api")!, transport: server)
        return Repository(api: api, store: store)
    }

    @Test func concurrentUnauthorizedResponsesRotateOnce() async throws {
        let server = StubServer(.rotate)
        let repo = repository(server)
        store.pair = Tokens(accessToken: "old", refreshToken: "original")
        _ = try repo.restore()
        async let first = repo.user()
        async let second = repo.ledgers()
        let (user, ledgers) = try await (first, second)
        #expect(user.id == 1)
        #expect(ledgers.count == 3)
        let count = await server.rotations
        #expect(count == 1)
        #expect(store.pair?.refreshToken == "next")
    }

    @Test func failedLoginDisplaysBusinessError() async {
        let model = AppModel(repository: repository(StubServer(.loginError)), defaults: defaults)
        await model.restore()
        await model.login(email: "first@example.com", password: "sample")
        #expect(model.screen == .login)
        #expect(model.loginMessage == "邮箱或密码错误")
        #expect(store.pair == nil)
    }

    @Test func expiryClearsSessionButNetworkFailurePreservesIt() async {
        for mode in [StubServer.Mode.expired, .unavailable] {
            store.pair = Tokens(accessToken: "old", refreshToken: "original")
            let model = AppModel(repository: repository(StubServer(mode)), defaults: defaults)
            await model.restore()
            if mode == .expired {
                #expect(model.screen == .login)
                #expect(store.pair == nil)
            } else {
                guard case .failed = model.screen else {
                    Issue.record("Expected retry screen")
                    return
                }
                #expect(store.pair != nil)
            }
        }
    }

    @Test func delayedOverviewCannotReplaceNewSelection() async throws {
        defer { defaults.removePersistentDomain(forName: suite) }
        let server = StubServer(.normal)
        let model = AppModel(repository: repository(server), defaults: defaults)
        store.pair = Tokens(accessToken: "old", refreshToken: "original")
        let started = await server.delayNextOverview()
        let loading = Task {
            await model.restore()
            await server.finishWaiting()
        }
        for await _ in started { break }
        #expect(model.selected?.id == "1")
        #expect(model.ledgers.count == 2)
        if let second = model.ledgers.first { await model.select(second) }
        await server.resume()
        await loading.value
        let ids = await server.requested
        #expect(ids == ["1", "2"])
        #expect(model.selected?.id == "2")
        guard case .ready(let data) = model.dashboard else {
            Issue.record("Missing overview")
            return
        }
        #expect(data.month.balance.yuan == Decimal(-510) / 100)
    }

    @Test func restoreSelectionAndSwitchUserDuringRequest() async throws {
        defer { defaults.removePersistentDomain(forName: suite) }
        let server = StubServer(.normal)
        let first = AppModel(repository: repository(server), defaults: defaults)
        await first.restore()
        await first.login(email: "first@example.com", password: "sample")
        let second = try #require(first.ledgers.first)
        await first.select(second)

        let model = AppModel(repository: repository(server), defaults: defaults)
        await model.restore()
        #expect(model.selected?.id == "2")
        let started = await server.delayNextOverview()
        let loading = Task {
            await model.select(second)
            await server.finishWaiting()
        }
        for await _ in started { break }
        model.logout()
        #expect(model.ledgers.isEmpty)
        #expect(model.selected == nil)
        #expect(store.pair == nil)
        await model.login(email: "second@example.com", password: "sample")
        await server.resume()
        await loading.value
        #expect(model.selected?.id == "1")
        guard case .ready(let data) = model.dashboard else {
            Issue.record("Missing overview")
            return
        }
        #expect(data.month.balance.yuan == Decimal(6480) / 100)
    }

    @Test func centsRemainExact() throws {
        let decoder = JSONDecoder()
        let amount = try decoder.decode(Money.self, from: Data(#""9007199254740993""#.utf8))
        #expect(amount.yuan * 100 == Decimal(9_007_199_254_740_993))
        #expect(throws: DecodingError.self) {
            try decoder.decode(Money.self, from: Data(#""35.20""#.utf8))
        }
    }
}
