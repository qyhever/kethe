import Foundation
import Testing
@testable import Kethe

struct ManagementTests {
    @Test func transferRoundTripAndAccountValidation() throws {
        let data = Data("""
            {"id":"9","ledgerId":"1","accountId":"4","accountName":"现金","targetAccountId":"7",
             "targetAccountName":"银行卡","transactionType":3,"amount":"5000","timePrecision":2,
             "transactionTime":"2026-12-24T03:00:00.000Z"}
            """.utf8)
        let item = try JSONDecoder().decode(Entry.self, from: data)
        var draft = try EntryDraft(item)
        #expect(item.accounts == "现金 → 银行卡")
        #expect(draft.amount == "50.00")
        #expect(draft.targetAccountId == "7")
        draft.categoryId = "2"
        draft.memberId = "3"
        draft.merchantId = "12"
        draft.expenseProjectId = "5"
        let body = try #require(EntryBody(draft))
        let bytes = try JSONEncoder().encode(body)
        let json = try #require(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        #expect(json["transactionType"] as? Int == 3)
        #expect(json["accountId"] as? String == "4")
        #expect(json["targetAccountId"] as? String == "7")
        #expect(json["amount"] as? String == "5000")
        #expect(json["categoryId"] == nil)
        for key in ["memberId", "merchantId", "expenseProjectId"] {
            #expect(json[key] is NSNull)
        }
        draft.targetAccountId = draft.accountId
        #expect(EntryBody(draft) == nil)
        draft.targetAccountId = ""
        #expect(EntryBody(draft) == nil)
        draft.targetAccountId = "7"
        draft.kind = .expense
        let expense = try #require(EntryBody(draft))
        #expect(expense.targetAccountId == nil)
    }

    @Test func directoryQueriesUseOnlyOneFilterAndAllDates() throws {
        let fields: [DirectoryKind: String] = [
            .category: "categoryIds", .member: "memberIds", .merchant: "merchantIds",
            .account: "accountIds", .project: "expenseProjectIds"
        ]
        let ledger = Ledger(id: "1", name: "A", isDefault: true, isArchived: false)
        for (kind, field) in fields {
            let query = EntryQuery(link: EntryLink(kind: kind, id: "99", name: "测试"), page: 2)
            let data = try JSONEncoder().encode(query)
            let json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
            #expect(Set(json.keys) == Set([field, "currentPage", "pageSize"]))
            #expect(json[field] as? [String] == ["99"])
            #expect(kind.scope(ledger) == (kind == .account ? nil : "1"))
        }
    }

    @Test func protectedAccountOmitsLockedFieldsAndProjectCannotBeDeleted() throws {
        let data = Data("""
            {"id":"4","name":"银行卡","accountType":20,"accountSubType":301,
             "accountNature":1,"initialBalance":"1300","hasTransactions":true}
            """.utf8)
        let item = try JSONDecoder().decode(DirectoryItem.self, from: data)
        #expect(item.deletionHint(.account) != nil)
        #expect(item.deletionHint(.project) != nil)
        let option = AccountOptions.Kind(value: 20, label: "银行卡", defaultNature: 1,
            supportsInstitution: true, supportsCreditLimit: false,
            subTypes: [.init(value: 301, label: "储蓄卡", supportsLast4: true)])
        var draft = DirectoryDraft(item)
        draft.enabled = false
        let body = try draft.body(.account, icons: [], option: option)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["isEnabled"] as? Bool == false)
        for field in ["accountType", "accountNature", "initialBalance", "currency"] {
            #expect(json[field] == nil)
        }
    }

    @Test func liabilityUsesNegativeCents() throws {
        let option = AccountOptions.Kind(value: 10, label: "信用账户", defaultNature: 2,
            supportsInstitution: true, supportsCreditLimit: true,
            subTypes: [.init(value: 201, label: "信用卡", supportsLast4: true)])
        var draft = DirectoryDraft()
        draft.name = "信用卡"
        draft.accountType = 10
        draft.subtype = 201
        draft.balance = "50.15"
        draft.limit = "500"
        let body = try draft.body(.account, icons: [], option: option)
        let json = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["initialBalance"] as? String == "-5015")
        #expect(json["creditLimit"] as? String == "50000")
        #expect(Money.nonnegativeCents("0.00") == "0")
        #expect(Money.nonnegativeCents("-0.01") == nil)
    }
}
