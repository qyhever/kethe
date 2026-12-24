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
    func send(_ request: URLRequest) async throws -> (Data, Int) {
        let amount = entry?["amount"] as? String ?? "0"
        let summary = ["income": "0", "expense": amount, "balance": amount == "0" ? "0" : "-" + amount]
        let result: Any
        switch request.url?.path {
        case "/user/me": result = ["id": 1]
        case "/ledgers":
            result = [["id": "1", "name": "测试账本", "isDefault": true, "isArchived": false]]
        case "/accounts":
            result = [["id": "1", "name": "现金", "currency": "CNY", "isEnabled": true,
                       "currentBalance": summary["balance"]!]]
        case "/categories":
            result = [["id": "2", "name": "测试餐饮", "categoryType": 1, "isEnabled": true]]
        case "/members", "/merchants", "/expense-projects": result = [String]()
        case "/dashboard/overview":
            result = ["month": summary, "week": summary, "today": summary,
                      "recent": ["list": [entry].compactMap { $0 }]] as [String: Any]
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
