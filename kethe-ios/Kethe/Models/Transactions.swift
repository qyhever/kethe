import Foundation

enum LedgerTime {
    static let zone = TimeZone(identifier: "Asia/Shanghai")!
    static var calendar: Calendar {
        var result = Calendar(identifier: .gregorian)
        result.timeZone = zone
        return result
    }

    static var timestamp: ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }

    static func parse(_ text: String) -> Date? {
        timestamp.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }

    static func label(_ date: Date, format: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.calendar = calendar
        formatter.timeZone = zone
        formatter.dateFormat = format
        return formatter.string(from: date)
    }
}

extension Money {
    var input: String {
        yuan.formatted(.number.locale(Locale(identifier: "en_US_POSIX"))
            .grouping(.never).precision(.fractionLength(2)))
    }

    static func cents(_ input: String) -> String? {
        guard input.wholeMatch(of: /[0-9]{1,17}(\.[0-9]{1,2})?/) != nil,
              let amount = Decimal(string: input, locale: Locale(identifier: "en_US_POSIX")),
              amount > 0, amount * 100 <= Decimal(Int64.max) else { return nil }
        return NSDecimalNumber(decimal: amount * 100).stringValue
    }
}

enum EntryKind: Int, Codable {
    case expense = 1, income, transfer

    var title: String {
        switch self {
        case .expense: "支出"
        case .income: "收入"
        case .transfer: "转账"
        }
    }
}

struct Entry: Decodable, Identifiable, Equatable {
    let id, ledgerId, accountId, accountName: String
    let transactionType: EntryKind
    let amount: Money
    let transactionTime: String
    let timePrecision: Int
    let remark, categoryId, categoryName, parentCategoryName, targetAccountName: String?
    let memberId, memberName, merchantId, merchantName, expenseProjectId, expenseProjectName: String?

    var dateLabel: String {
        guard let date = LedgerTime.parse(transactionTime) else { return transactionTime }
        return LedgerTime.label(date, format: timePrecision == 1 ? "yyyy-MM-dd" : "yyyy-MM-dd HH:mm")
    }

    var accounts: String {
        if let targetAccountName { return "\(accountName) → \(targetAccountName)" }
        return accountName
    }
}

struct RecentEntries: Decodable, Equatable {
    let list: [Entry]
}

struct EntryPage: Decodable {
    let list: [Entry]
    let total, currentPage, pageSize: Int
}

struct EntryQuery: Encodable {
    let startTime, endTime: String
    let currentPage: Int
    let pageSize = 30
    var transactionType: EntryKind?
    var accountIds: [String]?
    var minAmount, maxAmount: String?

    init(month: Date, page: Int) {
        let range = LedgerTime.calendar.dateInterval(of: .month, for: month)!
        startTime = range.start.ISO8601Format()
        endTime = range.end.ISO8601Format()
        currentPage = page
    }

    init(checking body: EntryBody) {
        let minute = LedgerTime.calendar.dateInterval(of: .minute, for: body.date)!
        startTime = minute.start.ISO8601Format()
        endTime = minute.end.ISO8601Format()
        currentPage = 1
        transactionType = body.transactionType
        accountIds = [body.accountId]
        minAmount = body.amount
        maxAmount = body.amount
    }
}

struct Account: Identifiable, Decodable {
    let id, name, currency: String
    let currentBalance: Money
    let isEnabled: Bool
}

struct Choice: Identifiable, Decodable {
    let id, name: String
}

struct Category: Identifiable, Decodable {
    let id, name: String
    let categoryType: EntryKind
    let isEnabled: Bool
    let children: [Category]?

    var choices: [Choice] {
        guard isEnabled else { return [] }
        return [Choice(id: id, name: name)] + (children ?? []).filter(\.isEnabled).map {
            Choice(id: $0.id, name: "\(name) / \($0.name)")
        }
    }
}

struct EntryOptions {
    var accounts: [Account]
    var categories: [Category]
    let members, merchants, projects: [Choice]
}

struct EntryDraft {
    var kind: EntryKind = .expense
    var amount = ""
    var accountId = ""
    var categoryId = ""
    var date = Date()
    var dateOnly = false
    var remark = ""
    var memberId, merchantId, expenseProjectId: String?

    init() {}

    init(_ entry: Entry) throws {
        guard entry.transactionType != .transfer,
              let time = LedgerTime.parse(entry.transactionTime) else { throw APIError.invalidResponse }
        kind = entry.transactionType
        amount = entry.amount.input
        accountId = entry.accountId
        categoryId = entry.categoryId ?? ""
        date = time
        dateOnly = entry.timePrecision == 1
        remark = entry.remark ?? ""
        memberId = entry.memberId
        merchantId = entry.merchantId
        expenseProjectId = entry.expenseProjectId
    }
}

struct EntryBody: Encodable {
    let transactionType: EntryKind
    let amount, accountId, categoryId, transactionTime: String
    let timePrecision: Int
    let remark, memberId, merchantId, expenseProjectId: String?
    let currency = "CNY"
    var date: Date { LedgerTime.parse(transactionTime)! }

    init?(_ draft: EntryDraft) {
        guard draft.kind != .transfer, let cents = Money.cents(draft.amount),
              !draft.accountId.isEmpty, !draft.categoryId.isEmpty,
              draft.remark.utf16.count <= 500 else { return nil }
        transactionType = draft.kind
        amount = cents
        accountId = draft.accountId
        categoryId = draft.categoryId
        let calendar = LedgerTime.calendar
        let time = draft.dateOnly
            ? calendar.date(bySettingHour: 12, minute: 0, second: 0, of: draft.date)!
            : draft.date
        transactionTime = LedgerTime.timestamp.string(from: time)
        timePrecision = draft.dateOnly ? 1 : 2
        remark = draft.remark.isEmpty ? nil : draft.remark
        memberId = draft.memberId
        merchantId = draft.kind == .expense ? draft.merchantId : nil
        expenseProjectId = draft.kind == .expense ? draft.expenseProjectId : nil
    }

    // Missing keys preserve old associations on PATCH. Explicit null clears them.
    enum CodingKeys: CodingKey {
        case transactionType, amount, accountId, categoryId, currency, transactionTime, timePrecision
        case remark, memberId, merchantId, expenseProjectId
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(transactionType, forKey: .transactionType)
        try values.encode(amount, forKey: .amount)
        try values.encode(accountId, forKey: .accountId)
        try values.encode(categoryId, forKey: .categoryId)
        try values.encode(currency, forKey: .currency)
        try values.encode(transactionTime, forKey: .transactionTime)
        try values.encode(timePrecision, forKey: .timePrecision)
        try values.encodeIfPresent(remark, forKey: .remark)
        try values.encode(memberId, forKey: .memberId)
        try values.encode(merchantId, forKey: .merchantId)
        try values.encode(expenseProjectId, forKey: .expenseProjectId)
    }
}
