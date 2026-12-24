import SwiftUI

struct ManagementView: View {
    let model: AppModel

    var body: some View {
        List {
            NavigationLink("账本管理") { LedgerManager(model: model) }
            if let ledger = model.selected {
                Section("所有账本共用") {
                    NavigationLink("资金账户") {
                        DirectoryView(model: model, ledger: ledger, kind: .account)
                    }
                }
                Section(ledger.name + (ledger.isArchived ? " · 只读" : "")) {
                    ForEach([DirectoryKind.category, .member, .merchant, .project], id: \.self) { kind in
                        NavigationLink(kind.title) {
                            DirectoryView(model: model, ledger: ledger, kind: kind)
                        }
                    }
                }
                .id(ledger.id)
            }
        }
        .navigationTitle("账本与资料管理")
    }
}

private struct LedgerTemplate: Identifiable, Decodable {
    let id, name, description: String
}

private struct LedgerManager: View {
    let model: AppModel
    @State private var templates: [LedgerTemplate] = []
    @State private var template = ""
    @State private var name = ""
    @State private var editing: Ledger?
    @State private var archiving: Ledger?
    @State private var busy = false
    @State private var message: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            if let message { Text(message).foregroundStyle(.red) }
            Section(editing == nil ? "新建账本" : "修改账本名称") {
                TextField("名称（最多 32 个字符）", text: $name)
                if editing == nil {
                    if templates.isEmpty {
                        Button("加载模板") { Task { await loadTemplates() } }
                    } else {
                        Picker("模板", selection: $template) {
                            ForEach(templates) { Text($0.name).tag($0.id) }
                        }
                        Text(templates.first { $0.id == template }?.description ?? "").font(.caption)
                    }
                } else {
                    Button("取消改名") { editing = nil; name = "" }
                }
                Button(editing == nil ? "创建并切换" : "保存名称") {
                    Task { await save(editing, archive: nil) }
                }
                .disabled(!(1...32).contains(name.trimmed.count) || (editing == nil && template.isEmpty))
            }
            rows("可用账本", model.ledgers)
            rows("已归档", model.archived)
            if busy { ProgressView() }
        }
        .disabled(busy)
        .navigationTitle("账本管理")
        .task { await loadTemplates() }
        .confirmationDialog("归档后仅可查看历史，当前账本归档后将切回默认账本。",
                            isPresented: Binding(get: { archiving != nil }, set: { if !$0 { archiving = nil } }),
                            titleVisibility: .visible, presenting: archiving) { item in
            Button("确认归档", role: .destructive) { Task { await save(item, archive: true) } }
        }
    }

    private func rows(_ title: String, _ items: [Ledger]) -> some View {
        Section(title) {
            ForEach(items) { item in
                Menu {
                    Button(item.isArchived ? "查看历史" : "切换到此账本") {
                        Task { await model.select(item); dismiss() }
                    }
                    if item.isArchived {
                        Button("恢复") { Task { await save(item, archive: false) } }
                    } else {
                        Button("改名") { editing = item; name = item.name }
                        if !item.isDefault {
                            Button("归档", role: .destructive) { archiving = item }
                        }
                    }
                } label: {
                    HStack {
                        Text(item.name + (item.isDefault ? "（默认）" : ""))
                        Spacer()
                        if item.id == model.selected?.id { Image(systemName: "checkmark") }
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
        }
    }

    private func loadTemplates() async {
        guard templates.isEmpty, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            templates = try await model.repository.authorized("ledgers/templates")
            template = templates.first?.id ?? ""
            message = nil
        } catch { message = error.localizedDescription }
    }

    private func save(_ item: Ledger?, archive: Bool?) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        struct Changes: Encodable {
            let name, templateId: String?
            let isArchived: Bool?
        }
        let changes = Changes(name: archive == nil ? name.trimmed : nil,
                              templateId: item == nil ? template : nil, isArchived: archive)
        do {
            let saved: Ledger = try await model.repository.authorized(
                item.map { "ledgers/\($0.id)" } ?? "ledgers",
                body: JSONEncoder().encode(changes), method: item == nil ? "POST" : "PATCH")
            editing = nil
            name = ""
            message = nil
            await model.applyLedger(saved, created: item == nil)
        } catch { message = error.localizedDescription }
    }
}
