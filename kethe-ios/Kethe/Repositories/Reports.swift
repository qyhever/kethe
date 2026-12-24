import Foundation

struct Bill: Decodable {
    struct Point: Decodable {
        let period: String
        let income, expense: Money
    }
    struct Categories: Decodable {
        let income, expense: Distribution
    }
    let year, month: String?
    let income, expense, balance: Money
    let months, dailyTrend: [Point]?
    let categories: Categories?
}

struct Distribution: Decodable {
    struct Slice: Decodable {
        let categoryId, categoryName: String
        let amount: Money
        let percentage: Double
    }
    let list: [Slice]
}

struct AccountActivity: Decodable {
    struct Row: Decodable {
        let accountId, accountName: String
        let totalCount, expenseCount, incomeCount, transferOutCount, transferInCount: Int
    }
    let list: [Row]
}

struct ReportPeriod: Equatable {
    let yearly: Bool
    let range: DateInterval

    init(_ date: Date, yearly: Bool) {
        self.yearly = yearly
        range = LedgerTime.calendar.dateInterval(of: yearly ? .year : .month, for: date)!
    }

    var key: String { yearly ? "year" : "month" }
    var label: String { LedgerTime.label(range.start, format: yearly ? "yyyy" : "yyyy-MM") }

    func shifted(_ offset: Int) -> Self {
        Self(LedgerTime.calendar.date(byAdding: yearly ? .year : .month,
                                      value: offset, to: range.start)!, yearly: yearly)
    }

    func interval(_ period: String) -> DateInterval? {
        let unit: Calendar.Component = yearly ? .month : .day
        guard let index = Int(period.suffix(2)), (1...31).contains(index),
              let start = LedgerTime.calendar.date(byAdding: unit, value: index - 1, to: range.start),
              start < range.end,
              LedgerTime.label(start, format: yearly ? "yyyy-MM" : "yyyy-MM-dd") == period else { return nil }
        return LedgerTime.calendar.dateInterval(of: unit, for: start)
    }
}

struct LedgerReport {
    let bill: Bill
    let points: [Bill.Point]
    let categories: Bill.Categories
    let accounts: AccountActivity
}

extension Repository {
    func report(_ period: ReportPeriod, ledger: Ledger) async throws -> LedgerReport {
        let parameter = URLQueryItem(name: period.key, value: period.label)
        async let accounts: AccountActivity = authorized("reports/account-transactions",
            ledgerID: ledger.id, query: [URLQueryItem(name: "view", value: period.key), parameter])
        let bill: Bill = try await authorized(period.yearly ? "bills/yearly" : "bills/monthly",
                                              ledgerID: ledger.id, query: [parameter])
        guard (period.yearly ? bill.year : bill.month) == period.label,
              let points = period.yearly ? bill.months : bill.dailyTrend,
              points.allSatisfy({ period.interval($0.period) != nil }) else { throw APIError.invalidResponse }
        let categories: Bill.Categories
        if period.yearly {
            let dates = EntryQuery(range: period.range).exportParameters
            async let expense: Distribution = authorized("reports/categories", ledgerID: ledger.id,
                query: dates + [URLQueryItem(name: "transactionType", value: "1")])
            async let income: Distribution = authorized("reports/categories", ledgerID: ledger.id,
                query: dates + [URLQueryItem(name: "transactionType", value: "2")])
            categories = try await Bill.Categories(income: income, expense: expense)
        } else {
            guard let groups = bill.categories else { throw APIError.invalidResponse }
            categories = groups
        }
        return try await LedgerReport(bill: bill, points: points, categories: categories, accounts: accounts)
    }
}
