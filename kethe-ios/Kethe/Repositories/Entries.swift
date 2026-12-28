import Foundation

extension Repository {
    func entries(_ query: EntryQuery, ledger: Ledger) async throws -> EntryPage {
        let page: EntryPage = try await authorized("transactions/query", ledgerID: ledger.id,
                                                   body: JSONEncoder().encode(query))
        guard page.list.allSatisfy({ $0.ledgerId == ledger.id }),
              page.currentPage == query.currentPage else { throw APIError.invalidResponse }
        return page
    }

    func exportCount(_ query: EntryQuery, ledger: Ledger) async throws -> Int {
        struct Preview: Decodable { let total: Int }
        guard query.canExport else { throw EntryError.exportRange }
        let preview: Preview = try await authorized("exports/transactions/preview", ledgerID: ledger.id,
                                                    body: JSONEncoder().encode(query))
        return preview.total
    }

    func downloadEntries(_ query: EntryQuery, ledger: Ledger, format: ExportFormat) async throws -> ExportFile {
        guard query.canExport else { throw EntryError.exportRange }
        return try await authorized("exports/transactions." + format.rawValue, ledgerID: ledger.id,
                                    query: query.exportParameters + [URLQueryItem(name: "template", value: "2")])
    }

    func exportEntries(_ query: EntryQuery, ledger: Ledger) async throws -> CSVDownload {
        guard query.canExport else { throw EntryError.exportRange }
        return try await authorized("exports/transactions.csv", ledgerID: ledger.id, query: query.exportParameters)
    }

    func entry(_ id: String, ledger: Ledger) async throws -> Entry {
        let item: Entry = try await authorized("transactions/\(id)", ledgerID: ledger.id)
        guard item.id == id, item.ledgerId == ledger.id else { throw APIError.invalidResponse }
        return item
    }

    func accounts() async throws -> [Account] {
        try await authorized("accounts")
    }

    func options(_ ledger: Ledger, includeDisabled: Bool = false) async throws -> EntryOptions {
        async let available = accounts()
        async let categories: [Category] = authorized("categories", ledgerID: ledger.id)
        async let members: [Choice] = authorized("members", ledgerID: ledger.id)
        async let merchants: [Choice] = authorized("merchants", ledgerID: ledger.id)
        async let projects: [Choice] = authorized("expense-projects", ledgerID: ledger.id)
        return try await EntryOptions(
            accounts: available.filter { (includeDisabled || $0.isEnabled) && $0.currency == "CNY" },
            categories: categories, members: members, merchants: merchants, projects: projects
        )
    }

    func createCash(_ name: String, ledger: Ledger) async throws -> Account {
        struct Cash: Encodable {
            let name: String
            let currency = "CNY"
            let accountType = 1
            let initialBalance = "0"
        }
        guard !ledger.isArchived else { throw EntryError.readOnly }
        return try await authorized("accounts", body: JSONEncoder().encode(Cash(name: name)))
    }

    func createCategory(_ name: String, kind: EntryKind, ledger: Ledger) async throws -> Category {
        struct NewCategory: Encodable {
            let name: String
            let categoryType: EntryKind
        }
        guard !ledger.isArchived, kind != .transfer else { throw EntryError.readOnly }
        let body = NewCategory(name: name, categoryType: kind)
        return try await authorized("categories", ledgerID: ledger.id, body: JSONEncoder().encode(body))
    }

    @discardableResult
    func save(_ body: EntryBody, original: Entry?, ledger: Ledger) async throws -> Entry {
        var body = body
        if original == nil && body.clientRequestId == nil { body.clientRequestId = UUID() }
        try checkWritable(original, ledger: ledger)
        let path = original.map { "transactions/\($0.id)" } ?? "transactions"
        let result: Entry = try await authorized(path, ledgerID: ledger.id,
            body: JSONEncoder().encode(body), method: original == nil ? "POST" : "PATCH")
        guard result.ledgerId == ledger.id, original == nil || result.id == original?.id else {
            throw APIError.invalidResponse
        }
        return result
    }

    func delete(_ item: Entry, ledger: Ledger) async throws {
        try checkWritable(item, ledger: ledger)
        let _: EmptyResponse = try await authorized("transactions/\(item.id)", ledgerID: ledger.id,
                                                    method: "DELETE")
    }

    private func checkWritable(_ item: Entry?, ledger: Ledger) throws {
        guard !ledger.isArchived,
              item == nil || item?.ledgerId == ledger.id else { throw EntryError.readOnly }
    }
}

enum EntryError: LocalizedError {
    case readOnly, ledgerChanged, exportRange
    var errorDescription: String? {
        switch self {
        case .exportRange: "请选择不超过 366 天的完整日期范围。"
        case .readOnly: "该流水或账本只允许查看。"
        case .ledgerChanged: "账本名称已更改，请刷新后重新选择账本。"
        }
    }

    static func needsCheck(_ error: Error) -> Bool {
        switch error {
        case is EntryError, APIError.configuration, APIError.expired, APIError.storage: false
        case APIError.server(let status, _): status >= 500 || status == 408
        default: true
        }
    }
}
