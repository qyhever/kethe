import Foundation

struct DirectoryDraft: Identifiable {
    let id = UUID()
    let item: DirectoryItem?
    var name, icon, remark: String
    var categoryType: EntryKind
    var parent: String
    var sortOrder: String
    var start, end: String
    var archived, enabled, netWorth: Bool
    var accountType, subtype, nature: Int
    var balance, institution, last4, limit: String

    init(account option: AccountOptions.Kind) {
        self.init()
        accountType = option.value
        nature = option.defaultNature ?? 1
        subtype = option.subTypes.first?.value ?? 0
        netWorth = subtype != 402
    }

    init(_ item: DirectoryItem? = nil) {
        self.item = item
        name = item?.name ?? ""
        icon = item?.iconKey ?? ""
        remark = item?.remark ?? ""
        categoryType = item?.categoryType ?? .expense
        parent = item?.parentId ?? ""
        sortOrder = String(item?.sortOrder ?? 0)
        start = item?.startDate ?? ""
        end = item?.endDate ?? ""
        archived = item?.isArchived ?? false
        enabled = item?.isEnabled ?? true
        netWorth = item?.includeInNetWorth ?? true
        accountType = item?.accountType ?? 1
        subtype = item?.accountSubType ?? 0
        nature = item?.accountNature ?? 1
        balance = item?.initialBalance?.input.replacingOccurrences(of: "-", with: "") ?? "0"
        institution = item?.institutionName ?? ""
        last4 = item?.accountNumberLast4 ?? ""
        limit = item?.creditLimit?.input ?? ""
    }

    func body(_ kind: DirectoryKind, icons: [BusinessIcon], option: AccountOptions.Kind?) throws -> Data {
        var data: [String: Any] = ["name": name.trimmed]
        func nullable(_ value: String) -> Any {
            if value.isEmpty { return NSNull() }
            return value
        }
        if kind == .category {
            if item == nil { data["categoryType"] = categoryType.rawValue }
            guard let order = Int32(sortOrder), order >= 0, remark.trimmed.utf16.count <= 50,
                  (1...12).contains(name.trimmed.utf16.count) else {
                throw APIError.server(400, "请检查名称、排序和备注长度。")
            }
            guard parent.isEmpty || (categoryType == .expense && parent != item?.id
                && item?.children?.isEmpty != false) else {
                throw APIError.server(400, "不能移至该上级分类。")
            }
            data["parentId"] = nullable(parent)
            data["sortOrder"] = Int(order)
            data["iconId"] = icons.first { $0.iconKey == icon }?.id
            data["remark"] = nullable(remark.trimmed)
        } else if !icon.isEmpty {
            data["iconKey"] = icon
        }
        switch kind {
        case .account:
            guard let option, let cents = Money.nonnegativeCents(balance) else {
                throw APIError.server(400, "初始金额请填写非负数，最多两位小数。")
            }
            if item == nil { data["currency"] = "CNY" }
            else { data["isEnabled"] = enabled }
            if item?.hasTransactions != true {
                data["accountType"] = accountType
                let selectedNature = option.defaultNature ?? nature
                data["accountNature"] = selectedNature
                data["initialBalance"] = selectedNature == 2 && cents != "0" ? "-" + cents : cents
            }
            if !option.subTypes.isEmpty { data["accountSubType"] = subtype }
            if option.supportsInstitution && (item != nil || !institution.trimmed.isEmpty) { data["institutionName"] = nullable(institution.trimmed) }
            if option.subTypes.first(where: { $0.value == subtype })?.supportsLast4 == true,
               item != nil || !last4.isEmpty {
                data["accountNumberLast4"] = nullable(last4)
            }
            if option.supportsCreditLimit && (item != nil || !limit.isEmpty) {
                if limit.isEmpty { data["creditLimit"] = NSNull() }
                else if let value = Money.nonnegativeCents(limit) { data["creditLimit"] = value }
                else { throw APIError.server(400, "信用额度格式有误。") }
            }
            data["includeInNetWorth"] = netWorth
            data["remark"] = remark.trimmed
        case .project:
            guard start.isEmpty || end.isEmpty || start <= end else {
                throw APIError.server(400, "结束日期不能早于开始日期。")
            }
            data["startDate"] = nullable(start)
            data["endDate"] = nullable(end)
            data["remark"] = nullable(remark.trimmed)
            if item != nil { data["isArchived"] = archived }
        default: break
        }
        return try JSONSerialization.data(withJSONObject: data)
    }
}

extension Repository {
    func directory(_ kind: DirectoryKind, ledger: Ledger) async throws -> [DirectoryItem] {
        try await authorized(kind.rawValue, ledgerID: kind.scope(ledger),
                             query: kind == .project ? [URLQueryItem(name: "status", value: "all")] : [])
    }

    func saveDirectory(_ kind: DirectoryKind, ledger: Ledger, id: String?, body: Data) async throws {
        guard kind == .account || !ledger.isArchived else { throw EntryError.readOnly }
        let path = kind.rawValue + (id.map { "/" + $0 } ?? "")
        let _: EmptyResponse = try await authorized(path, ledgerID: kind.scope(ledger),
                                                    body: body, method: id == nil ? "POST" : "PATCH")
    }

    func removeDirectory(_ kind: DirectoryKind, ledger: Ledger, item: DirectoryItem) async throws -> String {
        guard kind == .account || !ledger.isArchived else { throw EntryError.readOnly }
        if let hint = item.deletionHint(kind) { throw APIError.server(409, hint) }
        let path = "\(kind.rawValue)/\(item.id)"
        if kind == .category {
            struct Result: Decodable { let action: String }
            let result: Result = try await authorized(path, ledgerID: ledger.id, method: "DELETE")
            if result.action == "disabled" { return "该分类受保护，已停用该分类及其子分类。" }
        } else {
            let _: EmptyResponse = try await authorized(path, ledgerID: kind.scope(ledger), method: "DELETE")
        }
        return "已删除“\(item.name)”"
    }

    func orderDirectory(_ kind: DirectoryKind, ledger: Ledger, items: [DirectoryItem]) async throws {
        guard kind.ordered, kind == .account || !ledger.isArchived else { throw EntryError.readOnly }
        struct Position: Encodable { let id: String; let sortOrder: Int }
        let positions = items.enumerated().map { Position(id: $0.element.id, sortOrder: $0.offset) }
        let _: EmptyResponse = try await authorized(kind.rawValue + "/order", ledgerID: kind.scope(ledger),
            body: JSONEncoder().encode(["items": positions]), method: "PUT")
    }
}
