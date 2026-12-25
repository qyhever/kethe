import Foundation

enum ReportUnit: String, CaseIterable {
    case week, month, year

    var title: String {
        switch self {
        case .week: "周"
        case .month: "月"
        case .year: "年"
        }
    }
}

struct ReportPeriod: Equatable {
    let unit: ReportUnit
    let range: DateInterval

    init(_ date: Date, unit: ReportUnit) {
        self.unit = unit
        var calendar = LedgerTime.calendar
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        let component: Calendar.Component = switch unit {
        case .week: .weekOfYear
        case .month: .month
        case .year: .year
        }
        range = calendar.dateInterval(of: component, for: date)!
    }

    var label: String {
        switch unit {
        case .week:
            var calendar = Calendar(identifier: .iso8601)
            calendar.timeZone = LedgerTime.zone
            return String(format: "%04d-W%02d", calendar.component(.yearForWeekOfYear, from: range.start),
                          calendar.component(.weekOfYear, from: range.start))
        case .month: return LedgerTime.label(range.start, format: "yyyy-MM")
        case .year: return LedgerTime.label(range.start, format: "yyyy")
        }
    }

    var title: String {
        switch unit {
        case .week:
            "本周 · " + LedgerTime.label(range.start, format: "MM.dd") + " – " +
                LedgerTime.label(range.end.addingTimeInterval(-1), format: "MM.dd")
        case .month: "本月 · " + LedgerTime.label(range.start, format: "yyyy 年 M 月")
        case .year: "今年 · " + label + " 年"
        }
    }

    var parameters: [URLQueryItem] {
        [URLQueryItem(name: "view", value: unit.rawValue), URLQueryItem(name: unit.rawValue, value: label)]
    }

    func caption(account: String?, category: String? = nil) -> String? {
        let parts = [unit == .week ? "本周" : nil, account, category].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var buckets: [String] {
        let component: Calendar.Component = unit == .year ? .month : .day
        let count = LedgerTime.calendar.dateComponents([component], from: range.start, to: range.end)
            .value(for: component)!
        return (0..<count).map {
            let date = LedgerTime.calendar.date(byAdding: component, value: $0, to: range.start)!
            return LedgerTime.label(date, format: unit == .year ? "yyyy-MM" : "yyyy-MM-dd")
        }
    }

    func interval(_ period: String) -> DateInterval? {
        let unit: Calendar.Component = self.unit == .year ? .month : .day
        guard let index = buckets.firstIndex(of: period),
              let start = LedgerTime.calendar.date(byAdding: unit, value: index, to: range.start) else { return nil }
        return LedgerTime.calendar.dateInterval(of: unit, for: start)
    }
}

struct Bill: Decodable {
    struct Point: Decodable {
        let period: String
        let income, expense: Money
        var balance: Decimal { income.yuan - expense.yuan }
        func amount(_ kind: EntryKind) -> Decimal { kind == .income ? income.yuan : expense.yuan }
    }

    let year: String
    let income, expense, balance: Money
    let months: [Point]

    func validate(_ period: ReportPeriod) throws {
        guard year == period.label, months.map(\.period) == period.buckets,
              months.reduce(Decimal.zero, { $0 + $1.income.yuan }) == income.yuan,
              months.reduce(Decimal.zero, { $0 + $1.expense.yuan }) == expense.yuan,
              balance.yuan == income.yuan - expense.yuan else { throw APIError.invalidResponse }
    }
}

struct Distribution: Decodable {
    struct Slice: Decodable {
        let categoryId, categoryName: String
        let amount: Money
        let iconKey, iconColor: String?
    }
    let total: Money
    let list: [Slice]
}

struct AccountActivity: Decodable {
    struct Row: Decodable {
        let accountId, accountName: String
        let totalCount: Int
    }
    let list: [Row]

    static func count(_ entry: Entry, into counts: inout [String: Int]) {
        counts[entry.accountId, default: 0] += 1
        if entry.transactionType == .transfer, let target = entry.targetAccountId {
            counts[target, default: 0] += 1
        }
    }
}

struct ChartScope: Equatable {
    let period: ReportPeriod
    let kind: EntryKind
    let accountID: String?

    func filter(category: String? = nil) -> EntryFilter {
        EntryFilter(range: period.range, kind: kind, accounts: accountID.map { [$0] } ?? [],
                    categories: category.map { [$0] } ?? [])
    }
}

struct LedgerReport {
    struct Trend: Decodable {
        let view: String
        let points: [Bill.Point]
    }
    let points: [Bill.Point]
    let categories: Distribution
}

extension Repository {
    func report(_ scope: ChartScope, ledger: Ledger) async throws -> LedgerReport {
        let period = scope.period
        let account = scope.accountID.map { [URLQueryItem(name: "accountId", value: $0)] } ?? []
        let dates = EntryQuery(range: period.range).exportParameters
        let type = URLQueryItem(name: "transactionType", value: String(scope.kind.rawValue))
        async let trend: LedgerReport.Trend = authorized("reports/trend", ledgerID: ledger.id,
                                                         query: period.parameters + account)
        async let categories: Distribution = authorized("reports/categories", ledgerID: ledger.id,
                                                         query: dates + account + [type])
        let (series, groups) = try await (trend, categories)
        guard series.view == period.unit.rawValue, series.points.map(\.period) == period.buckets,
              series.points.reduce(Decimal.zero, { $0 + $1.amount(scope.kind) }) == groups.total.yuan,
              groups.list.reduce(Decimal.zero, { $0 + $1.amount.yuan }) == groups.total.yuan
        else { throw APIError.invalidResponse }
        let ranked = groups.list.filter { $0.amount.yuan > 0 }.sorted { $0.amount.yuan > $1.amount.yuan }
        return LedgerReport(points: series.points, categories: Distribution(total: groups.total, list: ranked))
    }

    func annualBill(_ period: ReportPeriod, ledger: Ledger) async throws -> Bill? {
        let bill: Bill = try await authorized("bills/yearly", ledgerID: ledger.id,
            query: [URLQueryItem(name: "year", value: period.label)])
        try bill.validate(period)
        if bill.income.yuan == 0 && bill.expense.yuan == 0 {
            // A transfer-only year still needs month links.
            let page = try await entries(EntryQuery(range: period.range), ledger: ledger)
            if page.total == 0 { return nil }
        }
        return bill
    }

    func activity(_ period: ReportPeriod, ledger: Ledger) async throws -> AccountActivity {
        guard period.unit == .week else {
            return try await authorized("reports/account-transactions", ledgerID: ledger.id, query: period.parameters)
        }
        // The aggregate endpoint only accepts months and years.
        let accounts = try await accounts()
        var counts: [String: Int] = [:]
        var names = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0.name) })
        var seen = Set<String>()
        var page = 1
        while true {
            try Task.checkCancellation()
            let result = try await entries(EntryQuery(range: period.range, page: page), ledger: ledger)
            for entry in result.list {
                guard seen.insert(entry.id).inserted else { throw APIError.invalidResponse }
                names[entry.accountId] = entry.accountName
                if let id = entry.targetAccountId, let name = entry.targetAccountName { names[id] = name }
                AccountActivity.count(entry, into: &counts)
            }
            if seen.count >= result.total { break }
            guard !result.list.isEmpty else { throw APIError.invalidResponse }
            page += 1
        }
        let rows = names.map { AccountActivity.Row(accountId: $0.key, accountName: $0.value,
                                                     totalCount: counts[$0.key, default: 0]) }
        return AccountActivity(list: rows.sorted {
            $0.totalCount == $1.totalCount ? $0.accountId < $1.accountId : $0.totalCount > $1.totalCount
        })
    }
}
