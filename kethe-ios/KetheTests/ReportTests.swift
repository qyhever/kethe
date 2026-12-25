import Foundation
import Testing
@testable import Kethe

struct ReportTests {
    @Test func selectablePeriods() throws {
        let now = try #require(LedgerTime.parse("2024-12-29T16:00:00Z"))
        let weeks = ReportPeriod.options(for: .week, now: now)
        #expect(weeks.first?.label == "2025-W01")
        #expect(weeks.last?.label == "2020-W01")
        #expect(weeks[1].title(relativeTo: weeks[0]) == "上周")
        #expect(weeks[2].caption(account: "现金", now: now) == "2024年第51周 · 现金")
        let months = ReportPeriod.options(for: .month, now: now)
        #expect(months.count == 60)
        #expect(months.last?.label == "2020-01")
        let years = ReportPeriod.options(for: .year, now: now)
        #expect(years.map(\.label) == ["2024", "2023", "2022", "2021", "2020"])
        var selection = ReportSelection()
        selection.period = months[1]
        selection.unit = .week
        selection.period = weeks[1]
        selection.unit = .month
        #expect(selection.period == months[1])
    }

    @Test func beijingLeapDayAndYear() throws {
        let date = try #require(LedgerTime.parse("2024-02-29T15:59:59Z"))
        let month = ReportPeriod(date, unit: .month)
        let leap = try #require(month.interval("2024-02-29"))
        #expect(leap.end.ISO8601Format() == "2024-02-29T16:00:00Z")
        #expect(month.interval("2024-03-01") == nil)
        #expect(month.buckets.count == 29)
        let year = ReportPeriod(date, unit: .year)
        #expect(year.interval("2024-02") == month.range)
        #expect(EntryQuery(range: year.range).canExport)
        #expect(!EntryQuery(range: DateInterval(start: year.range.start,
                                                end: year.range.end.addingTimeInterval(1))).canExport)
    }

    @Test func isoWeekAndCategoryScope() throws {
        let date = try #require(LedgerTime.parse("2024-12-29T16:00:00Z"))
        let period = ReportPeriod(date, unit: .week)
        #expect(period.label == "2025-W01")
        #expect(period.buckets.count == 7)
        #expect(period.buckets.first == "2024-12-30")
        #expect(period.buckets.last == "2025-01-05")
        #expect(period.caption(account: "现金", category: "工资", now: date) == "本周 · 现金 · 工资")
        let filter = ChartScope(period: period, kind: .income, accountID: "9").filter(category: "3")
        let query = filter.query(page: 1)
        #expect(query.startTime == "2024-12-29T16:00:00Z")
        #expect(query.endTime == "2025-01-05T16:00:00Z")
        #expect(query.transactionType == .income)
        #expect(query.accountIds == ["9"])
        #expect(query.categoryIds == ["3"])
    }

    @Test func transferCountsBothEnds() throws {
        let entry = try JSONDecoder().decode(Entry.self, from: Data("""
            {"id":"1","ledgerId":"2","accountId":"3","accountName":"现金","targetAccountId":"4",
             "transactionType":3,"amount":"100","transactionTime":"2026-03-01T12:00:00Z","timePrecision":2}
            """.utf8))
        var counts = ["3": 2]
        AccountActivity.count(entry, into: &counts)
        #expect(counts == ["3": 3, "4": 1])
    }

    @Test func annualTotalsMustReconcile() throws {
        let year = ReportPeriod(Date(), unit: .year)
        let months = year.buckets.map { #"{"period":"\#($0)","income":"10","expense":"11"}"# }
        func bill(_ balance: String) throws -> Bill {
            let json = """
                {"year":"\(year.label)","income":"120","expense":"132","balance":"\(balance)",
                 "months":[\(months.joined(separator: ","))]}
                """
            return try JSONDecoder().decode(Bill.self, from: Data(json.utf8))
        }
        let valid = try bill("-12")
        try valid.validate(year)
        #expect(valid.months.reduce(Decimal.zero) { $0 + $1.balance } == valid.balance.yuan)
        #expect(throws: APIError.invalidResponse) { try bill("-11").validate(year) }
    }

    #if DEBUG
    @MainActor @Test func pagedWeekAndTransferOnlyYear() async throws {
        let api = API(baseURL: URL(string: "https://fixture.example.org")!, transport: RecordingFixture())
        let repo = Repository(api: api, store: FixtureStore(), offline: OfflineStore(memoryOnly: true))
        _ = try repo.restore()
        let ledger = Ledger(id: "1", name: "测试账本", isDefault: true, isArchived: false)
        var draft = EntryDraft()
        draft.kind = .transfer
        draft.accountId = "1"
        draft.targetAccountId = "2"
        draft.amount = "5"
        let year = ReportPeriod(draft.date, unit: .year)
        let week = ReportPeriod(draft.date, unit: .week)
        let empty = try await repo.annualBill(year, ledger: ledger)
        #expect(empty == nil)
        let transfer = try #require(EntryBody(draft))
        try await repo.save(transfer, original: nil, ledger: ledger)
        let bill = try await repo.annualBill(year, ledger: ledger)
        #expect(bill?.balance.yuan == 0)
        #expect(bill?.income.yuan == 0 && bill?.expense.yuan == 0)

        draft.kind = .expense
        draft.categoryId = "3"
        draft.amount = "0.01"
        let expense = try #require(EntryBody(draft))
        for _ in 0..<30 { try await repo.save(expense, original: nil, ledger: ledger) }
        let activity = try await repo.activity(week, ledger: ledger)
        #expect(activity.list.map(\.totalCount) == [31, 1])
        let scope = ChartScope(period: week, kind: .expense, accountID: "1")
        let chart = try await repo.report(scope, ledger: ledger)
        #expect(chart.categories.total.input == "0.30")
        #expect(chart.categories.list.first?.categoryId == "2")
        let page = try await repo.entries(scope.filter(category: "2").query(page: 1), ledger: ledger)
        #expect(page.total == 30)
    }
    #endif

    @Test func exportUsesAllFiltersWithoutPagination() throws {
        let period = ReportPeriod(Date(), unit: .month)
        var filter = EntryFilter(range: period.range, keyword: " 午餐 ", minimum: "0.01", maximum: "35.20",
                                 kind: .expense, accounts: ["1"], categories: ["2"])
        filter.members = ["3"]
        filter.merchants = ["4"]
        filter.projects = ["5"]
        #expect(filter.valid)
        let query = filter.query(page: 3)
        let params = Dictionary(uniqueKeysWithValues: query.exportParameters.map { ($0.name, $0.value ?? "") })
        #expect(params == [
            "startTime": period.range.start.ISO8601Format(), "endTime": period.range.end.ISO8601Format(),
            "keyword": "午餐", "minAmount": "1", "maxAmount": "3520", "transactionType": "1",
            "accountIds": "1", "categoryIds": "2", "memberIds": "3", "merchantIds": "4",
            "expenseProjectIds": "5"
        ])
        filter.minimum = "35.21"
        #expect(!filter.valid)
        filter.minimum = "0.001"
        #expect(!filter.valid)
    }

    @Test func downloadRejectsNonCSV() {
        for text in ["<html>错误</html>", "{}", "\u{feff}流水ID,类型,金额最小单位,币种,"] {
            #expect(throws: APIError.invalidResponse) { try CSVDownload(bytes: Data(text.utf8)) }
        }
    }

    @Test func webAuthnUsesUnpaddedBase64URL() throws {
        let bytes = Data([251, 255])
        #expect(Passkeys.encode(bytes) == "-_8")
        #expect(try Passkeys.decode("-_8") == bytes)
        #expect(throws: APIError.invalidResponse) { try Passkeys.decode("!!") }
        let body = try Passkeys.payload(challenge: "example", id: bytes, response: ["userHandle": bytes])
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        let credential = try #require(json["credential"] as? [String: Any])
        #expect(credential["rawId"] as? String == "-_8")
        #expect((credential["response"] as? [String: String])?["userHandle"] == "-_8")
    }
}
