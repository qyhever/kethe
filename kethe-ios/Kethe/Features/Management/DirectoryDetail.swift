import SwiftUI

struct DirectoryHero: View {
    let title: String
    var totals: AccountTotals? = nil
    var amount: Money? = nil
    var caption = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).foregroundStyle(Theme.muted)
            Text("¥ " + ((totals?.net ?? amount?.yuan)?.homeAmount ?? "—"))
                .font(.system(size: 36, weight: .bold)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.45)
            if let totals {
                HStack {
                    metric("总资产", totals.assets).foregroundStyle(Theme.blue)
                    Divider()
                    metric("总负债", totals.debt).padding(.leading, 12)
                }
            } else {
                Text(caption).font(.footnote).foregroundStyle(Theme.muted)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
            .overviewBackground().privacySensitive()
    }

    private func metric(_ label: String, _ amount: Decimal) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.footnote).foregroundStyle(Theme.muted)
            Text("¥ " + amount.homeAmount).bold().lineLimit(1).minimumScaleFactor(0.5)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct DirectoryForm: View {
    let model: AppModel
    let ledger: Ledger
    let kind: DirectoryKind
    let icons: [BusinessIcon]
    let options: AccountOptions?
    let initial: DirectoryDraft
    var close: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss
    @State private var linked = false
    @State private var removing = false
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        DirectoryEditor(kind: kind, icons: icons, options: options, rows: [], draft: initial,
                        showEntries: kind == .merchant && initial.item != nil ? { linked = true } : nil) { data in
            guard !busy else { return }
            busy = true
            defer { busy = false }
            try await validate()
            try await model.repository.saveDirectory(kind, ledger: ledger, id: initial.item?.id, body: data)
            if let close { close() } else { dismiss() }
            await model.entriesChanged(in: ledger)
        }
        .navigationDestination(isPresented: $linked) {
            if let item = initial.item {
                EntryList(model: model, ledger: ledger, link: EntryLink(kind: kind, id: item.id, name: item.name))
            }
        }
        .disabled(busy)
        .toolbar {
            if kind == .member, let item = initial.item {
                Button("删除成员", systemImage: "trash") { removing = true }.disabled(busy)
                    .confirmationDialog("确认删除“\(item.name)”？", isPresented: $removing, titleVisibility: .visible) {
                        Button("删除成员", role: .destructive) { Task { await remove(item) } }
                    }
            }
        }
        .alert("删除失败", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("好") {}
        } message: { Text(error ?? "") }
    }

    private func validate() async throws {
        guard model.selected == ledger else { throw EntryError.readOnly }
        if kind != .account { try await model.requireWritable(ledger) }
    }

    private func remove(_ item: DirectoryItem) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await validate()
            _ = try await model.repository.removeDirectory(kind, ledger: ledger, item: item)
            dismiss()
            await model.entriesChanged(in: ledger)
        } catch { self.error = error.localizedDescription }
    }
}

struct DirectoryDetail: View {
    let model: AppModel
    let ledger: Ledger
    let kind: DirectoryKind
    let original: DirectoryItem
    let icons: [BusinessIcon]
    let options: AccountOptions?
    @Environment(\.dismiss) private var dismiss
    @State private var refreshed: DirectoryItem?
    @State private var shares: ProjectCategories?
    @State private var error: String?
    @State private var busy = false
    private enum Action { case changeStatus, delete }
    @State private var confirmation: Action?

    private var actionTitle: String {
        confirmation == .delete ? "删除" + kind.label : statusAction
    }

    private var item: DirectoryItem { refreshed ?? original }
    private var writable: Bool {
        refreshed != nil && model.selected == ledger && (kind == .account || !ledger.isArchived)
    }
    private var statusAction: String {
        if kind == .account { return item.isEnabled == false ? "启用账户" : "停用账户" }
        return item.isArchived == true ? "恢复项目" : "归档项目"
    }

    var body: some View {
        SettingsPage {
            if busy { ProgressView() }
            if let error { RetryView(message: error) { Task { await load() } } }
            if kind == .account { account } else { project }
        }
        .navigationTitle(kind.label + "详情")
        .toolbar {
            if writable && kind == .project {
                NavigationLink { editor } label: { Label("编辑", systemImage: "pencil") }
            }
        }
        .disabled(busy)
        .task(id: model.changes) { await load() }
        .confirmationDialog("确认\(actionTitle)“\(item.name)”？",
                            isPresented: Binding(get: { confirmation != nil }, set: { if !$0 { confirmation = nil } }),
                            titleVisibility: .visible, presenting: confirmation) { action in
            Button(actionTitle, role: .destructive) { Task { await change(action) } }
        }
    }

    private var editor: some View {
        DirectoryForm(model: model, ledger: ledger, kind: kind, icons: icons, options: options,
                      initial: DirectoryDraft(item))
    }

    private var entries: some View {
        SettingsLink(title: kind.label + "流水", icon: "list.bullet.rectangle", index: 1, value: "查看全部") {
            EntryList(model: model, ledger: ledger, link: EntryLink(kind: kind, id: item.id, name: item.name))
        }.reportCard()
    }

    @ViewBuilder private var account: some View {
        let debt = item.accountNature == 2
        DirectoryHero(title: item.name, amount: debt ? item.outstandingDebt : item.currentBalance,
                      caption: debt ? "当前欠款" : "账户余额")
        Text("账户信息").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
        VStack(spacing: 0) {
            LabeledContent("账户性质", value: debt ? "负债" : "资产").settingsField()
            Divider()
            LabeledContent("状态", value: item.isEnabled == false ? "已停用" : "使用中").settingsField()
        }.reportCard()
        if writable {
            VStack(spacing: 0) {
                NavigationLink { editor } label: { ReportRow(title: "编辑账户", value: "") { EmptyView() } }
                Divider()
                Button { confirmation = .changeStatus } label: {
                    ReportRow(title: statusAction, value: "") { EmptyView() }
                }
                Divider()
                deleteButton
            }.buttonStyle(.plain).reportCard()
        }
        entries
    }

    @ViewBuilder private var project: some View {
        DirectoryHero(title: item.name, amount: shares?.expenseAmount ?? item.expenseAmount, caption: "累计支出")
        entries
        Text("分类费用占比").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
        if let shares {
            VStack(spacing: 0) {
                if shares.list.isEmpty { ReportEmpty(title: "暂无支出") }
                ForEach(shares.list.indices, id: \.self) { index in
                    let row = shares.list[index]
                    if index > 0 { Divider() }
                    HStack {
                        SettingsTile(icon: "folder", index: index)
                        LabeledContent(row.name, value: row.percentage.formatted() + "%")
                    }.padding(12)
                }
            }.reportCard()
        }
        if writable {
            Button(statusAction) { confirmation = .changeStatus }.buttonStyle(EntryActionStyle(primary: false))
            if item.deletionHint(kind) == nil { deleteButton.reportCard() }
        }
    }

    @ViewBuilder private var deleteButton: some View {
        if let hint = item.deletionHint(kind) {
            Text(hint).font(.footnote).foregroundStyle(Theme.muted).padding()
        } else {
            Button { confirmation = .delete } label: {
                ReportRow(title: "删除" + kind.label, value: "") { EmptyView() }
            }.foregroundStyle(.red)
        }
    }

    private func load() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        error = nil
        shares = nil
        refreshed = nil
        do {
            let path = kind.rawValue + "/" + original.id
            let latest: DirectoryItem = try await model.repository.authorized(path, ledgerID: kind.scope(ledger))
            guard latest.id == original.id, !Task.isCancelled else { throw APIError.invalidResponse }
            refreshed = latest
            if kind == .project {
                shares = try await model.repository.authorized(path + "/categories", ledgerID: ledger.id) as ProjectCategories
            }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func change(_ action: Action) async {
        guard writable, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            if kind != .account { try await model.requireWritable(ledger) }
            if action == .delete {
                _ = try await model.repository.removeDirectory(kind, ledger: ledger, item: item)
            } else {
                let fields = kind == .account ? ["isEnabled": item.isEnabled == false] : ["isArchived": item.isArchived != true]
                try await model.repository.saveDirectory(kind, ledger: ledger, id: item.id,
                                                         body: JSONEncoder().encode(fields))
            }
            dismiss()
            await model.entriesChanged(in: ledger)
        } catch { self.error = error.localizedDescription }
    }
}
