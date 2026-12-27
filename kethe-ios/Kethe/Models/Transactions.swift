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

struct Entry: Codable, Identifiable, Equatable {
    let id, ledgerId, accountId, accountName: String
    let transactionType: EntryKind
    let amount: Money
    let transactionTime: String
    let timePrecision: Int
    var iconKey: String? = nil
    var iconColor: String? = nil
    var svgContent: String? = nil
    let remark, categoryId, categoryName, parentCategoryName, targetAccountId, targetAccountName: String?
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

struct RecentEntries: Codable, Equatable {
    let list: [Entry]
}

struct EntryMonth: Decodable {
    let month: String
    let income, expense, balance: Money
}

struct EntryPage: Decodable {
    struct Year: Decodable {
        let year: String
        let balance: Money
        let months: [EntryMonth]
    }
    let summaries: [Year]?
    let list: [Entry]
    let total, currentPage, pageSize: Int
}

struct EntryQuery: Encodable, Equatable {
    let startTime, endTime: String?
    let currentPage: Int
    let pageSize: Int
    var transactionType: EntryKind?
    var accountIds: [String]?
    var minAmount, maxAmount: String?
    var keyword: String?

    var categoryIds, memberIds, merchantIds, expenseProjectIds: [String]?

    init(link: EntryLink, page: Int) {
        self = EntryFilter(link: link).query(page: page)
    }

    init(start: Date?, end: Date?, page: Int) {
        startTime = start?.ISO8601Format()
        endTime = end?.ISO8601Format()
        currentPage = page
        pageSize = 30
    }

    init(month: Date, page: Int) {
        self.init(range: LedgerTime.calendar.dateInterval(of: .month, for: month)!, page: page)
    }

    init(range: DateInterval, page: Int = 1) {
        self.init(start: range.start, end: range.end, page: page)
    }

    init(checking body: EntryBody) {
        let minute = LedgerTime.calendar.dateInterval(of: .minute, for: body.date)!
        self.init(range: minute)
        transactionType = body.transactionType
        accountIds = [body.accountId]
        minAmount = body.amount
        maxAmount = body.amount
    }
}

struct Account: Identifiable, Codable {
    let id, name, currency: String
    let currentBalance: Money
    let isEnabled: Bool
    let accountNumberLast4: String?
    var iconKey: String?

    var selectionTitle: String {
        guard let last4 = accountNumberLast4?.trimmingCharacters(in: .whitespacesAndNewlines),
              !last4.isEmpty else { return name }
        return "\(name)（\(last4)）"
    }
}

struct Choice: Identifiable, Codable {
    let id, name: String
}

struct Category: Identifiable, Codable {
    let id, name: String
    let categoryType: EntryKind
    let isEnabled: Bool
    let children: [Category]?

    var iconKey: String?
    var iconColor: String?
    var svgContent: String?
}

struct EntryOptions: Codable {
    var accounts: [Account]
    var categories: [Category]
    let members, merchants, projects: [Choice]
}

struct EntryDraft: Equatable {
    var kind: EntryKind = .expense
    var amount = ""
    var accountId = ""
    var categoryId = ""
    var targetAccountId = ""
    var date = Date()
    var dateOnly = false
    var remark = ""
    var memberId, merchantId, expenseProjectId: String?

    init() {}

    init(_ entry: Entry) throws {
        guard let time = LedgerTime.parse(entry.transactionTime) else { throw APIError.invalidResponse }
        kind = entry.transactionType
        amount = entry.amount.input
        accountId = entry.accountId
        targetAccountId = entry.targetAccountId ?? ""
        categoryId = entry.categoryId ?? ""
        date = time
        dateOnly = entry.timePrecision == 1
        remark = entry.remark ?? ""
        memberId = entry.memberId
        merchantId = entry.merchantId
        expenseProjectId = entry.expenseProjectId
    }
}

struct EntryBody: Codable, Equatable {
    var clientRequestId: UUID?
    let transactionType: EntryKind
    let amount, accountId, transactionTime: String
    let categoryId, targetAccountId: String?
    let timePrecision: Int
    let remark, memberId, merchantId, expenseProjectId: String?
    private(set) var currency = "CNY"
    var date: Date { LedgerTime.parse(transactionTime)! }

    init?(_ draft: EntryDraft) {
        let transfer = draft.kind == .transfer
        guard let cents = Money.cents(draft.amount),
              !draft.accountId.isEmpty,
              transfer ? (!draft.targetAccountId.isEmpty && draft.accountId != draft.targetAccountId) : !draft.categoryId.isEmpty,
              draft.remark.utf16.count <= 500 else { return nil }
        transactionType = draft.kind
        amount = cents
        accountId = draft.accountId
        categoryId = transfer ? nil : draft.categoryId
        targetAccountId = transfer ? draft.targetAccountId : nil
        let calendar = LedgerTime.calendar
        let time = draft.dateOnly
            ? calendar.date(bySettingHour: 12, minute: 0, second: 0, of: draft.date)!
            : draft.date
        transactionTime = LedgerTime.timestamp.string(from: time)
        timePrecision = draft.dateOnly ? 1 : 2
        remark = draft.remark.isEmpty ? nil : draft.remark
        memberId = transfer ? nil : draft.memberId
        merchantId = draft.kind == .expense ? draft.merchantId : nil
        expenseProjectId = draft.kind == .expense ? draft.expenseProjectId : nil
    }

    // Missing keys preserve old associations on PATCH. Explicit null clears them.
    enum CodingKeys: CodingKey {
        case clientRequestId, transactionType, amount, accountId, targetAccountId, categoryId, currency, transactionTime, timePrecision
        case remark, memberId, merchantId, expenseProjectId
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encodeIfPresent(clientRequestId, forKey: .clientRequestId)
        try values.encode(transactionType, forKey: .transactionType)
        try values.encode(amount, forKey: .amount)
        try values.encode(accountId, forKey: .accountId)
        try values.encodeIfPresent(categoryId, forKey: .categoryId)
        try values.encodeIfPresent(targetAccountId, forKey: .targetAccountId)
        try values.encode(currency, forKey: .currency)
        try values.encode(transactionTime, forKey: .transactionTime)
        try values.encode(timePrecision, forKey: .timePrecision)
        try values.encodeIfPresent(remark, forKey: .remark)
        try values.encode(memberId, forKey: .memberId)
        try values.encode(merchantId, forKey: .merchantId)
        try values.encode(expenseProjectId, forKey: .expenseProjectId)
    }
}
