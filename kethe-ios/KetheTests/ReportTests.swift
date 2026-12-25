import Foundation
import Testing
@testable import Kethe

struct ReportTests {
    @Test func beijingLeapDayAndYear() throws {
        let date = try #require(LedgerTime.parse("2024-02-29T15:59:59Z"))
        let month = ReportPeriod(date, yearly: false)
        let leap = try #require(month.interval("2024-02-29"))
        #expect(leap.end.ISO8601Format() == "2024-02-29T16:00:00Z")
        #expect(month.interval("2024-03-01") == nil)
        #expect(month.shifted(1).label == "2024-03")
        let year = ReportPeriod(date, yearly: true)
        #expect(year.interval("2024-02") == month.range)
        #expect(EntryQuery(range: year.range).canExport)
        #expect(!EntryQuery(range: DateInterval(start: year.range.start,
                                                end: year.range.end.addingTimeInterval(1))).canExport)
    }

    @Test func exportUsesAllFiltersWithoutPagination() throws {
        let period = ReportPeriod(Date(), yearly: false)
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
