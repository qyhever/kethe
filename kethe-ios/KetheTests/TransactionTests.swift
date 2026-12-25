import Foundation
import Testing
@testable import Kethe

struct TransactionTests {
    @Test func accountSelectionTitleIncludesAvailableLastFourDigits() throws {
        func title(_ suffix: String?) throws -> String {
            var data: [String: Any] = ["id": "4", "name": "银行卡", "currency": "CNY",
                                       "currentBalance": "0", "isEnabled": true]
            data["accountNumberLast4"] = suffix
            let json = try JSONSerialization.data(withJSONObject: data)
            return try JSONDecoder().decode(Account.self, from: json).selectionTitle
        }

        #expect(try title("0012") == "银行卡（0012）")
        #expect(try title(nil) == "银行卡")
        #expect(try title(" ") == "银行卡")
    }

    @Test func rowShowsCategoryTimeAndDetails() throws {
        let data = Data("""
        {"id":"9","ledgerId":"7","accountId":"4","accountName":"现金","transactionType":1,
         "amount":"3520","transactionTime":"2026-12-31T16:05:00Z","timePrecision":2,
         "parentCategoryName":"餐饮","categoryName":"晚餐","memberName":"小明",
         "merchantName":"小店","remark":"  牛肉饭  ","iconColor":"#FF7A1A","svgContent":"<svg/>"}
        """.utf8)
        let entry = try JSONDecoder().decode(Entry.self, from: data)
        #expect(entry.rowTitle == "餐饮 · 晚餐")
        #expect(entry.rowSubject == "00:05 · 现金")
        #expect(entry.rowDetails == "小明 · 小店 · 牛肉饭")
        #expect(entry.iconColor == "#FF7A1A")
        #expect(entry.svgContent == "<svg/>")
    }

    @Test func dateOnlyTransferOmitsTimeAndEmptyDetails() throws {
        let data = Data("""
        {"id":"9","ledgerId":"7","accountId":"4","accountName":"现金","transactionType":3,
         "targetAccountName":"银行卡","amount":"3520","transactionTime":"2026-12-31T16:00:00Z",
         "timePrecision":1,"remark":"  "}
        """.utf8)
        let entry = try JSONDecoder().decode(Entry.self, from: data)
        #expect(entry.rowTitle == "转账")
        #expect(entry.rowSubject == "现金 → 银行卡")
        #expect(entry.rowDetails.isEmpty)
    }

    @Test func centsAndPrecision() throws {
        #expect(Money.cents("100.00") == "10000")
        #expect(Money.cents("35.2") == "3520")
        #expect(Money.cents("0.01") == "1")
        #expect(Money.cents("90071992547409.93") == "9007199254740993")
        for input in ["", "-1", "0", "0.00", "1.", "1.005", "1e3", "1,23", " 5"] {
            #expect(Money.cents(input) == nil)
        }
        let decoder = JSONDecoder()
        let income = try decoder.decode(Money.self, from: Data(#""10000""#.utf8))
        let expense = try decoder.decode(Money.self, from: Data(#""3520""#.utf8))
        #expect(income.yuan - expense.yuan == Decimal(6480) / 100)
        #expect(expense.input == "35.20")
    }

    @Test func monthUsesExclusiveShanghaiBoundary() throws {
        let last = try #require(LedgerTime.parse("2024-02-29T15:59:59.999Z"))
        let first = try #require(LedgerTime.parse("2024-02-29T16:00:00Z"))
        let feb = EntryQuery(month: last, page: 2)
        let march = EntryQuery(month: first, page: 1)
        #expect(feb.currentPage == 2)
        #expect(feb.startTime == "2024-01-31T16:00:00Z")
        #expect(feb.endTime == march.startTime)
        #expect(march.startTime == "2024-02-29T16:00:00Z")
    }

    @Test func editingKeepsLinksAndEncodesExplicitRemoval() throws {
        let data = Data("""
        {"id":"9","ledgerId":"7","accountId":"4","accountName":"现金","categoryId":"1",
         "transactionType":1,"amount":"3520","transactionTime":"2026-12-31T16:00:00.000Z",
         "timePrecision":2,"memberId":"3","merchantId":"5","expenseProjectId":"6","remark":"晚餐"}
        """.utf8)
        let entry = try JSONDecoder().decode(Entry.self, from: data)
        var draft = try EntryDraft(entry)
        draft.amount = "30.00"
        let edited = try #require(EntryBody(draft))
        #expect(edited.amount == "3000")
        #expect(edited.memberId == "3")
        #expect(edited.merchantId == "5")
        #expect(edited.expenseProjectId == "6")
        #expect(edited.transactionTime == entry.transactionTime)
        #expect(edited.remark == "晚餐")
        draft.memberId = nil
        draft.kind = .income
        draft.categoryId = "8"
        draft.dateOnly = true
        let changed = try #require(EntryBody(draft))
        #expect(changed.transactionTime == "2027-01-01T04:00:00.000Z")
        let bytes = try JSONEncoder().encode(changed)
        let json = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        for key in ["merchantId", "memberId", "expenseProjectId"] {
            #expect(json[key] is NSNull)
        }
        #expect(json["amount"] as? String == "3000")
        #expect(json["currency"] as? String == "CNY")
        let check = EntryQuery(checking: changed)
        #expect(check.startTime == "2027-01-01T04:00:00Z")
        #expect(check.endTime == "2027-01-01T04:01:00Z")
        #expect(check.minAmount == check.maxAmount)
    }
}
