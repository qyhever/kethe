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
    enum Mode { case normal, rotate, expired, loginError, unavailable, transfer }
    let mode: Mode
    private var user = 1
    private var archivedB = false
    func archiveB() { archivedB = true }
    private(set) var writes = 0
    private(set) var requestIDs: [UUID] = []
    private var disconnected = false
    private var categoryDisabled = false
    func disableCategory() { categoryDisabled = true }

    func disconnect() { disconnected = true }
    func reconnect() { disconnected = false }
    private(set) var checks = 0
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
        if disconnected { throw URLError(.notConnectedToInternet) }
        let url = try #require(request.url)
        let auth = request.value(forHTTPHeaderField: "Authorization")
        let unauthorized = (Data(#"{"success":false,"data":null,"message":"令牌失效"}"#.utf8), 401)
        func success(_ json: String) -> (Data, Int) {
            (Data(#"{"success":true,"data":\#(json),"message":"成功"}"#.utf8), 200)
        }
        let model = request.value(forHTTPHeaderField: "X-Device-Model")
        if ["/api/auth/login", "/api/auth/passkeys/login", "/api/auth/refresh"].contains(url.path) {
            #if targetEnvironment(simulator)
            #expect(model == "Simulator")
            #else
            #expect(model?.hasPrefix("iPhone") == true || model?.hasPrefix("iPad") == true)
            #endif
        } else {
            #expect(model == nil)
        }
        switch url.path {
        case "/api/auth/passkeys/login":
            return success(#"{"accessToken":"new","refreshToken":"next"}"#)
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
        case "/api/exports/transactions.xlsx":
            return (Data(#"{"success":false,"message":"当前条件下暂无流水","data":null}"#.utf8), 200)
        case "/api/exports/transactions/preview":
            #expect(url.query?.contains("ledgerId=2") == true)
            #expect(request.httpMethod == "POST")
            return success(#"{"total":1}"#)
        case "/api/exports/transactions.csv":
            #expect(url.query?.contains("keyword=A%2BB") == true)
            #expect(url.query?.contains("ledgerId=2") == true)
            #expect(url.query?.contains("accountIds=4") == true)
            #expect(url.query?.contains("currentPage") == false)
            if url.query?.contains("template=2") == true {
                return (Data("\u{feff}记账日期,记账时间,流水类型,金额\r\n2024-02-01,,支出,35.20\r\n".utf8), 200)
            }
            return (Data("\u{feff}流水ID,类型,金额最小单位,币种,备注\r\n9,支出,3520,CNY,午餐\r\n".utf8), 200)
        case "/api/bills/yearly", "/api/reports/trend":
            #expect(url.query?.contains("ledgerId=2") == true)
            #expect(url.query?.contains("year=2024") == true)
            let months = (1...12).map { month in
                let key = String(format: "2024-%02d", month)
                return #"{"period":"\#(key)","income":"\#(month == 2 ? 10000 : 0)","expense":"\#(month == 2 ? 3520 : 0)"}"#
            }.joined(separator: ",")
            if url.path.hasSuffix("trend") {
                #expect(url.query?.contains("view=year") == true)
                #expect(url.query?.contains("accountId=4") == true)
                return success(#"{"view":"year","points":[\#(months)]}"#)
            }
            return success(#"{"year":"2024","income":"10000","expense":"3520","balance":"6480","months":[\#(months)]}"#)
        case "/api/reports/categories":
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
            #expect(items.contains(URLQueryItem(name: "ledgerId", value: "2")))
            #expect(items.contains(URLQueryItem(name: "startTime", value: "2023-12-31T16:00:00Z")))
            #expect(items.contains(URLQueryItem(name: "endTime", value: "2024-12-31T16:00:00Z")))
            #expect(items.contains(URLQueryItem(name: "accountId", value: "4")))
            #expect(items.contains(URLQueryItem(name: "transactionType", value: "1")))
            return success(#"{"total":"3520","list":[{"categoryId":"8","categoryName":"餐饮","amount":"3520"}]}"#)
        case "/api/reports/account-transactions":
            #expect(url.query?.contains("ledgerId=2") == true)
            #expect(url.query?.contains("month=2024-02") == true)
            #expect(url.query?.contains("view=month") == true)
            return success(#"{"list":[{"accountId":"4","accountName":"现金","iconKey":"cash","totalCount":3}]}"#)
        case "/api/ledgers":
            return success("""
                [{"id":"2","name":"B","isDefault":false,"isArchived":\(archivedB)},
                 {"id":"1","name":"A","isDefault":true,"isArchived":false},
                 {"id":"3","name":"C","isDefault":false,"isArchived":true}]
                """)
        case "/api/accounts":
            #expect(url.query == nil)
            return success(#"[{"id":"4","name":"现金","isEnabled":true,"currentBalance":"6480","currency":"CNY"}]"#)
        case "/api/categories":
            return success(#"[{"id":"8","name":"餐饮","categoryType":1,"isEnabled":true}]"#)
        case "/api/members", "/api/merchants", "/api/expense-projects":
            return success("[]")
        case "/api/transactions/9":
            #expect(url.query == "ledgerId=1")
            if request.httpMethod == "DELETE" {
                #expect(request.httpBody == nil)
                return success("null")
            }
            if request.httpMethod == "PATCH" {
                let body = try #require(request.httpBody)
                let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
                #expect(json["amount"] as? String == "3000")
                #expect(json["memberId"] as? String == "10")
            } else {
                #expect(request.httpMethod == "GET")
            }
            return success("""
                {"id":"9","ledgerId":"1","amount":"3000","transactionType":1,"memberId":"10",
                 "accountId":"4","accountName":"现金","categoryId":"8","timePrecision":2,
                 "transactionTime":"2026-12-23T16:00:00.000Z"}
                """)
        case "/api/transactions" where mode == .transfer, "/api/transactions/18":
            #expect(url.query == "ledgerId=1")
            if request.httpMethod == "DELETE" {
                #expect(url.path == "/api/transactions/18")
                #expect(request.httpBody == nil)
                writes += 1
                return success("null")
            }
            let creating = url.path == "/api/transactions"
            #expect(request.httpMethod == (creating ? "POST" : "PATCH"))
            let body = try #require(request.httpBody)
            let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
            #expect(json["accountId"] as? String == "4")
            #expect(json["targetAccountId"] as? String == "7")
            #expect(json["categoryId"] == nil)
            let cents = creating ? "5000" : "3200"
            #expect(json["amount"] as? String == cents)
            writes += 1
            return success("""
                {"id":"18","ledgerId":"1","amount":"\(cents)","transactionType":3,
                 "accountId":"4","accountName":"现金","targetAccountId":"7","targetAccountName":"银行卡",
                 "timePrecision":2,"transactionTime":"2026-12-24T02:00:00.000Z"}
                """)
        case "/api/transactions":
            #expect(request.httpMethod == "POST")
            #expect(url.query == "ledgerId=1")
            let data = try #require(request.httpBody)
            let body = try JSONDecoder().decode(EntryBody.self, from: data)
            requestIDs.append(try #require(body.clientRequestId))
            writes += 1
            if categoryDisabled {
                return (Data(#"{"success":false,"data":null,"message":"分类已停用"}"#.utf8), 200)
            }
            if writes == 1 { throw URLError(.timedOut) }
            return success("""
                {"id":"9","ledgerId":"1","amount":"3520","transactionType":1,
                 "accountId":"4","accountName":"现金","categoryId":"8","timePrecision":2,
                 "transactionTime":"2026-12-23T16:00:00.000Z"}
                """)
        case "/api/transactions/query":
            #expect(request.httpMethod == "POST")
            #expect(url.query == "ledgerId=1")
            checks += 1
            return success(#"{"list":[],"total":0,"currentPage":1,"pageSize":30}"#)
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

    private func repository(_ server: StubServer, offline: OfflineStore = OfflineStore(memoryOnly: true)) -> Repository {
        let api = API(baseURL: URL(string: "https://example.com/api")!, transport: server)
        return Repository(api: api, store: store, offline: offline)
    }

    @Test func passkeySessionSendsDeviceModelOnlyAtLogin() async throws {
        let repo = repository(StubServer(.normal))
        try await repo.authenticate("auth/passkeys/login", body: Data("{}".utf8))
        _ = try await repo.user()
    }

    @Test func exportPreviewAndTemporaryFile() async throws {
        let repo = repository(StubServer(.rotate))
        store.pair = Tokens(accessToken: "old", refreshToken: "original")
        _ = try repo.restore()
        let ledger = Ledger(id: "2", name: "A/B", isDefault: false, isArchived: false)
        let date = try #require(LedgerTime.parse("2024-02-28T16:00:00Z"))
        let filter = EntryFilter(range: EntryPeriod.month.interval(at: date), keyword: "A+B", accounts: ["4"])
        let query = filter.query(page: 1)
        #expect(try await repo.exportCount(query, ledger: ledger) == 1)
        await #expect(throws: APIError.server(200, "当前条件下暂无流水")) {
            _ = try await repo.downloadEntries(query, ledger: ledger, format: .xlsx)
        }
        let name = try ExportFormat.csv.filename(ledger: ledger, filter: filter)
        #expect(name == "Kethe_A_B_20240201_20240229.csv")
        var file: ExportFile? = try await repo.downloadEntries(query, ledger: ledger, format: .csv)
        let url = try #require(try file?.rename(name))
        #expect(FileManager.default.fileExists(atPath: url.path))
        file = nil
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func reportAndDownloadShareAuthenticationAndScope() async throws {
        let server = StubServer(.rotate)
        let repo = repository(server)
        store.pair = Tokens(accessToken: "old", refreshToken: "original")
        _ = try repo.restore()
        let ledger = Ledger(id: "2", name: "B", isDefault: false, isArchived: false)
        let date = try #require(LedgerTime.parse("2024-02-28T16:00:00Z"))
        let period = ReportPeriod(date, unit: .month)
        let query = EntryFilter(range: period.range, keyword: "A+B", accounts: ["4"]).query(page: 2)
        let csv = try await repo.exportEntries(query, ledger: ledger)
        #expect(String(decoding: csv.bytes, as: UTF8.self).contains("支出,3520,CNY,午餐"))
        #expect(await server.rotations == 1)
        let activity = try await repo.activity(period, ledger: ledger)
        #expect(activity.list.first?.totalCount == 3)
        #expect(activity.list.first?.iconKey == "cash")
        let year = ReportPeriod(date, unit: .year)
        let report = try await repo.report(ChartScope(period: year, kind: .expense, accountID: "4"), ledger: ledger)
        let annual = try await repo.annualBill(year, ledger: ledger)
        #expect(annual?.balance.input == "64.80")
        #expect(annual?.months[1].expense == report.points[1].expense)
        #expect(report.categories.list.first?.amount.input == "35.20")
    }

    @Test func cancelledLoginKeepsPasswordFallback() async {
        let model = AppModel(repository: repository(StubServer(.normal)), defaults: defaults)
        await model.restore()
        await model.signIn { throw CancellationError() }
        #expect(model.screen == .login)
        #expect(model.loginMessage == nil)
        #expect(!model.signingIn)
        await model.login(email: "first@example.com", password: "sample")
        #expect(model.screen == .home)
        defaults.removePersistentDomain(forName: suite)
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

    @Test func detailPatchAndDeleteUseOriginalLedger() async throws {
        let repo = repository(StubServer(.normal))
        store.pair = Tokens(accessToken: "old", refreshToken: "original")
        _ = try repo.restore()
        let ledger = Ledger(id: "1", name: "A", isDefault: true, isArchived: false)
        let item = try await repo.entry("9", ledger: ledger)
        let draft = try EntryDraft(item)
        let body = try #require(EntryBody(draft))
        try await repo.save(body, original: item, ledger: ledger)
        let other = Ledger(id: "2", name: "B", isDefault: false, isArchived: false)
        do {
            try await repo.delete(item, ledger: other)
            Issue.record("不应允许跨账本删除")
        } catch EntryError.readOnly {}
        try await repo.delete(item, ledger: ledger)
    }

    @Test func lostResponseReusesRequestAfterOfflineRestore() async throws {
        defer { defaults.removePersistentDomain(forName: suite) }
        let server = StubServer(.normal)
        let repo = repository(server)
        let model = AppModel(repository: repo, defaults: defaults)
        store.pair = Tokens(accessToken: "old", refreshToken: "original")
        await model.restore()
        let ledger = try #require(model.selected)
        let editor = EntryEditorModel()
        await editor.load(repo, ledger: ledger, original: nil)
        editor.draft.amount = "35.20"
        editor.draft.categoryId = "8"
        let saved = await editor.save(model: model, ledger: ledger, original: nil)
        #expect(saved)
        let first = try #require(model.outbox.items.first)
        #expect(first.receipt == nil)
        await server.disconnect()
        let restarted = repository(server, offline: repo.offline)
        let restored = AppModel(repository: restarted, defaults: defaults)
        await restored.restore()
        #expect(restored.selected == ledger)
        #expect(restored.cachedAt != nil)
        #expect(restored.outbox.items.first?.id == first.id)
        let offline = EntryEditorModel()
        await offline.load(restarted, ledger: ledger, original: nil)
        #expect(offline.cachedAt != nil)
        offline.draft.amount = "12"
        offline.draft.categoryId = "8"
        let queued = await offline.save(model: restored, ledger: ledger, original: nil)
        #expect(queued)
        #expect(restored.outbox.items.count == 2)
        await server.reconnect()
        await restored.outbox.sync(restored, only: first.id)
        let ids = await server.requestIDs
        #expect(ids == [first.id, first.id])
        #expect(restored.outbox.items.first?.receipt?.id == "9")
        restored.logout()
        #expect(restored.outbox.items.isEmpty)
        await restored.login(email: "second@example.com", password: "sample")
        #expect(restored.outbox.items.isEmpty)
        await restored.outbox.sync(restored)
        let writes = await server.writes
        #expect(writes == 2)
        let archived = try #require(restored.archived.first)
        await restored.select(archived)
        let readOnly = EntryEditorModel()
        await readOnly.load(restarted, ledger: archived, original: nil)
        #expect(readOnly.options == nil)
        #expect(readOnly.error != nil)
    }

    @Test func twoOfflineDraftsSurviveRestartAndValidationFailure() async throws {
        defer { defaults.removePersistentDomain(forName: suite) }
        let server = StubServer(.normal)
        let repo = repository(server)
        store.pair = Tokens(accessToken: "old", refreshToken: "original")
        let model = AppModel(repository: repo, defaults: defaults)
        await model.restore()
        let ledger = try #require(model.selected)
        await model.prepareOfflineOptions(for: ledger)
        await server.disconnect()
        for amount in ["12.30", "12.30"] {
            let editor = EntryEditorModel()
            await editor.load(repo, ledger: ledger, original: nil)
            editor.draft.amount = amount
            editor.draft.categoryId = "8"
            let saved = await editor.save(model: model, ledger: ledger, original: nil)
            #expect(saved)
        }
        let restarted = repository(server, offline: repo.offline)
        let restored = AppModel(repository: restarted, defaults: defaults)
        await restored.restore()
        let ids = restored.outbox.items.map(\.id)
        #expect(Set(ids).count == 2)
        await server.reconnect()
        await server.disableCategory()
        await restored.outbox.sync(restored)
        await restored.outbox.sync(restored)
        let sent = await server.requestIDs
        #expect(sent == ids)
        #expect(restored.outbox.items.map(\.issue) == ["分类已停用", "分类已停用"])
    }

    @Test func transferCreateUpdateDeleteUseOriginalLedger() async throws {
        let server = StubServer(.transfer)
        let repo = repository(server)
        store.pair = Tokens(accessToken: "old", refreshToken: "original")
        _ = try repo.restore()
        let ledger = Ledger(id: "1", name: "A", isDefault: true, isArchived: false)
        let entry = try JSONDecoder().decode(Entry.self, from: Data("""
            {"id":"18","ledgerId":"1","amount":"5000","transactionType":3,
             "accountId":"4","accountName":"现金","targetAccountId":"7","targetAccountName":"银行卡",
             "timePrecision":2,"transactionTime":"2026-12-24T02:00:00.000Z"}
            """.utf8))
        var draft = try EntryDraft(entry)
        let created = try #require(EntryBody(draft))
        try await repo.save(created, original: nil, ledger: ledger)
        draft.amount = "32"
        let changed = try #require(EntryBody(draft))
        try await repo.save(changed, original: entry, ledger: ledger)
        try await repo.delete(entry, ledger: ledger)
        let writes = await server.writes
        #expect(writes == 3)
    }

    @Test func remoteArchiveBlocksStaleFormAndRestoresDefault() async throws {
        defer { defaults.removePersistentDomain(forName: suite) }
        let server = StubServer(.normal)
        let repo = repository(server)
        let model = AppModel(repository: repo, defaults: defaults)
        store.pair = Tokens(accessToken: "old", refreshToken: "original")
        await model.restore()
        let other = try #require(model.ledgers.first { $0.id == "2" })
        await model.select(other)
        let editor = EntryEditorModel()
        await editor.load(repo, ledger: other, original: nil)
        editor.draft.amount = "50"
        editor.draft.categoryId = "8"
        #expect(editor.valid)
        await server.archiveB()
        let saved = await editor.save(model: model, ledger: other, original: nil)
        #expect(!saved)
        #expect(editor.pending == nil)
        #expect(model.selected?.isDefault == true)
        #expect(model.archived.contains { $0.id == other.id })
        let writes = await server.writes
        #expect(writes == 0)
        await model.select(other)
        #expect(model.selected?.id == "1")
        await model.applyLedger(other, created: false)
        #expect(model.ledgers.contains(other))
        #expect(model.selected?.id == "1")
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
