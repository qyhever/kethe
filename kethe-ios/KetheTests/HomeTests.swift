import Foundation
import Testing
@testable import Kethe

struct HomeTests {
    @Test func periodsUseShanghaiAndMondayEvenAcrossYears() throws {
        let date = try #require(LedgerTime.parse("2024-12-29T16:00:00Z"))
        let today = EntryQuery(range: HomePeriod.today.range(at: date))
        let week = EntryQuery(range: HomePeriod.week.range(at: date))
        #expect(today.startTime == "2024-12-29T16:00:00Z")
        #expect(today.endTime == "2024-12-30T16:00:00Z")
        #expect(week.startTime == today.startTime)
        #expect(week.endTime == "2025-01-05T16:00:00Z")
    }

    @Test func comparisonAndMissingPeriods() throws {
        let json = """
        {"month":{"income":"0","expense":"416850","balance":"-416850",
          "trends":{"expense":{"direction":"down","percentage":15.8}}},
         "recent":{"list":[]}}
        """
        let overview = try JSONDecoder().decode(Overview.self, from: Data(json.utf8))
        #expect(overview.today == nil)
        #expect(overview.week == nil)
        #expect(overview.month.trends?.expense?.label == "↓ 15.8%")
        #expect(overview.month.expense.yuan.homeAmount == "4,168.50")
        let unknown = Summary.Trends.Change(direction: nil, percentage: nil)
        #expect(unknown.label == "—")
        #expect(Summary.Trends.Change(direction: "flat", percentage: 0).label == "→ 0.0%")
        let restored = try JSONDecoder().decode(Overview.self, from: JSONEncoder().encode(overview))
        #expect(overview == restored)
    }

    @Test func recentUsesThreeLocalDaysAndExcludesTransfersFromTotals() throws {
        func entry(_ id: Int, _ type: Int, _ time: String) throws -> Entry {
            let json = """
            {"id":"\(id)","ledgerId":"1","accountId":"1","accountName":"现金",
             "amount":"3250","transactionType":\(type),"transactionTime":"\(time)","timePrecision":2}
            """
            return try JSONDecoder().decode(Entry.self, from: Data(json.utf8))
        }
        let rows = try [
            entry(1, 1, "2026-12-25T00:00:00Z"), entry(2, 3, "2026-12-24T17:00:00Z"),
            entry(3, 2, "2026-12-24T16:00:00Z"), entry(4, 1, "2026-12-24T15:59:59Z"),
            entry(5, 1, "2026-12-23T12:00:00Z"), entry(6, 1, "2026-12-22T12:00:00Z")
        ]
        let days = RecentDay.groups(rows)
        #expect(days.map { $0.items.map(\.id) } == [["1", "2", "3"], ["4"], ["5"]])
        let first = try #require(days.first)
        #expect(first.total(.expense) == Decimal(3250) / 100)
        #expect(first.total(.income) == Decimal(3250) / 100)
    }
}
