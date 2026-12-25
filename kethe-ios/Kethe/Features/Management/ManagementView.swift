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

    var icon: String {
        switch id {
        case "simple": "list.bullet"
        case "renovation": "hammer"
        case "car": "car"
        case "education": "graduationcap"
        case "business": "briefcase"
        case "pet": "pawprint"
        default: "book"
        }
    }
}

private struct LedgerEditor: View {
    let model: AppModel
    let item: Ledger?
    var openHome: (() -> Void)? = nil
    @State private var templates: [LedgerTemplate] = []
    @State private var template: LedgerTemplate?
    @State private var choosingTemplate = false
    @State private var name = ""
    @State private var confirming = false
    @State private var busy = false
    @State private var message: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SettingsPage {
            if let item {
                LabeledContent("账本名称") {
                    TextField("最多 32 个字符", text: $name).disabled(item.isArchived)
                }.settingsField().reportCard()
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    Text("账本名称").font(.subheadline.weight(.medium))
                    TextField("最多 32 个字符", text: $name)
                        .accessibilityLabel("账本名称")
                        .frame(minHeight: 44)
                    Divider()
                    Text("账本模板").font(.subheadline.weight(.medium))
                    if let template {
                        Button { choosingTemplate = true } label: {
                            HStack {
                                templateDetails(template)
                                Image(systemName: "chevron.down").foregroundStyle(Theme.muted)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    } else if !busy {
                        Button("加载模板") { Task { await loadTemplates() } }
                    }
                }.padding(16).reportCard()
            }
            if let message { Text(message).foregroundStyle(.red) }
            if busy { ProgressView() }
            if item?.isArchived == true {
                Button("恢复账本") { Task { await save(archive: false) } }
                    .buttonStyle(EntryActionStyle(primary: true))
            } else {
                Button("保存") { Task { await save(archive: nil) } }
                    .buttonStyle(EntryActionStyle(primary: true))
                    .disabled(!(1...32).contains(name.trimmed.count) || (item == nil && template == nil))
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
        .sheet(isPresented: $choosingTemplate) { templatePicker }
        .confirmationDialog("归档后仅可查看历史，当前账本归档后将切回默认账本。",
                            isPresented: $confirming, titleVisibility: .visible) {
            Button("确认归档", role: .destructive) { Task { await save(archive: true) } }
        }
    }

    private func templateDetails(_ option: LedgerTemplate) -> some View {
        HStack(spacing: 12) {
            SettingsTile(icon: option.icon)
            VStack(alignment: .leading, spacing: 4) {
                Text(option.name).foregroundStyle(Theme.ink)
                Text(option.description).font(.subheadline).foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }.multilineTextAlignment(.leading)
    }

    private var templatePicker: some View {
        NavigationStack {
            List(templates) { option in
                Button {
                    template = option
                    choosingTemplate = false
                } label: {
                    HStack {
                        templateDetails(option)
                        if template?.id == option.id {
                            Image(systemName: "checkmark").foregroundStyle(Theme.blue)
                        }
                    }.padding(.vertical, 4).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(template?.id == option.id ? .isSelected : [])
            }
            .navigationTitle("选择账本模板").navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }

    private func loadTemplates() async {
        guard templates.isEmpty, !busy else { return }
        busy = true
        defer { busy = false }
        do {
            templates = try await model.repository.authorized("ledgers/templates")
            template = templates.first { $0.id == "standard" } ?? templates.first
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
                              templateId: item == nil ? template?.id : nil, isArchived: archive)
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
