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
                List {
                    status
                    if ready && rows.isEmpty { ContentUnavailableView("暂无\(kind.title)", systemImage: "tray") }
                    let items = byName ? rows.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } : rows
                    ForEach(items) { item in row(item, siblings: items) }
                }
            }
        }
        .navigationTitle(kind == .category ? "分类设置" : kind.title)
        .navigationBarTitleDisplayMode(kind == .category ? .inline : .automatic)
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
                if !kind.ordered {
                    Button(byName ? "默认排序" : "按名称排序") { byName.toggle() }
                }
                if writable {
                    Button(kind == .category ? "新增分类" : "新增", systemImage: "plus") {
                        var new = DirectoryDraft()
                        if kind == .category {
                            new.categoryType = categoryType
                            let siblings = CategoryTree(rows, kind: categoryType).roots
                            new.sortOrder = String((siblings.compactMap(\.sortOrder).max() ?? 0) + 1)
                        }
                        draft = new
                    }.disabled(!ready || busy)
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
                    if kind != .account { try await model.requireWritable(ledger) }
                    try await model.repository.saveDirectory(kind, ledger: ledger, id: initial.item?.id, body: data)
                    draft = nil
                    await refreshAfterWrite()
                }
            }
        }
        .confirmationDialog(kind == .category
            ? "移除“\(deleting?.name ?? "")”？默认、已有流水或包含子分类的分类将连同子分类停用。其他分类将删除。"
            : "确定删除“\(deleting?.name ?? "")”？此操作无法撤销。",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible, presenting: deleting) { item in
                Button(kind == .category ? "确认移除" : "确认删除", role: .destructive) { Task { await remove(item) } }
            }
    }

    @ViewBuilder private var status: some View {
        if let error { RetryView(message: error) { Task { await load() } } }
        if let notice { Text(notice).foregroundStyle(.secondary) }
        if busy { LoadingView() }
        if kind == .account { Text("所有账本共用余额。关联流水仅显示“\(ledger.name)”。").font(.footnote) }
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

    private func row(_ item: DirectoryItem, siblings: [DirectoryItem]) -> some View {
        HStack {
            if let icon = icons.first(where: { $0.iconKey == item.iconKey }) {
                DirectoryIcon(icon: icon)
            }
            VStack(alignment: .leading) {
                Text(item.name + (item.isArchived == true ? "（已归档）" : item.isEnabled == false ? "（停用）" : ""))
                if let amount = item.currentBalance ?? item.expenseAmount {
                    Text((kind == .account ? "余额" : "支出") + " ¥" + amount.input)
                        .font(.caption.monospacedDigit()).privacySensitive()
                }
                if let hint = item.deletionHint(kind) { Text(hint).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            if writable {
                Menu {
                    Button("编辑") { draft = DirectoryDraft(item) }
                    if kind.ordered, let index = siblings.firstIndex(where: { $0.id == item.id }) {
                        if index > 0 {
                            Button("上移") { Task { await move(siblings, index, -1) } }
                        }
                        if index + 1 < siblings.count {
                            Button("下移") { Task { await move(siblings, index, 1) } }
                        }
                    }
                    if item.deletionHint(kind) == nil {
                        Button("删除", role: .destructive) { deleting = item }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                }
                .buttonStyle(.borderless)
            }
            NavigationLink {
                EntryList(model: model, ledger: ledger, link: EntryLink(kind: kind, id: item.id, name: item.name))
            } label: { Text("流水").font(.caption) }
            .fixedSize()
        }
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
