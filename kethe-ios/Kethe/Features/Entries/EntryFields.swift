import SwiftUI

struct EntryFields: View {
    @Bindable var editor: EntryEditorModel
    let options: EntryOptions
    let original: Entry?
    @State private var picking: Field?
    @State private var choosingCategory = false
    @State private var expanded: Set<String>?
    @FocusState private var typing: Bool

    private enum Field: String, Identifiable {
        case account, target, member, project, merchant, time
        var id: String { rawValue }
    }

    private var draft: EntryDraft { editor.draft }
    private var category: Category? { editor.tree.node(draft.categoryId) }
    private var transfer: Bool { draft.kind == .transfer }

    var body: some View {
        VStack(spacing: 0) {
            if !transfer {
                let missing = draft.categoryId.isEmpty ? "暂无可用分类" : (original?.categoryName ?? "原分类") + "（请重选）"
                Button { typing = false; choosingCategory = true } label: {
                    line("分类", category?.name ?? missing, nil)
                }.accessibilityIdentifier("entry.category")
            }
            row(.account, transfer ? "转出账户" : "账户", "wallet.pass",
                account(draft.accountId))
            if transfer {
                row(.target, "转入账户", "wallet.pass", account(draft.targetAccountId))
            } else {
                row(.member, "成员", "person", value(draft.memberId, members))
                if draft.kind == .expense {
                    row(.project, "项目", "folder", value(draft.expenseProjectId, projects))
                    row(.merchant, "商家", "storefront", value(draft.merchantId, merchants))
                }
            }
            row(.time, "时间", "clock", LedgerTime.label(draft.date, format: dateFormat))
            HStack(spacing: 11) {
                tile("pencil")
                Text("备注").fixedSize()
                TextField("添加备注（选填）", text: $editor.draft.remark, axis: .vertical)
                    .focused($typing).multilineTextAlignment(.trailing).lineLimit(1...4)
            }.padding(.horizontal, 15).frame(minHeight: 44)
        }
        .font(.subheadline).foregroundStyle(Theme.ink).buttonStyle(.plain)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 23))
        .clipShape(RoundedRectangle(cornerRadius: 23))
        .onChange(of: draft.kind) { expanded = nil }
        .navigationDestination(isPresented: $choosingCategory) {
            ScrollView {
                let tree = editor.tree
                CategoryList(tree: tree, kind: draft.kind,
                             expanded: Binding(get: { expanded ?? tree.initialExpansion }, set: { expanded = $0 }),
                             select: { item in
                                 editor.draft.categoryId = item.id
                                 choosingCategory = false
                             }).padding(16)
            }
            .background(Theme.canvas).navigationTitle("选择分类").navigationBarTitleDisplayMode(.inline)
        }
        .sheet(item: $picking) { field in
            NavigationStack {
                List { choices(field) }
                    .navigationTitle(field == .time ? "选择时间" : "请选择")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button(field == .time ? "完成" : "关闭") { picking = nil } }
            }.presentationDetents([.medium, .large])
        }
        .toolbar {
            if typing {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("完成") { typing = false }
                }
            }
        }
    }

    private var dateFormat: String {
        let prefix = LedgerTime.calendar.isDate(draft.date, equalTo: Date(), toGranularity: .year) ? "" : "yyyy 年 "
        return prefix + (draft.dateOnly ? "M 月 d 日" : "M 月 d 日　HH:mm")
    }

    private func account(_ id: String) -> String {
        options.accounts.first { $0.id == id }?.name ?? (id.isEmpty ? "请选择" : "原账户不可用，请重选")
    }

    private func value(_ id: String?, _ items: [Choice]) -> String {
        items.first { $0.id == id }?.name ?? "无"
    }

    private func includingOriginal(_ items: [Choice], _ id: String?, _ name: String?) -> [Choice] {
        guard let id, !items.contains(where: { $0.id == id }) else { return items }
        return items + [Choice(id: id, name: (name ?? "原关联") + "（已停用）")]
    }

    private var members: [Choice] { includingOriginal(options.members, original?.memberId, original?.memberName) }
    private var projects: [Choice] { includingOriginal(options.projects, original?.expenseProjectId, original?.expenseProjectName) }
    private var merchants: [Choice] { includingOriginal(options.merchants, original?.merchantId, original?.merchantName) }

    private func row(_ field: Field, _ title: String, _ icon: String, _ value: String) -> some View {
        Button { typing = false; picking = field } label: { line(title, value, icon) }
    }

    private func line(_ title: String, _ value: String, _ icon: String?) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 11) {
                if let icon { tile(icon) }
                else {
                    CategoryTile(source: category?.svgContent, key: category?.iconKey, kind: draft.kind,
                                 color: category?.iconColor, size: 28)
                }
                Text(title).fixedSize()
                Spacer(minLength: 0)
                Text(value).font(.footnote).foregroundStyle(Theme.muted).multilineTextAlignment(.trailing)
                Image(systemName: "chevron.right").font(.caption2.bold())
            }.padding(.horizontal, 15).frame(minHeight: 44).contentShape(Rectangle())
            Rectangle().fill(Theme.line).frame(height: 1)
        }
    }

    private func tile(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.body).foregroundStyle(Theme.blue)
            .frame(width: 28, height: 28).background(Theme.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))
            .accessibilityHidden(true)
    }

    @ViewBuilder private func choices(_ field: Field) -> some View {
        switch field {
        case .time:
            Section("北京时间") {
                Toggle("只记日期", isOn: $editor.draft.dateOnly)
                DatePicker("交易时间", selection: $editor.draft.date,
                           displayedComponents: draft.dateOnly ? [.date] : [.date, .hourAndMinute])
                    .environment(\.calendar, LedgerTime.calendar).environment(\.timeZone, LedgerTime.zone)
            }
        case .account, .target:
            ForEach(options.accounts) { item in
                let target = field == .target
                option(item.selectionTitle, selected: item.id == (target ? draft.targetAccountId : draft.accountId)) {
                    if target { editor.draft.targetAccountId = item.id }
                    else { editor.selectSource(item.id) }
                }.disabled(target && item.id == draft.accountId)
            }
        case .member: optionalChoices(members, $editor.draft.memberId)
        case .merchant: optionalChoices(merchants, $editor.draft.merchantId)
        case .project: optionalChoices(projects, $editor.draft.expenseProjectId)
        }
    }

    @ViewBuilder private func optionalChoices(_ items: [Choice], _ selection: Binding<String?>) -> some View {
        ForEach(items) { item in
            option(item.name, selected: selection.wrappedValue == item.id) { selection.wrappedValue = item.id }
        }
        option("无", selected: selection.wrappedValue == nil) { selection.wrappedValue = nil }
    }

    private func option(_ title: String, selected: Bool, apply: @escaping () -> Void) -> some View {
        Button {
            apply()
            picking = nil
        } label: {
            HStack {
                Text(title)
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(Theme.blue) }
            }
        }.foregroundStyle(Theme.ink)
    }
}
