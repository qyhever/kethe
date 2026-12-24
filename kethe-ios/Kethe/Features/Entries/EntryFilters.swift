import SwiftUI
import UniformTypeIdentifiers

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

struct SharedCSV: Transferable {
    let data: Data
    let name: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { item in item.data }
            .suggestedFileName { $0.name }
    }
}

struct EntryFilter: Equatable {
    var range: DateInterval
    var keyword = ""
    var minimum = ""
    var maximum = ""
    var kind: EntryKind?
    var account, category, member, merchant, project: String?

    var valid: Bool {
        guard range.duration > 0, keyword.trimmed.utf16.count <= 100 else { return false }
        let low = Money.cents(minimum)
        let high = Money.cents(maximum)
        guard minimum.isEmpty || low != nil, maximum.isEmpty || high != nil else { return false }
        if let low, let high, let a = Int64(low), let b = Int64(high) { return a <= b }
        return true
    }

    func query(page: Int) -> EntryQuery {
        var value = EntryQuery(range: range, page: page)
        value.transactionType = kind
        value.keyword = keyword.trimmed.isEmpty ? nil : keyword.trimmed
        value.minAmount = Money.cents(minimum)
        value.maxAmount = Money.cents(maximum)
        value.accountIds = account.map { [$0] }
        value.categoryIds = category.map { [$0] }
        value.memberIds = member.map { [$0] }
        value.merchantIds = merchant.map { [$0] }
        value.expenseProjectIds = project.map { [$0] }
        return value
    }

    var dates: String {
        LedgerTime.label(range.start, format: "yyyy-MM-dd") + " 至 " +
            LedgerTime.label(range.end.addingTimeInterval(-1), format: "yyyy-MM-dd")
    }
}

struct EntryFilters: View {
    let repository: Repository
    let ledger: Ledger
    @State var draft: EntryFilter
    let apply: (EntryFilter) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var options: EntryOptions?
    @State private var error: String?
    private let calendar = LedgerTime.calendar

    var body: some View {
        NavigationStack {
            Form {
                Section("北京时间 · 含首尾两天") {
                    DatePicker("开始", selection: Binding(get: { draft.range.start }, set: {
                        draft.range = DateInterval(start: calendar.startOfDay(for: $0), end: draft.range.end)
                    }), in: ...draft.range.end.addingTimeInterval(-1), displayedComponents: .date)
                    DatePicker("结束", selection: Binding(get: { draft.range.end.addingTimeInterval(-1) }, set: {
                        draft.range.end = calendar.dateInterval(of: .day, for: $0)!.end
                    }), in: draft.range.start..., displayedComponents: .date)
                }
                Section("流水条件") {
                    TextField("搜索备注、分类、账户或金额", text: $draft.keyword)
                    Picker("类型", selection: $draft.kind) {
                        Text("全部").tag(EntryKind?.none)
                        ForEach([EntryKind.expense, .income, .transfer], id: \.self) {
                            Text($0.title).tag(Optional($0))
                        }
                    }
                    .onChange(of: draft.kind) { _, _ in
                        draft.category = nil
                        if draft.kind == .transfer {
                            draft.member = nil
                            draft.merchant = nil
                            draft.project = nil
                        }
                    }
                    TextField("最低金额（元）", text: $draft.minimum).keyboardType(.decimalPad)
                    TextField("最高金额（元）", text: $draft.maximum).keyboardType(.decimalPad)
                    if !draft.valid { Text("请输入正数金额，最低不超过最高，最多两位小数。关键词限 100 字。").foregroundStyle(.red) }
                }
                if let options {
                    Section("关联资料") {
                        picker("账户", $draft.account, options.accounts.map { Choice(id: $0.id, name: $0.name) })
                        if draft.kind != .transfer {
                            picker("分类", $draft.category, options.categories.filter {
                                draft.kind == nil || $0.categoryType == draft.kind
                            }.flatMap { parent in
                                [Choice(id: parent.id, name: parent.name)] + (parent.children ?? []).map {
                                    Choice(id: $0.id, name: parent.name + " / " + $0.name)
                                }
                            })
                            picker("成员", $draft.member, options.members)
                            picker("商家", $draft.merchant, options.merchants)
                            picker("消费项目", $draft.project, options.projects)
                        }
                    }
                } else if let error {
                    RetryView(message: error) { Task { await load() } }
                } else { LoadingView() }
                Button("清空条件，保留日期") { draft = EntryFilter(range: draft.range) }
            }
            .environment(\.timeZone, LedgerTime.zone)
            .environment(\.calendar, calendar)
            .navigationTitle("搜索与筛选")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("应用") { apply(draft); dismiss() }.disabled(!draft.valid)
                }
            }
            .task { await load() }
        }
    }

    private func picker(_ title: String, _ selection: Binding<String?>, _ choices: [Choice]) -> some View {
        Picker(title, selection: selection) {
            Text("全部").tag(String?.none)
            ForEach(choices) { Text($0.name).tag(Optional($0.id)) }
        }
    }

    private func load() async {
        error = nil
        do { options = try await repository.options(ledger, includeDisabled: true) }
        catch { self.error = error.localizedDescription }
    }
}
