import Foundation
import Testing
@testable import Kethe

struct EntryFilterTests {
    @Test func presetsAndOpenBounds() throws {
        let now = try #require(LedgerTime.parse("2027-01-03T16:01:00Z"))
        var filter = EntryFilter()
        filter.select(.seven, at: now)
        #expect(filter.dates == "2026-12-29 – 2027-01-04")
        #expect(filter.query(page: 1).startTime == "2026-12-28T16:00:00Z")
        #expect(filter.query(page: 1).endTime == "2027-01-04T16:00:00Z")
        filter.select(.lastWeek, at: now)
        #expect(filter.dates == "2026-12-28 – 2027-01-03")
        filter.select(.lastQuarter, at: now)
        #expect(filter.dates == "2026-10-01 – 2026-12-31")
        filter.select(.custom)
        filter.start = filter.end
        #expect(!filter.valid)
        filter.start = nil
        #expect(filter.valid && filter.query(page: 1).startTime == nil)
        #expect(!filter.query(page: 1).canExport)
        filter.select(.all)
        #expect(filter.query(page: 1).endTime == nil)
    }

    @Test func lunchAndPartialSelection() throws {
        let data = Data("""
        {"id":"2","name":"餐饮","categoryType":1,"isEnabled":true,"children":[
          {"id":"3","name":"午餐","categoryType":1,"isEnabled":true},
          {"id":"4","name":"早餐","categoryType":1,"isEnabled":true}]}
        """.utf8)
        let root = try JSONDecoder().decode(Kethe.Category.self, from: data)
        let children = try #require(root.children)
        var applied = EntryFilter(minimum: "20", kind: .expense, accounts: ["9", "1"])
        applied.toggle(root, child: children[0])
        let query = applied.query(page: 1)
        #expect(query.categoryIds == ["3"] && query.minAmount == "2000")
        #expect(query.accountIds == ["1", "9"])
        #expect(query.exportParameters.filter { $0.name == "accountIds" }.compactMap(\.value) == ["1", "9"])
        var draft = applied
        draft.toggle(root, child: children[1])
        #expect(draft.query(page: 1).categoryIds == ["2", "3", "4"])
        draft.toggle(root, child: children[1])
        #expect(draft == applied)
        draft.toggle(root)
        draft.toggle(root)
        #expect(draft.query(page: 1).categoryIds == nil)
        draft = EntryFilter()
        #expect(applied.query(page: 1) == query)
        #expect(draft.query(page: 1).accountIds == nil)
    }

    @Test func restrictionsAndAmounts() {
        var filter = EntryFilter(minimum: "0", maximum: "0.00", categories: ["1"])
        filter.members = ["2"]
        filter.merchants = ["3"]
        filter.projects = ["4"]
        #expect(filter.valid && filter.query(page: 1).maxAmount == "0")
        filter.minimum = "0.01"
        #expect(!filter.valid)
        filter.changeKind(.income, using: [])
        #expect(filter.categories.isEmpty && filter.merchants.isEmpty && filter.projects.isEmpty)
        filter.categories = ["5"]
        filter.changeKind(.transfer, using: nil)
        #expect(filter.categories.isEmpty && filter.members == ["2"])
    }

    @Test func summaryIsIndependentOfPageRows() throws {
        let data = Data("""
        {"list":[],"total":30,"currentPage":2,"pageSize":30,
         "summaries":[{"year":"2026","balance":"6750","months":[
           {"month":"2026-12","income":"0","expense":"3250","balance":"-3250"},
           {"month":"2026-01","income":"10000","expense":"0","balance":"10000"}]}]}
        """.utf8)
        let page = try JSONDecoder().decode(EntryPage.self, from: data)
        #expect(page.summaries?.first?.year == "2026")
        #expect(page.summaries?.first?.balance.input == "67.50")
        #expect(page.summaries?.first?.months.first?.balance.input == "-32.50")
    }
}
