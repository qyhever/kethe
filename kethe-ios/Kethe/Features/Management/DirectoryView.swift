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

    private var writable: Bool {
        model.selected == ledger && (kind == .account || !ledger.isArchived)
    }

    var body: some View {
        List {
            if let error { RetryView(message: error) { Task { await load() } } }
            if let notice { Text(notice).foregroundStyle(.secondary) }
            if busy { LoadingView() }
            if kind == .account { Text("所有账本共用余额。关联流水仅显示“\(ledger.name)”。").font(.footnote) }
            if !writable { Label("归档账本仅可查看", systemImage: "lock") }
            if ready && rows.isEmpty { ContentUnavailableView("暂无\(kind.title)", systemImage: "tray") }
            if kind == .category {
                categories(.expense)
                categories(.income)
            } else {
                let items = byName ? rows.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending } : rows
                ForEach(items) { item in row(item, siblings: items) }
            }
        }
        .navigationTitle(kind.title)
        .toolbar {
            if !kind.ordered {
                Button(byName ? "默认排序" : "按名称排序") { byName.toggle() }
            }
            if writable {
                Button("新增", systemImage: "plus") { draft = DirectoryDraft() }
                    .disabled(!ready || busy)
            }
        }
        .disabled(busy)
        .task(id: model.changes) { await load() }
        .refreshable { await load() }
        .sheet(item: $draft) { initial in
            NavigationStack {
                DirectoryEditor(kind: kind, icons: icons, options: options, rows: rows, draft: initial) { data in
                    guard writable else { throw EntryError.readOnly }
                    if kind != .account { try await model.requireWritable(ledger) }
                    try await model.repository.saveDirectory(kind, ledger: ledger, id: initial.item?.id, body: data)
                    draft = nil
                    await refreshAfterWrite()
                }
            }
        }
        .confirmationDialog(kind == .category
            ? "默认、已有流水或包含子分类的分类将被停用，子分类也会停用。其他分类将删除。"
            : "确定删除“\(deleting?.name ?? "")”？此操作无法撤销。",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            titleVisibility: .visible, presenting: deleting) { item in
                Button("确认删除", role: .destructive) { Task { await remove(item) } }
            }
    }

    private func categories(_ type: EntryKind) -> some View {
        let parents = rows.filter { $0.categoryType == type }
        return Section(type.title) {
            ForEach(parents) { item in
                row(item, siblings: parents)
                let children = item.children ?? []
                ForEach(children) { child in row(child, siblings: children).padding(.leading, 24) }
            }
        }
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
        if model.selected == ledger { await model.entriesChanged(in: ledger) }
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
