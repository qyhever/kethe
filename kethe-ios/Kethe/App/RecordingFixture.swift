#if DEBUG
import Foundation

@MainActor
final class FixtureStore: TokenStore {
    func load() -> Tokens? { Tokens(accessToken: "fixture", refreshToken: "fixture") }
    func save(_ tokens: Tokens) {}
    func remove() {}
}

// One in-memory expense for the UI test. Unknown requests never reach the network.
actor RecordingFixture: Transport {
    private var entry: [String: Any]?
    private var homeSample: [String: Any] {
        let start = LedgerTime.calendar.startOfDay(for: Date())
        func row(_ id: String, _ icon: String, _ name: String, _ account: String, _ note: String,
                 _ cents: String, _ minutes: Int) -> [String: Any] {
            ["id": id, "ledgerId": "1", "accountId": "1", "accountName": account,
             "transactionType": 1, "amount": cents, "categoryName": name, "iconKey": icon,
             "timePrecision": 2, "remark": note,
             "transactionTime": start.addingTimeInterval(Double(minutes * 60)).ISO8601Format()]
        }
        let rows = [
            row("9", "lunch", "午餐", "微信钱包", "午餐 · 牛肉饭", "3250", 750),
            row("8", "train", "公交地铁", "支付宝", "地铁", "600", 525),
            row("7", "drinks", "咖啡饮品", "微信钱包", "燕麦拿铁", "1800", 492)
        ]
        let month: [String: Any] = ["income": "1360000", "expense": "416850", "balance": "943150",
                                   "trends": ["expense": ["direction": "down", "percentage": 15.8] as [String: Any]]]
        return ["month": month, "today": ["income": "0", "expense": "5650", "balance": "-5650"],
                "week": ["income": "80000", "expense": "59050", "balance": "20950"],
                "recent": ["list": rows]]
    }

    func send(_ request: URLRequest) async throws -> (Data, Int) {
        let archived = request.url?.query?.contains("ledgerId=2") == true
        let visible = archived ? nil : entry
        let amount = visible?["amount"] as? String ?? "0"
        let summary = ["income": "0", "expense": amount, "balance": amount == "0" ? "0" : "-" + amount]
        let result: Any
        switch request.url?.path {
        case "/user/me": result = ["id": 1]
        case "/ledgers":
            result = [["id": "1", "name": "测试账本", "isDefault": true, "isArchived": false],
                      ["id": "2", "name": "历史账本", "isDefault": false, "isArchived": true]]
        case "/accounts":
            result = [["id": "1", "name": "现金", "currency": "CNY", "isEnabled": true,
                       "currentBalance": summary["balance"]!]]
        case "/categories":
            result = [["id": "2", "name": "测试餐饮", "categoryType": 1, "isEnabled": true]]
        case "/members", "/merchants", "/expense-projects": result = [String]()
        case "/dashboard/overview" where !archived && ProcessInfo.processInfo.arguments.contains("-HomeSample"):
            result = homeSample
        case "/dashboard/overview":
            result = ["month": summary, "week": summary, "today": summary,
                      "recent": ["list": [visible].compactMap { $0 }]] as [String: Any]
        case "/transactions/query":
            let rows = [visible].compactMap { $0 }
            result = ["list": rows, "total": rows.count, "currentPage": 1, "pageSize": 30] as [String: Any]
        case "/reports/account-transactions", "/reports/categories":
            result = ["list": [String]()]
        case "/bills/monthly", "/bills/yearly":
            let query = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems
            var bill: [String: Any] = summary
            for item in query ?? [] where item.name == "month" || item.name == "year" {
                bill[item.name] = item.value
            }
            bill["categories"] = ["income": ["list": [String]()], "expense": ["list": [String]()]]
            bill["dailyTrend"] = [String]()
            bill["months"] = [String]()
            result = bill
        case "/transactions", "/transactions/9":
            if request.httpMethod == "DELETE" {
                entry = nil
                result = NSNull()
            } else if let data = request.httpBody,
                      var body = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                body["id"] = "9"
                body["ledgerId"] = "1"
                body["accountName"] = "现金"
                body["categoryName"] = "测试餐饮"
                entry = body
                result = body
            } else if let entry { result = entry }
            else { throw APIError.invalidResponse }
        default: throw APIError.invalidResponse
        }
        let bytes = try JSONSerialization.data(withJSONObject: ["success": true, "message": "", "data": result])
        return (bytes, 200)
    }
}
#endif
