import Foundation

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

struct LoginBody: Encodable {
    let email: String
    let password: String
}

struct RefreshBody: Encodable {
    let refreshToken: String
}

struct Tokens: Codable, Equatable {
    var offlineOwner: String?
    let accessToken: String
    let refreshToken: String
}

struct CurrentUser: Decodable {
    let id: Int
    let username, nickname, email, avatar: String?
    let isSystemDefault: Bool?
}

struct Ledger: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let isDefault: Bool
    let isArchived: Bool
}

struct Money: Codable, Equatable {
    let yuan: Decimal

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        let digits = raw.hasPrefix("-") ? raw.dropFirst() : raw[...]
        guard (1...38).contains(digits.count),
              digits.utf8.allSatisfy({ (48...57).contains($0) }),
              let cents = Decimal(string: raw, locale: Locale(identifier: "en_US_POSIX")) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected integer CNY cents")
        }
        yuan = cents / 100
    }

    func encode(to encoder: Encoder) throws {
        var value = encoder.singleValueContainer()
        try value.encode(NSDecimalNumber(decimal: yuan * 100).stringValue)
    }
}

struct Summary: Codable, Equatable {
    struct Trends: Codable, Equatable {
        struct Change: Codable, Equatable {
            let direction: String?
            let percentage: Decimal?

            var label: String {
                guard let percentage, let direction,
                      let symbol = ["up": "↑", "down": "↓", "flat": "→"][direction] else { return "—" }
                let number = percentage.formatted(.number.locale(Locale(identifier: "zh_CN"))
                    .precision(.fractionLength(1)))
                return "\(symbol) \(number)%"
            }
        }
        let expense: Change?
    }
    let trends: Trends?
    let income: Money
    let expense: Money
    let balance: Money
}

struct Overview: Codable, Equatable {
    let month: Summary
    let today: Summary?
    let week: Summary?
    let recent: RecentEntries
}
