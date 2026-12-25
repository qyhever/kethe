import SwiftUI

struct LedgerManager: View {
    let model: AppModel
    var openHome: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SettingsPage {
            group("可用账本", model.ledgers)
            if !model.archived.isEmpty { group("已归档", model.archived) }
        }
        .navigationTitle("账本管理")
        .toolbar {
            NavigationLink {
                LedgerEditor(model: model, item: nil, openHome: openHome)
            } label: { Label("新增", systemImage: "plus") }
        }
    }

    private func group(_ title: String, _ items: [Ledger]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            VStack(spacing: 0) {
                if items.isEmpty { ReportEmpty(title: "暂无账本") }
                ForEach(items) { item in
                    if item.id != items.first?.id { Divider() }
                    HStack(spacing: 0) {
                        Button {
                            dismiss()
                            openHome?()
                            Task { await model.select(item) }
                        } label: {
                            ReportRow(title: item.name, value: item.id == model.selected?.id ? "当前" : "") {
                                SettingsTile(icon: "book", index: items.firstIndex(of: item) ?? 0)
                            }
                        }
                        NavigationLink { LedgerEditor(model: model, item: item) } label: {
                            Image(systemName: "ellipsis").reportPill()
                        }.accessibilityLabel("编辑" + item.name).padding(.trailing, 10)
                    }
                }
            }.buttonStyle(.plain).reportCard()
        }
    }
}

private struct LedgerTemplate: Identifiable, Decodable {
    let id, name, description: String
}

private struct LedgerEditor: View {
    let model: AppModel
    let item: Ledger?
    var openHome: (() -> Void)? = nil
    @State private var templates: [LedgerTemplate] = []
    @State private var template = ""
    @State private var name = ""
    @State private var confirming = false
    @State private var busy = false
    @State private var message: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SettingsPage {
            VStack(spacing: 0) {
                LabeledContent("账本名称") {
                    TextField("最多 32 个字符", text: $name).disabled(item?.isArchived == true)
                }.settingsField()
                if item == nil {
                    Divider()
                    if templates.isEmpty {
                        Button("加载模板") { Task { await loadTemplates() } }.padding()
                    } else {
                        Picker("模板", selection: $template) {
                            ForEach(templates) { Text($0.name).tag($0.id) }
                        }.pickerStyle(.menu).settingsField()
                        Text(templates.first { $0.id == template }?.description ?? "").font(.caption).padding()
                    }
                }
            }.reportCard()
            if let message { Text(message).foregroundStyle(.red) }
            if busy { ProgressView() }
            if item?.isArchived == true {
                Button("恢复账本") { Task { await save(archive: false) } }
                    .buttonStyle(EntryActionStyle(primary: true))
            } else {
                Button("保存") { Task { await save(archive: nil) } }
                    .buttonStyle(EntryActionStyle(primary: true))
                    .disabled(!(1...32).contains(name.trimmed.count) || (item == nil && template.isEmpty))
                if item?.isDefault == false {
                    Button("归档账本", role: .destructive) { confirming = true }
                }
            }
        }
        .disabled(busy)
        .navigationTitle(item == nil ? "新建账本" : "编辑账本")
        .navigationBarBackButtonHidden(busy)
        .task {
            if let item { name = item.name } else { await loadTemplates() }
        }
        .confirmationDialog("归档后仅可查看历史，当前账本归档后将切回默认账本。",
                            isPresented: $confirming, titleVisibility: .visible) {
            Button("确认归档", role: .destructive) { Task { await save(archive: true) } }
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

    private func save(archive: Bool?) async {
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
            dismiss()
            if item == nil { openHome?() }
            await model.applyLedger(saved, created: item == nil)
        } catch { message = error.localizedDescription }
    }
}
