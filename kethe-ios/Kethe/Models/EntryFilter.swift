import Foundation

enum EntryPeriod: String, CaseIterable {
    case all = "全部", today = "今天", yesterday = "昨天", seven = "近 7 天", thirty = "近 30 天"
    case week = "本周", lastWeek = "上周", month = "本月", lastMonth = "上月"
    case quarter = "本季", lastQuarter = "上季", year = "本年", lastYear = "去年", custom = "自定义"

    func interval(at now: Date) -> DateInterval? {
        var calendar = LedgerTime.calendar
        calendar.firstWeekday = 2
        let today = calendar.startOfDay(for: now)
        func shift(_ component: Calendar.Component, _ count: Int, from date: Date) -> Date {
            calendar.date(byAdding: component, value: count, to: date)!
        }
        switch self {
        case .all, .custom: return nil
        case .today, .yesterday, .seven, .thirty:
            let offset = self == .seven ? -6 : self == .thirty ? -29 : self == .yesterday ? -1 : 0
            return DateInterval(start: shift(.day, offset, from: today),
                                end: shift(.day, self == .yesterday ? 0 : 1, from: today))
        case .week, .lastWeek, .month, .lastMonth, .year, .lastYear:
            let component: Calendar.Component = [EntryPeriod.week, .lastWeek].contains(self) ? .weekOfYear :
                [EntryPeriod.month, .lastMonth].contains(self) ? .month : .year
            let current = calendar.dateInterval(of: component, for: today)!
            return [EntryPeriod.lastWeek, .lastMonth, .lastYear].contains(self)
                ? calendar.dateInterval(of: component, for: current.start.addingTimeInterval(-1)) : current
        case .quarter, .lastQuarter:
            let year = calendar.dateInterval(of: .year, for: today)!.start
            let offset = (calendar.component(.month, from: today) - 1) / 3 * 3
            let start = shift(.month, offset - (self == .quarter ? 0 : 3), from: year)
            return DateInterval(start: start, end: shift(.month, 3, from: start))
        }
    }
}

struct EntryFilter: Equatable {
    static let kinds: [EntryKind?] = [nil, .expense, .income, .transfer]

    var period: EntryPeriod = .all
    var start, end: Date?  // Exclusive upper bound, including for a single-day filter.
    var keyword = ""
    var minimum = ""
    var maximum = ""
    var kind: EntryKind?
    var accounts: Set<String> = []
    var categories: Set<String> = []
    var members: Set<String> = []
    var merchants: Set<String> = []
    var projects: Set<String> = []

    init(range: DateInterval? = nil, keyword: String = "", minimum: String = "", maximum: String = "",
         kind: EntryKind? = nil, accounts: Set<String> = [], categories: Set<String> = []) {
        if let range {
            start = range.start
            end = range.end
            period = .custom
        }
        self.keyword = keyword
        self.minimum = minimum
        self.maximum = maximum
        self.kind = kind
        self.accounts = accounts
        self.categories = categories
    }

    init(link: EntryLink) {
        self.init()
        switch link.kind {
        case .account: accounts = [link.id]
        case .category: categories = [link.id]
        case .member:
            kind = .expense
            members = [link.id]
        case .merchant: merchants = [link.id]
        case .project:
            kind = .expense
            projects = [link.id]
        }
    }

    mutating func select(_ value: EntryPeriod, at date: Date = Date()) {
        period = value
        if value == .custom { return }
        let range = value.interval(at: date)
        start = range?.start
        end = range?.end
    }

    mutating func changeKind(_ value: EntryKind?, using rows: [Category]?) {
        kind = value
        if value == .transfer || value == .income {
            projects.removeAll()
            merchants.removeAll()
        }
        if value == .transfer { categories.removeAll() }
        else if let value, let rows {
            categories.formIntersection(CategoryTree(rows, kind: value).choices.map(\.id))
        }
    }

    mutating func toggle(_ parent: Category, child: Category? = nil) {
        let children = CategoryTree([parent], kind: kind).children(of: parent)
        let ids = Set(children.map(\.id))
        if categories.contains(parent.id) { categories.formUnion(ids) }
        if let child {
            if !categories.insert(child.id).inserted { categories.remove(child.id) }
            if ids.isSubset(of: categories) { categories.insert(parent.id) }
            else { categories.remove(parent.id) }
        } else if categories.contains(parent.id) {
            categories.subtract(ids)
            categories.remove(parent.id)
        } else {
            categories.formUnion(ids)
            categories.insert(parent.id)
        }
    }

    var valid: Bool {
        if let start, let end, start >= end { return false }
        guard keyword.trimmed.utf16.count <= 100 else { return false }
        let low = Money.nonnegativeCents(minimum)
        let high = Money.nonnegativeCents(maximum)
        guard minimum.isEmpty || low != nil, maximum.isEmpty || high != nil else { return false }
        if let low, let high, let a = Int64(low), let b = Int64(high) { return a <= b }
        return true
    }

    func query(page: Int) -> EntryQuery {
        func ids(_ values: Set<String>) -> [String]? { values.isEmpty ? nil : values.sorted() }
        var value = EntryQuery(start: start, end: end, page: page)
        value.transactionType = kind
        value.keyword = keyword.trimmed.isEmpty ? nil : keyword.trimmed
        value.minAmount = Money.nonnegativeCents(minimum)
        value.maxAmount = Money.nonnegativeCents(maximum)
        value.accountIds = ids(accounts)
        value.categoryIds = ids(categories)
        value.memberIds = ids(members)
        value.merchantIds = ids(merchants)
        value.expenseProjectIds = ids(projects)
        return value
    }

    var dates: String {
        let from = start.map { LedgerTime.label($0, format: "yyyy-MM-dd") } ?? "不限"
        let to = end.map { LedgerTime.label($0.addingTimeInterval(-1), format: "yyyy-MM-dd") } ?? "不限"
        return from + " – " + to
    }
}

extension EntryQuery {
    var exportParameters: [URLQueryItem] {
        var result: [URLQueryItem] = []
        func add(_ key: String, _ value: String?) {
            if let value { result.append(URLQueryItem(name: key, value: value)) }
        }
        add("startTime", startTime)
        add("endTime", endTime)
        add("transactionType", transactionType.map { String($0.rawValue) })
        add("keyword", keyword)
        add("minAmount", minAmount)
        add("maxAmount", maxAmount)
        for id in accountIds ?? [] { add("accountIds", id) }
        for id in categoryIds ?? [] { add("categoryIds", id) }
        for id in memberIds ?? [] { add("memberIds", id) }
        for id in merchantIds ?? [] { add("merchantIds", id) }
        for id in expenseProjectIds ?? [] { add("expenseProjectIds", id) }
        return result
    }

    var canExport: Bool {
        guard let startTime, let endTime, let start = LedgerTime.parse(startTime),
              let end = LedgerTime.parse(endTime) else { return false }
        return end > start && end.timeIntervalSince(start) <= 366 * 86400
    }
}

extension EntryFilter {
    mutating func clearAdvanced() {
        minimum = ""
        maximum = ""
        accounts.removeAll()
        categories.removeAll()
        members.removeAll()
        merchants.removeAll()
        projects.removeAll()
    }

    var advancedCount: Int {
        [accounts, categories, members, merchants, projects].filter { !$0.isEmpty }.count
            + (minimum.isEmpty && maximum.isEmpty ? 0 : 1)
    }
}
