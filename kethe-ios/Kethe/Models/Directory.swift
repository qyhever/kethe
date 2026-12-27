import Foundation

enum DirectoryKind: String {
    case account = "accounts", category = "categories", member = "members", merchant = "merchants"
    case project = "expense-projects"

    var title: String {
        switch self {
        case .account: "资金账户"
        case .category: "分类"
        case .member: "成员"
        case .merchant: "商家"
        case .project: "消费项目"
        }
    }

    var scene: String { self == .category ? "category" : String(rawValue.dropLast()) }
    var ordered: Bool { self == .account || self == .category }
    var nameLimit: Int {
        switch self {
        case .category, .member: 12
        case .account: 50
        default: 30
        }
    }

    func scope(_ ledger: Ledger) -> String? { self == .account ? nil : ledger.id }
}

struct EntryLink {
    let kind: DirectoryKind
    let id, name: String
}

struct DirectoryItem: Decodable, Identifiable {
    let id, name: String
    let iconKey, iconId, remark: String?
    let isEnabled, isSystemDefault, hasTransactions: Bool?
    let categoryType: EntryKind?
    let parentId, iconColor, svgContent: String?
    let sortOrder: Int?
    let children: [DirectoryItem]?
    let startDate, endDate: String?
    let isArchived: Bool?
    let expenseAmount, outstandingDebt, initialBalance, currentBalance, creditLimit: Money?
    let accountType, accountSubType, accountNature: Int?
    let institutionName, accountNumberLast4: String?
    let includeInNetWorth: Bool?

    func deletionHint(_ kind: DirectoryKind) -> String? {
        switch kind {
        case .account where isSystemDefault == true || hasTransactions == true:
            "默认账户或任一账本中有过流水的账户只能停用。"
        case .project where hasTransactions == true:
            "项目已有流水，可改为归档。"
        case .merchant: "商家暂不支持删除。"
        default: nil
        }
    }
}

struct BusinessIcon: Decodable, Identifiable {
    let id, scene, iconKey, iconName, svgContent: String
    let isDefault, isEnabled: Bool
    let color, groupKey: String?

    var coloredSVG: String {
        guard let color, color.wholeMatch(of: /#[0-9a-fA-F]{6}/) != nil,
              let end = svgContent.firstIndex(of: ">") else { return svgContent }
        // Standalone SVG images cannot inherit currentColor from the SwiftUI view.
        let root = svgContent[..<end]
        let fill = root.contains(/\sfill\s*=/) ? "" : #" fill="currentColor""#
        return svgContent.replacingOccurrences(of: "<svg", with: #"<svg color="\#(color)"\#(fill)"#,
                                              range: svgContent.startIndex..<end)
    }
}

struct IconCatalog: Decodable {
    let items: [BusinessIcon]
}

struct AccountOptions: Decodable {
    struct Subtype: Decodable {
        let value: Int
        let label: String
        let supportsLast4: Bool
    }
    struct Kind: Decodable {
        let value: Int
        let label: String
        let defaultNature: Int?
        let supportsInstitution, supportsCreditLimit: Bool
        let subTypes: [Subtype]
    }
    struct Icon: Decodable {
        let key: String
        let supportedTypes: [Int]
    }
    let accountTypes: [Kind]
    let accountIcons: [Icon]
}

extension Money {
    static func nonnegativeCents(_ input: String) -> String? {
        input.wholeMatch(of: /0+(\.0{1,2})?/) != nil ? "0" : cents(input)
    }
}

extension DirectoryKind {
    var label: String {
        switch self {
        case .account: "账户"
        case .project: "项目"
        default: title
        }
    }

    var symbol: String {
        switch self {
        case .category: "folder"
        case .account: "wallet.pass"
        case .member: "person.2"
        case .project: "briefcase"
        case .merchant: "storefront"
        }
    }

    var tintIndex: Int {
        switch self {
        case .category: 1
        case .account: 2
        case .member: 3
        case .project: 4
        case .merchant: 5
        }
    }
}

struct AccountTotals {
    private(set) var assets: Decimal = 0
    private(set) var debt: Decimal = 0
    private(set) var net: Decimal = 0

    init(_ accounts: [DirectoryItem]) {
        for account in accounts where account.isEnabled == true {
            if account.accountNature == 1, let balance = account.currentBalance {
                assets += balance.yuan
                if account.includeInNetWorth == true { net += balance.yuan }
            } else if account.accountNature == 2, let outstanding = account.outstandingDebt {
                debt += outstanding.yuan
                if account.includeInNetWorth == true { net -= outstanding.yuan }
            }
        }
    }
}

struct ProjectCategories: Decodable {
    struct Share: Decodable {
        let name: String
        let percentage: Decimal
    }
    let expenseAmount: Money
    let list: [Share]
}
