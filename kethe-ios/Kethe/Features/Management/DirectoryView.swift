import SwiftUI

struct DirectoryView: View {
    let model: AppModel
    let ledger: Ledger
    let kind: DirectoryKind
    @State private var rows: [DirectoryItem] = []
    @State private var icons: [BusinessIcon] = []
    @State private var options: AccountOptions?
    @State private var draft: DirectoryDraft?
    @State private var deleting: DirectoryItem?
    @State private var byName = false
    @State private var choosingType = false
    @State private var adding = false
    @State private var selection = ReportSelection()
    @State private var busy = false
    @State private var ready = false
    @State private var error: String?
    @State private var notice: String?

    @State private var categoryType = EntryKind.expense
    @State private var managing = false
    @State private var expansions: [EntryKind: Set<String>] = [:]
    @State private var linkedID: String?

    private var writable: Bool {
        model.selected == ledger && (kind == .account || !ledger.isArchived)
    }

    var body: some View {
        Group {
            if kind == .category {
                categories
            } else {
                SettingsPage {
                    status
                    if ready {
                        if kind == .account {
                            DirectoryHero(title: "净资产", totals: AccountTotals(rows))
                            NavigationLink("交易笔数统计") {
                                AccountActivityView(model: model, ledger: ledger, selection: $selection)
                            }.buttonStyle(EntryActionStyle(primary: false))
                        }
                        if rows.isEmpty { ReportEmpty(title: "暂无" + kind.label) }
                        groups
                    }
                }
            }
        }
        .navigationTitle(kind.label + "设置")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $choosingType) {
            SettingsPage {
                Text("1 / 2　选择账户类型").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                VStack(spacing: 0) {
                    ForEach(options?.accountTypes ?? [], id: \.value) { type in
                        if type.value != options?.accountTypes.first?.value { Divider() }
                        SettingsLink(title: type.label, icon: kind.symbol, index: 1) {
                            editor(DirectoryDraft(account: type)) { choosingType = false }
                        }
                    }
                }.reportCard()
            }.navigationTitle("新增账户")
        }
        .navigationDestination(isPresented: $adding) {
            editor(DirectoryDraft()) { adding = false }
        }
        .toolbar {
            if kind == .category {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 2) {
                        Text("分类设置").font(.headline)
                        Text(ledger.name).font(.caption).foregroundStyle(Theme.muted)
                    }
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if writable {
                    Button(kind == .category ? "新增分类" : "新增", systemImage: "plus") {
                        if kind == .account { choosingType = true; return }
                        if kind != .category { adding = true; return }
                        var new = DirectoryDraft()
                        new.categoryType = categoryType
                        let siblings = CategoryTree(rows, kind: categoryType).roots
                        new.sortOrder = String((siblings.compactMap(\.sortOrder).max() ?? 0) + 1)
                        draft = new
                    }.disabled(!ready || busy || (kind == .account && options?.accountTypes.isEmpty != false))
                }
            }
        }
        .navigationDestination(item: $linkedID) { id in
            let name = CategoryTree(rows, kind: categoryType).node(id)?.name ?? kind.title
            EntryList(model: model, ledger: ledger, link: EntryLink(kind: kind, id: id, name: name))
        }
        .disabled(busy)
        .task(id: model.changes) { await load() }
        .refreshable { await load() }
        .sheet(item: $draft) { initial in
            NavigationStack {
                DirectoryEditor(kind: kind, icons: icons, options: options, rows: rows, draft: initial,
                                showEntries: { draft = nil; linkedID = initial.item?.id }) { data in
                    guard writable else { throw EntryError.readOnly }
                    try await model.requireWritable(ledger)
                    try await model.repository.saveDirectory(kind, ledger: ledger, id: initial.item?.id, body: data)
                    draft = nil
                    await refreshAfterWrite()
                }
            }
        }
        .confirmationDialog("移除“\(deleting?.name ?? "")”？默认、已有流水或包含子分类的分类将连同子分类停用。其他分类将删除。",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible, presenting: deleting) { item in
                Button("确认移除", role: .destructive) { Task { await remove(item) } }
            }
    }

    @ViewBuilder private var status: some View {
        if let error { RetryView(message: error) { Task { await load() } } }
        if let notice { Text(notice).foregroundStyle(.secondary) }
        if busy { LoadingView() }
        if !writable { Label("归档账本仅可查看", systemImage: "lock") }
    }

    private var categories: some View {
        let tree = CategoryTree(rows, kind: categoryType)
        let expanded = Binding(get: { expansions[categoryType] ?? tree.initialExpansion },
                               set: { expansions[categoryType] = $0 })
        return ScrollView {
            VStack(spacing: 18) {
                Picker("类型", selection: $categoryType) {
                    Text("支出").tag(EntryKind.expense)
                    Text("收入").tag(EntryKind.income)
                }.pickerStyle(.segmented).frame(minHeight: 44)
                .onChange(of: categoryType) { managing = false; notice = nil }
                status
                if ready {
                    CategoryList(tree: tree, kind: categoryType, expanded: expanded, managing: managing,
                                 toggleManagement: writable ? { managing.toggle() } : nil,
                                 move: { items, index, delta in Task { await move(items, index, delta) } },
                                 remove: { deleting = $0 }) { item in
                        if writable { draft = DirectoryDraft(item) }
                        else { linkedID = item.id }
                    }
                }
            }.padding(.horizontal, 16).padding(.vertical, 12)
        }.background(Theme.canvas)
    }

    @ViewBuilder private var groups: some View {
        let items = byName ? rows.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } : rows
        switch kind {
        case .account:
            directoryGroup("资产账户", items.filter { $0.isEnabled != false && $0.accountNature != 2 })
            directoryGroup("负债账户", items.filter { $0.isEnabled != false && $0.accountNature == 2 })
            directoryGroup("已停用", items.filter { $0.isEnabled == false })
            Text("所有账本共用余额。关联流水仅显示“\(ledger.name)”。").font(.footnote).foregroundStyle(Theme.muted)
        case .project:
            directoryGroup("未归档项目", items.filter { $0.isArchived != true })
            directoryGroup("已归档项目", items.filter { $0.isArchived == true })
        default: directoryGroup("全部" + kind.label, items)
        }
    }

    @ViewBuilder private func directoryGroup(_ title: String, _ items: [DirectoryItem]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(title).font(.headline)
                    Spacer()
                    if !kind.ordered {
                        Button(byName ? "默认排序" : "按名称排序", systemImage: "arrow.up.arrow.down") {
                            byName.toggle()
                        }.labelStyle(.iconOnly).foregroundStyle(Theme.blue)
                    }
                }
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        if item.id != items.first?.id { Divider() }
                        row(item)
                    }
                }.reportCard()
            }
        }
    }

    private func row(_ item: DirectoryItem) -> some View {
        let amount = kind == .account ? (item.accountNature == 2 ? item.outstandingDebt : item.currentBalance) : item.expenseAmount
        return HStack(spacing: 0) {
            NavigationLink {
                switch kind {
                case .account, .project:
                    DirectoryDetail(model: model, ledger: ledger, kind: kind, original: item,
                                    icons: icons, options: options)
                case .merchant where writable:
                    editor(DirectoryDraft(item))
                default:
                    EntryList(model: model, ledger: ledger, link: EntryLink(kind: kind, id: item.id, name: item.name))
                }
            } label: {
                ReportRow(title: item.name, value: amount.map { "¥" + $0.yuan.homeAmount } ?? "") {
                    if let icon = icons.first(where: { $0.iconKey == item.iconKey }) {
                        DirectoryIcon(icon: icon).frame(width: 38, height: 38)
                    } else {
                        SettingsTile(icon: kind.symbol, index: rows.firstIndex { $0.id == item.id } ?? 0)
                    }
                }
            }.accessibilityIdentifier("directory." + item.id).contextMenu {
                if kind == .account, writable, let i = rows.firstIndex(where: { $0.id == item.id }) {
                    if i > 0 { Button("上移") { Task { await move(rows, i, -1) } } }
                    if i + 1 < rows.count { Button("下移") { Task { await move(rows, i, 1) } } }
                }
            }
            if kind == .member && writable {
                NavigationLink { editor(DirectoryDraft(item)) } label: {
                    Image(systemName: "ellipsis").reportPill()
                }.accessibilityLabel("编辑" + item.name).padding(.trailing, 10)
            }
        }.buttonStyle(.plain)
    }

    private func editor(_ initial: DirectoryDraft, close: (() -> Void)? = nil) -> some View {
        DirectoryForm(model: model, ledger: ledger, kind: kind, icons: icons, options: options,
                      initial: initial, close: close)
    }

    private func load() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            let repo = model.repository
            if !ready {
                let catalog: IconCatalog = try await repo.authorized("icons", query: [URLQueryItem(name: "scene", value: kind.scene)])
                icons = catalog.items.filter { $0.scene == kind.scene }
                if kind == .account { options = try await repo.authorized("accounts/options") as AccountOptions }
            }
            rows = try await repo.directory(kind, ledger: ledger)
            ready = true
            error = nil
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    private func refreshAfterWrite() async {
        guard model.selected == ledger else { return }
        await model.entriesChanged(in: ledger)
        if kind == .category { await model.prepareOfflineOptions(for: ledger, force: true) }
    }

    private func move(_ items: [DirectoryItem], _ index: Int, _ delta: Int) async {
        guard !busy, writable else { return }
        busy = true
        var sorted = items
        sorted.swapAt(index, index + delta)
        do {
            if kind != .account { try await model.requireWritable(ledger) }
            try await model.repository.orderDirectory(kind, ledger: ledger, items: sorted)
            busy = false
            await load()
        } catch { busy = false; self.error = error.localizedDescription }
    }

    private func remove(_ item: DirectoryItem) async {
        guard !busy, writable else { return }
        busy = true
        do {
            if kind != .account { try await model.requireWritable(ledger) }
            notice = try await model.repository.removeDirectory(kind, ledger: ledger, item: item)
            busy = false
            await refreshAfterWrite()
        } catch { busy = false; self.error = error.localizedDescription }
    }
}
