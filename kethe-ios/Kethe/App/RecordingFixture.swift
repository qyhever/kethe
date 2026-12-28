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
    private let categories = ["2": "测试餐饮", "3": "午餐", "4": "工资", "5": "交通", "6": "地铁", "7": "早餐"]
    private let flowSample = ProcessInfo.processInfo.arguments.contains("-FlowSample")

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

    private func queryPage(_ request: URLRequest, rows: [[String: Any]]) throws -> [String: Any] {
        guard let data = request.httpBody,
              let query = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError.invalidResponse
        }
        let start = (query["startTime"] as? String).flatMap(LedgerTime.parse)
        let end = (query["endTime"] as? String).flatMap(LedgerTime.parse)
        let minimum = Int(query["minAmount"] as? String ?? "") ?? 0
        let maximum = Int(query["maxAmount"] as? String ?? "") ?? Int.max
        let matches = rows.filter { row in
            guard let time = LedgerTime.parse(row["transactionTime"] as? String ?? ""),
                  time >= (start ?? .distantPast), time < (end ?? .distantFuture),
                  let cents = Int(row["amount"] as? String ?? ""),
                  cents >= minimum, cents <= maximum else { return false }
            if let type = query["transactionType"] as? Int, type != row["transactionType"] as? Int { return false }
            if let ids = query["categoryIds"] as? [String] {
                let id = row["categoryId"] as? String ?? ""
                let parent = ["3": "2", "7": "2", "6": "5"][id] ?? ""
                if !ids.contains(id) && !ids.contains(parent) { return false }
            }
            if let ids = query["accountIds"] as? [String],
               !ids.contains(row["accountId"] as? String ?? ""),
               !ids.contains(row["targetAccountId"] as? String ?? "") { return false }
            for key in ["memberId", "merchantId", "expenseProjectId"] {
                if let ids = query[key + "s"] as? [String], !ids.contains(row[key] as? String ?? "") { return false }
            }
            if let term = query["keyword"] as? String {
                let fields = ["remark", "categoryName", "accountName", "targetAccountName"]
                return fields.contains { (row[$0] as? String)?.contains(term) == true } ||
                    Money.cents(term) == String(cents)
            }
            return true
        }
        let monthly = Dictionary(grouping: matches) { row in
            let date = LedgerTime.parse(row["transactionTime"] as? String ?? "")
            return date.map { LedgerTime.label($0, format: "yyyy-MM") } ?? ""
        }
        let summaries = monthly.map { key, group -> [String: String] in
            func sum(_ kind: Int) -> Int {
                group.filter { $0["transactionType"] as? Int == kind }
                    .reduce(0) { $0 + (Int($1["amount"] as? String ?? "") ?? 0) }
            }
            let income = sum(2), expense = sum(1)
            return ["month": key, "income": String(income), "expense": String(expense),
                    "balance": String(income - expense)]
        }
        let years = Dictionary(grouping: summaries) { String(($0["month"] ?? "").prefix(4)) }
            .map { year, months -> [String: Any] in
                let balance = months.reduce(0) { $0 + (Int($1["balance"] ?? "") ?? 0) }
                return ["year": year, "balance": String(balance), "months": months]
            }
        let page = query["currentPage"] as? Int ?? 1
        let size = query["pageSize"] as? Int ?? 30
        return ["list": Array(matches.dropFirst((page - 1) * size).prefix(size)),
                "total": matches.count, "currentPage": page, "pageSize": size, "summaries": years]
    }

    private func report(_ url: URL, rows: [[String: Any]]) throws -> [String: Any] {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func parameter(_ key: String) -> String? { items.first { $0.name == key }?.value }
        let unit = ReportUnit(rawValue: parameter("view") ?? "year") ?? .year
        let period = parameter(unit.rawValue).flatMap { value in
            ReportPeriod.options(for: unit).first { $0.label == value }
        } ?? ReportPeriod(Date(), unit: unit)
        let start = parameter("startTime").flatMap(LedgerTime.parse) ?? period.range.start
        let end = parameter("endTime").flatMap(LedgerTime.parse) ?? period.range.end
        let account = parameter("accountId")
        let entries = try JSONDecoder().decode([Entry].self, from: JSONSerialization.data(withJSONObject: rows))
            .filter { entry in
                guard let time = LedgerTime.parse(entry.transactionTime) else { return false }
                return time >= start && time < end && (account == nil || entry.accountId == account)
            }
        func sum(_ group: [Entry], _ kind: EntryKind) -> Int {
            group.filter { $0.transactionType == kind }.reduce(0) {
                $0 + NSDecimalNumber(decimal: $1.amount.yuan * 100).intValue
            }
        }
        switch url.path {
        case "/reports/account-transactions":
            var counts: [String: Int] = [:]
            for entry in entries { AccountActivity.count(entry, into: &counts) }
            return ["list": names.keys.sorted().map { id -> [String: Any] in
                ["accountId": id, "accountName": names[id]!, "totalCount": counts[id, default: 0],
                 "iconKey": id == "1" ? "cash" : "bank-card"]
            }]
        case "/reports/categories":
            guard let kind = EntryKind(rawValue: Int(parameter("transactionType") ?? "") ?? 0) else {
                throw APIError.invalidResponse
            }
            let groups = Dictionary(grouping: entries.filter { $0.transactionType == kind }) { entry in
                let id = entry.categoryId ?? ""
                return ["3": "2", "7": "2", "6": "5"][id] ?? id
            }
            return ["total": String(sum(entries, kind)), "list": groups.map { id, group in
                var item = ["categoryId": id, "categoryName": categories[id] ?? "其他",
                 "iconKey": ["2": "food", "5": "transport", "4": "salary"][id] ?? "tag",
                 "amount": String(sum(group, kind))]
                if let entry = group.first(where: { $0.svgContent != nil }) {
                    item["svgContent"] = entry.svgContent
                    item["iconColor"] = entry.iconColor
                }
                return item
            }]
        default:
            let groups = Dictionary(grouping: entries) { entry in
                LedgerTime.label(LedgerTime.parse(entry.transactionTime)!, format: unit == .year ? "yyyy-MM" : "yyyy-MM-dd")
            }
            let points = period.buckets.map { key in
                ["period": key, "income": String(sum(groups[key] ?? [], .income)),
                 "expense": String(sum(groups[key] ?? [], .expense))]
            }
            if url.path == "/reports/trend" { return ["view": unit.rawValue, "points": points] }
            let income = sum(entries, .income), expense = sum(entries, .expense)
            return ["year": period.label, "income": String(income), "expense": String(expense),
                    "balance": String(income - expense), "months": points]
        }
    }

    func send(_ request: URLRequest) async throws -> (Data, Int) {
        let archived = request.url?.query?.contains("ledgerId=2") == true
        if flowSample && nextID == 9 {
            let sample = homeSample["recent"] as? [String: [[String: Any]]]
            entries = sample?["list"] ?? []
            for index in entries.indices {
                entries[index]["categoryId"] = ["3", "6", "7"][index]
                entries[index]["accountId"] = index == 1 ? "2" : "1"
                entries[index]["accountName"] = names[index == 1 ? "2" : "1"]
                if index == 0 {
                    entries[index]["parentCategoryName"] = categories["2"]
                    entries[index]["memberName"] = "小明"
                    entries[index]["merchantName"] = "食堂"
                    entries[index]["iconColor"] = "#FF7A1A"
                    entries[index]["svgContent"] = #"<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 12a8 8 0 0 0 16 0H4Zm3 8h10M8 8V5m4 3V3m4 5V5"/></svg>"#
                }
                if index == 1 { entries[index]["expenseProjectId"] = "10" }
                if index == 2 {
                    entries[index]["categoryName"] = categories["7"]
                    entries[index]["iconKey"] = "breakfast"
                    entries[index]["remark"] = "早餐"
                }
            }
            nextID = 10
        }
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
        case "/user/me":
            result = ["id": 1, "username": "xiaoman", "nickname": "林小满", "email": "xiaoman@example.com"]
        case "/auth/sessions":
            result = ["currentSessionId": "1", "sessions": [
                ["id": "1", "deviceLabel": "iPhone", "lastActiveAt": Date().ISO8601Format()]
            ]] as [String: Any]
        case "/accounts/options":
            let cash: [String: Any] = ["value": 1, "label": "现金", "defaultNature": 1, "subTypes": [Int](),
                                       "supportsInstitution": false, "supportsCreditLimit": false]
            result = ["accountTypes": [cash], "accountIcons": [[String: Any]]()]
        case "/ledgers/templates":
            result = [["id": "simple", "name": "简单账本", "description": "日常、极简"],
                      ["id": "standard", "name": "标准账本", "description": "生活、家庭、个人"]]
        case "/ledgers":
            result = [["id": "1", "name": "测试账本", "isDefault": true, "isArchived": false],
                      ["id": "2", "name": "历史账本", "isDefault": false, "isArchived": true]]
        case "/accounts", "/accounts/1", "/accounts/2":
            guard request.httpMethod == "GET" else { throw APIError.invalidResponse }
            let accounts = ["1", "2"].map { id -> [String: Any] in
                ["id": id, "name": names[id]!, "currency": "CNY", "isEnabled": true,
                 "accountType": 1, "accountNature": 1, "initialBalance": "0", "includeInNetWorth": true,
                 "hasTransactions": true, "currentBalance": String(balances[id, default: 0])]
            }
            if request.url?.path == "/accounts" { result = accounts }
            else { result = accounts[request.url?.lastPathComponent == "1" ? 0 : 1] }
        case "/icons" where ProcessInfo.processInfo.arguments.contains("-AccountIcons"):
            if ProcessInfo.processInfo.arguments.contains("-DelayedAccountIcons") {
                try await Task.sleep(for: .milliseconds(700))
            }
            let cash: [String: Any] = [
                "id": "1", "scene": "account", "iconKey": "cash", "iconName": "现金",
                "isDefault": true, "isEnabled": true, "color": "#20B99A",
                "svgContent": "<svg viewBox='0 0 24 24'><circle cx='12' cy='12' r='10' fill='currentColor'/></svg>"
            ]
            result = ["items": [cash]]
        case "/icons" where ProcessInfo.processInfo.arguments.contains("-CategoryIcons"):
            let icons: [[String: Any]] = [
                ["id": "1", "scene": "category", "iconKey": "food", "iconName": "餐具",
                 "groupKey": "food", "isDefault": true, "isEnabled": true, "color": "#FF9900",
                 "svgContent": "<svg viewBox='0 0 24 24'><circle cx='12' cy='12' r='8'/></svg>"],
                ["id": "2", "scene": "category", "iconKey": "bus", "iconName": "公交车",
                 "groupKey": "transport", "isDefault": false, "isEnabled": true, "color": "#3388FF",
                 "svgContent": "<svg viewBox='0 0 24 24'><rect x='4' y='4' width='16' height='16'/></svg>"]
            ]
            result = ["items": icons]
        case "/icons": result = ["items": [String]()]
        case "/categories":
            func node(_ id: String, _ icon: String, parent: String? = nil,
                      children: [[String: Any]] = []) -> [String: Any] {
                var row: [String: Any] = ["id": id, "name": categories[id]!, "categoryType": id == "4" ? 2 : 1,
                                          "iconKey": icon, "isEnabled": true, "children": children]
                if icon == "food" {
                    row["svgContent"] = #"<svg viewBox="0 0 24 24"><path d="M7 3v8m3-8v8M5 7h7m-3 4v10M17 3v18m0-18c3 2 3 7 0 9" fill="none" stroke="currentColor" stroke-width="2"/></svg>"#
                    row["iconColor"] = "#FF7A1A"
                }
                if icon == "lunch" {
                    row["svgContent"] = #"<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M4 12a8 8 0 0 0 16 0H4Zm3 8h10M8 8V5m4 3V3m4 5V5"/></svg>"#
                    row["iconColor"] = "#FF7A1A"
                }
                row["parentId"] = parent
                return row
            }
            var food = [node("3", "lunch", parent: "2")]
            if flowSample { food.insert(node("7", "breakfast", parent: "2"), at: 0) }
            result = [node("2", "food", children: food),
                      node("5", "transport", children: [node("6", "train", parent: "5")]), node("4", "salary")]
        case "/expense-projects", "/expense-projects/10":
            let project: [String: Any] = ["id": "10", "name": "杭州旅行", "expenseAmount": "600",
                                          "isArchived": false, "hasTransactions": true]
            if request.url?.path == "/expense-projects/10" { result = project }
            else if flowSample && !archived { result = [project] }
            else { result = [String]() }
        case "/expense-projects/10/categories":
            result = ["expenseAmount": "600", "list": [["name": "交通", "percentage": 100] as [String: Any]]] as [String: Any]
        case "/members", "/merchants": result = [String]()
        case "/dashboard/overview" where !archived && ProcessInfo.processInfo.arguments.contains("-HomeSample"):
            result = homeSample
        case "/dashboard/overview":
            result = ["month": summary, "week": summary, "today": summary,
                      "recent": ["list": visible]] as [String: Any]
        case "/exports/transactions/preview":
            let page = try queryPage(request, rows: visible)
            result = ["total": page["total"] as? Int ?? 0]
        case "/transactions/query":
            result = try queryPage(request, rows: visible)
        case "/reports/account-transactions", "/reports/categories", "/reports/trend", "/bills/yearly":
            if request.url?.path == "/reports/account-transactions",
               ProcessInfo.processInfo.arguments.contains("-DelayedActivity") {
                try await Task.sleep(for: .milliseconds(700))
            }
            result = try report(request.url!, rows: visible)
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
