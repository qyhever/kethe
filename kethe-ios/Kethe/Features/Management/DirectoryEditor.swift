import SwiftUI
import WebKit

struct DirectoryEditor: View {
    let kind: DirectoryKind
    let icons: [BusinessIcon]
    let options: AccountOptions?
    let rows: [DirectoryItem]
    @State var draft: DirectoryDraft
    var showEntries: (() -> Void)? = nil
    let save: (Data) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?
    @State private var busy = false
    @State private var pickingIcon = false

    private var option: AccountOptions.Kind? {
        options?.accountTypes.first { $0.value == draft.accountType }
    }

    private var available: [BusinessIcon] {
        icons.filter { icon in
            guard icon.isEnabled else { return false }
            guard let options else { return true }
            return options.accountIcons.contains {
                $0.key == icon.iconKey && $0.supportedTypes.contains(draft.accountType)
            }
        }
    }

    var body: some View {
        Form {
            if let error { Text(error).foregroundStyle(.red) }
            if kind == .category { categoryFields }
            else {
                Section {
                    LabeledContent(kind.label + "名称") {
                        TextField("最多 \(kind.nameLimit) 个字符", text: $draft.name)
                            .multilineTextAlignment(.trailing)
                    }
                    if kind != .account { iconPicker }
                    if kind == .project {
                        dateField("开始日期", $draft.start)
                        dateField("结束日期", $draft.end)
                    }
                    if kind == .account { accountFields }
                    if kind == .account || kind == .project {
                        LabeledContent("备注") {
                            TextField("请输入", text: $draft.remark, axis: .vertical)
                                .multilineTextAlignment(.trailing)
                        }
                    }
                }.listRowBackground(Theme.surface)
                Button(busy ? "保存中…" : "保存") { Task { await submit() } }
                    .primaryFormAction()
                    .disabled(!(1...kind.nameLimit).contains(draft.name.trimmed.count)
                              || (kind == .member && draft.icon.isEmpty))
                if let showEntries { Button("查看关联流水", action: showEntries) }
            }
        }
        .settingsForm()
        .navigationTitle(editorTitle)
        .navigationBarBackButtonHidden(busy)
        .toolbar {
            if kind == .category {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            }
        }
        .onAppear {
            if draft.item == nil && draft.icon.isEmpty && kind != .account {
                draft.icon = (available.first(where: \.isDefault) ?? available.first)?.iconKey ?? ""
            }
        }
        .disabled(busy)
        .interactiveDismissDisabled(busy)
    }

    private var editorTitle: String {
        if kind == .category, let item = draft.item {
            return item.parentId == nil ? "编辑一级分类" : "编辑二级分类"
        }
        if kind == .account && draft.item == nil { return "账户信息" }
        return (draft.item == nil ? "新增" : "编辑") + kind.label
    }

    private var iconPicker: some View {
        Button { pickingIcon = true } label: {
            HStack {
                Text("图标")
                Spacer()
                if let icon = icons.first(where: { $0.iconKey == draft.icon }) {
                    DirectoryIcon(icon: icon)
                } else { Text(draft.icon.isEmpty ? "默认" : "原图标").foregroundStyle(Theme.muted) }
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.muted)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
        .sheet(isPresented: $pickingIcon) {
            ReportChoices(title: "选择图标") {
                if available.isEmpty { ReportEmpty(title: "暂无可选图标") }
                ForEach(available) { icon in
                    HStack {
                        DirectoryIcon(icon: icon).padding(.leading)
                        ReportChoice(title: icon.iconName, selected: draft.icon == icon.iconKey) {
                            draft.icon = icon.iconKey
                            pickingIcon = false
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var categoryFields: some View {
        let tree = CategoryTree(rows, kind: draft.categoryType)
        let locked = draft.item?.children?.isEmpty == false || draft.categoryType == .income
        Section {
            Picker("上级分类", selection: $draft.parent) {
                Text("无（一级分类）").tag("")
                ForEach(tree.roots.filter { $0.id != draft.item?.id }) { Text($0.name).tag($0.id) }
            }
            .disabled(locked)
            .onChange(of: draft.parent) { _, id in
                let siblings = id.isEmpty ? tree.roots : tree.node(id)?.children ?? []
                draft.sortOrder = String((siblings.compactMap(\.sortOrder).max() ?? 0) + 1)
            }
            LabeledContent("分类名称") {
                TextField("最多 12 个字符", text: $draft.name).multilineTextAlignment(.trailing)
            }
            HStack {
                if let icon = icons.first(where: { $0.iconKey == draft.icon }) { DirectoryIcon(icon: icon) }
                Picker("图标", selection: $draft.icon) {
                    if !available.contains(where: { $0.iconKey == draft.icon }) {
                        Text(draft.icon.isEmpty ? "默认" : "原图标").tag(draft.icon)
                    }
                    ForEach(available) { icon in Text(icon.iconName).tag(icon.iconKey) }
                }
            }
            LabeledContent("排序") {
                TextField("非负整数", text: $draft.sortOrder).keyboardType(.numberPad).multilineTextAlignment(.trailing)
            }
            LabeledContent("备注") {
                TextField("选填，最多 50 个字符", text: $draft.remark, axis: .vertical).multilineTextAlignment(.trailing)
            }
        } footer: {
            if locked {
                Text(draft.categoryType == .income ? "当前服务仅支持新增一级收入分类。" : "已有子分类，不能更改上级。")
            }
        }
        .listRowBackground(Theme.surface)
        Button { Task { await submit() } } label: {
            Text("保存").frame(maxWidth: .infinity, minHeight: 48)
        }.buttonStyle(EntryActionStyle(primary: true)).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
        if draft.item != nil, let showEntries { Button("查看关联流水", action: showEntries) }
    }

    @ViewBuilder private var accountFields: some View {
        let locked = draft.item?.hasTransactions == true
        if draft.item != nil {
            Picker("一级类型", selection: $draft.accountType) {
                ForEach(options?.accountTypes ?? [], id: \.value) { Text($0.label).tag($0.value) }
            }
            .disabled(locked)
            .onChange(of: draft.accountType) { _, _ in
                draft.subtype = option?.subTypes.first?.value ?? 0
                draft.icon = ""
            }
        }
        if let option {
            if !option.subTypes.isEmpty {
                Picker("账户子类型", selection: $draft.subtype) {
                    ForEach(option.subTypes, id: \.value) { Text($0.label).tag($0.value) }
                }.onChange(of: draft.subtype) { _, value in
                    draft.last4 = ""
                    draft.netWorth = value != 402
                }
            }
            if option.defaultNature == nil {
                Picker("性质", selection: $draft.nature) {
                    Text("资产").tag(1)
                    Text("负债").tag(2)
                }.disabled(locked)
            }
            let liability = (option.defaultNature ?? draft.nature) == 2
            LabeledContent(liability ? "初始欠款（元）" : "初始余额（元）") {
                TextField("0.00", text: $draft.balance).keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing).disabled(locked)
            }
            if locked { Text("任一账本已有流水，类型、性质和初始金额不可修改。").font(.caption) }
            if option.supportsInstitution {
                LabeledContent("机构名称") {
                    TextField("请输入", text: $draft.institution).multilineTextAlignment(.trailing)
                }
            }
            if option.subTypes.first(where: { $0.value == draft.subtype })?.supportsLast4 == true {
                TextField("账号后四位", text: $draft.last4).keyboardType(.numberPad)
            }
            if option.supportsCreditLimit {
                TextField("信用额度（元）", text: $draft.limit).keyboardType(.decimalPad)
            }
        }
        iconPicker
        Toggle("计入净资产", isOn: $draft.netWorth)
    }

    @ViewBuilder private func dateField(_ title: String, _ text: Binding<String>) -> some View {
        let date = Binding<Date>(
            get: { LedgerTime.parse(text.wrappedValue + "T12:00:00+08:00") ?? Date() },
            set: { text.wrappedValue = LedgerTime.label($0, format: "yyyy-MM-dd") })
        Toggle(title, isOn: Binding(get: { !text.wrappedValue.isEmpty }, set: { enabled in
            text.wrappedValue = enabled ? LedgerTime.label(Date(), format: "yyyy-MM-dd") : ""
        }))
        if !text.wrappedValue.isEmpty {
            DatePicker(title, selection: date, displayedComponents: .date)
                .environment(\.timeZone, LedgerTime.zone)
        }
    }

    private func submit() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do { try await save(draft.body(kind, icons: icons, option: option)) }
        catch { self.error = error.localizedDescription }
    }
}

struct DirectoryIcon: View {
    let icon: BusinessIcon

    var body: some View {
        let svg = icon.scene == "account" ? icon.coloredSVG : icon.svgContent
        SVGImage(content: svg.standaloneSVG)
            .id(svg)
            .frame(width: 30, height: 30)
            .allowsHitTesting(false)
            .accessibilityLabel(icon.iconName)
    }
}

extension String {
    // The catalog sanitizer strips URL attributes, including the SVG namespace.
    var standaloneSVG: String {
        guard !contains("xmlns="), let tag = range(of: "<svg") else { return self }
        return replacingCharacters(in: tag, with: #"<svg xmlns="http://www.w3.org/2000/svg""#)
    }
}

// Render catalog SVGs in image context with scripting and external requests disabled.
private struct SVGImage: UIViewRepresentable {
    let content: String

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        configuration.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.scrollView.isScrollEnabled = false
        let payload = Data(content.utf8).base64EncodedString()
        view.loadHTMLString("""
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data:">
            <body marginwidth="0" marginheight="0"><img width="30" height="30" src="data:image/svg+xml;base64,\(payload)">
            """, baseURL: nil)
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}
}
