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
    let accessToken: String
    let refreshToken: String
}

struct CurrentUser: Decodable {
    let id: Int
    let username, nickname, email, avatar: String?
    let isSystemDefault: Bool?
}

struct Ledger: Decodable, Identifiable, Equatable {
    let id: String
    let name: String
    let isDefault: Bool
    let isArchived: Bool
}

struct Money: Decodable, Equatable {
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
}

struct Summary: Decodable, Equatable {
    let income: Money
    let expense: Money
    let balance: Money
}

struct Overview: Decodable, Equatable {
    let month: Summary
    let today: Summary
    let week: Summary
    let recent: RecentEntries
}
