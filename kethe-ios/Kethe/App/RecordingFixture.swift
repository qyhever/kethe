#if DEBUG
import Foundation

@MainActor
final class FixtureStore: TokenStore {
    func load() -> Tokens? { Tokens(accessToken: "fixture", refreshToken: "fixture") }
    func save(_ tokens: Tokens) {}
    func remove() {}
}

// In-memory ledger for recording tests. Unknown requests never reach the network.
actor RecordingFixture: Transport {
    private var entries: [[String: Any]] = []
    private var nextID = 9
    private let names = ["1": "现金", "2": "银行卡"]
    private let categories = ["2": "测试餐饮", "3": "午餐", "4": "工资", "5": "交通", "6": "地铁"]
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
        let visible = archived ? [] : entries
        var income = 0
        var expense = 0
        var balances = [String: Int]()
        for row in visible {
            let amount = Int(row["amount"] as? String ?? "") ?? 0
            let kind = row["transactionType"] as? Int
            if kind == 1 { expense += amount }
            if kind == 2 { income += amount }
            if let id = row["accountId"] as? String { balances[id, default: 0] += kind == 2 ? amount : -amount }
            if let id = row["targetAccountId"] as? String { balances[id, default: 0] += amount }
        }
        let summary = ["income": String(income), "expense": String(expense), "balance": String(income - expense)]
        let result: Any
        switch request.url?.path {
        case "/user/me": result = ["id": 1]
        case "/ledgers":
            result = [["id": "1", "name": "测试账本", "isDefault": true, "isArchived": false],
                      ["id": "2", "name": "历史账本", "isDefault": false, "isArchived": true]]
        case "/accounts":
            result = ["1", "2"].map { id -> [String: Any] in
                ["id": id, "name": names[id]!, "currency": "CNY", "isEnabled": true,
                 "currentBalance": String(balances[id, default: 0])]
            }
        case "/icons": result = ["items": [String]()]
        case "/categories":
            func node(_ id: String, _ icon: String, parent: String? = nil,
                      children: [[String: Any]] = []) -> [String: Any] {
                var row: [String: Any] = ["id": id, "name": categories[id]!, "categoryType": id == "4" ? 2 : 1,
                                          "iconKey": icon, "isEnabled": true, "children": children]
                row["parentId"] = parent
                return row
            }
            result = [node("2", "food", children: [node("3", "lunch", parent: "2")]),
                      node("5", "transport", children: [node("6", "train", parent: "5")]), node("4", "salary")]
        case "/members", "/merchants", "/expense-projects": result = [String]()
        case "/dashboard/overview" where !archived && ProcessInfo.processInfo.arguments.contains("-HomeSample"):
            result = homeSample
        case "/dashboard/overview":
            result = ["month": summary, "week": summary, "today": summary,
                      "recent": ["list": visible]] as [String: Any]
        case "/transactions/query":
            let rows = visible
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
            let month = LedgerTime.label(Date(), format: "yyyy-MM")
            bill["months"] = bill["year"] as? String == String(month.prefix(4))
                ? [["period": month, "income": String(income), "expense": String(expense)]] : []
            result = bill
        case let path? where path == "/transactions" || path.hasPrefix("/transactions/"):
            let id = path == "/transactions" ? String(nextID) : request.url!.lastPathComponent
            let index = entries.firstIndex { $0["id"] as? String == id }
            if request.httpMethod == "DELETE", let index {
                entries.remove(at: index)
                result = NSNull()
            } else if let data = request.httpBody,
                      var body = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
                body["id"] = id
                body["ledgerId"] = "1"
                body["accountName"] = names[body["accountId"] as? String ?? ""]
                body["targetAccountName"] = names[body["targetAccountId"] as? String ?? ""]
                body["categoryName"] = categories[body["categoryId"] as? String ?? ""]
                if let index { entries[index] = body }
                else { entries.insert(body, at: 0); nextID += 1 }
                result = body
            } else if let index { result = entries[index] }
            else { throw APIError.invalidResponse }
        default: throw APIError.invalidResponse
        }
        let bytes = try JSONSerialization.data(withJSONObject: ["success": true, "message": "", "data": result])
        return (bytes, 200)
    }
}
#endif
