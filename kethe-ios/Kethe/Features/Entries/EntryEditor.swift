import SwiftUI

struct EntryEditor: View {
    let model: AppModel
    let ledger: Ledger
    let original: Entry?
    var quick = false
    @State private var confirming = false
    @State private var editor = EntryEditorModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            if editor.pending != nil {
                verification
            } else if let options = editor.options {
                if let error = editor.error { Text(error).foregroundStyle(.red) }
                if quick && editor.cachedAt != nil {
                    Text("快捷记账需要联网核对账户，请使用首页记一笔保存离线收支。")
                } else if let date = editor.cachedAt {
                    Text("离线 · 仅可新增收支，联网后自动提交。选项更新于 \(date.formatted())")
                        .font(.footnote)
                }
                fields(options)
            } else if let error = editor.error {
                RetryView(message: error) { Task { await load() } }
            } else {
                LoadingView()
            }
        }
        .disabled(editor.busy)
        .interactiveDismissDisabled(editor.busy || editor.pending != nil)
        .navigationTitle(original == nil ? "记一笔" : "编辑流水")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(editor.pending == nil ? "取消" : "关闭") { dismiss() }.disabled(editor.busy)
            }
            ToolbarItem(placement: .confirmationAction) {
                if editor.busy {
                    ProgressView()
                } else if editor.pending == nil {
                    Button(quick ? "核对" : "保存") {
                        if quick { confirming = true; return }
                        Task {
                            if await editor.save(model: model, ledger: ledger, original: original) { dismiss() }
                        }
                    }
                    .disabled(!editor.valid || (quick && editor.cachedAt != nil))
                }
            }
        }
        .alert("确认记账", isPresented: $confirming) {
            Button("取消", role: .cancel) {}
            Button("确认保存") {
                Task {
                    if await editor.save(model: model, ledger: ledger, original: original, quick: true) {
                        dismiss()
                    }
                }
            }
        } message: {
            Text(confirmation)
        }
        .task { await load() }
    }

    private var confirmation: String {
        let draft = editor.draft
        func name(_ id: String) -> String {
            editor.options?.accounts.first { $0.id == id }?.name ?? "账户不可用"
        }
        let target = draft.kind == .transfer ? " → \(name(draft.targetAccountId))" : ""
        return "\(ledger.name)\n\(name(draft.accountId))\(target)\n\(draft.kind.title) ¥\(draft.amount)"
    }

    private func load() async {
        await editor.load(model.repository, ledger: ledger, original: original)
    }

    @ViewBuilder
    private func fields(_ options: EntryOptions) -> some View {
        Section(ledger.name) {
            Picker("类型", selection: Binding(get: { editor.draft.kind }, set: { kind in
                editor.draft.kind = kind
                editor.draft.categoryId = ""
                editor.categoryName = ""
            })) {
                Text("支出").tag(EntryKind.expense)
                Text("收入").tag(EntryKind.income)
                if editor.cachedAt == nil { Text("转账").tag(EntryKind.transfer) }
            }
            .pickerStyle(.segmented)
            AmountPad(amount: $editor.draft.amount)
        }
        Section {
            if options.accounts.isEmpty {
                createButton(account: true)
            } else {
                Picker(editor.draft.kind == .transfer ? "转出账户" : "账户", selection: $editor.draft.accountId) {
                    if !options.accounts.contains(where: { $0.id == editor.draft.accountId }) {
                        Text("原账户不可用，请重选").tag(editor.draft.accountId)
                    }
                    ForEach(options.accounts) { item in
                        Text("\(item.name) · ¥\(item.currentBalance.input)").tag(item.id)
                    }
                }
            }
        }
        Section {
            if editor.draft.kind == .transfer {
                let targets = options.accounts.filter { $0.id != editor.draft.accountId }
                Picker("转入账户", selection: $editor.draft.targetAccountId) {
                    if !targets.contains(where: { $0.id == editor.draft.targetAccountId }) {
                        Text("请选择其他账户").tag(editor.draft.targetAccountId)
                    }
                    ForEach(targets) { item in
                        Text("\(item.name) · ¥\(item.currentBalance.input)").tag(item.id)
                    }
                }
                if options.accounts.count == 1 { createButton(account: true) }
            } else if editor.categories.isEmpty {
                createButton(account: false)
            } else {
                Picker("分类", selection: $editor.draft.categoryId) {
                    if !editor.categories.contains(where: { $0.id == editor.draft.categoryId }) {
                        Text(editor.draft.categoryId.isEmpty ? "请选择" : "原分类不可用，请重选")
                            .tag(editor.draft.categoryId)
                    }
                    ForEach(editor.categories) { item in Text(item.name).tag(item.id) }
                }
                .accessibilityIdentifier("entry.category")
            }
        }
        Section("北京时间") {
            Toggle("只记日期", isOn: $editor.draft.dateOnly)
            DatePicker("交易时间", selection: $editor.draft.date,
                       displayedComponents: editor.draft.dateOnly ? [.date] : [.date, .hourAndMinute])
                .environment(\.calendar, LedgerTime.calendar)
                .environment(\.timeZone, LedgerTime.zone)
        }
        Section {
            if editor.draft.kind != .transfer {
                choice("成员", $editor.draft.memberId, options.members, original?.memberId, original?.memberName)
            }
            if editor.draft.kind == .expense {
                choice("商家", $editor.draft.merchantId, options.merchants, original?.merchantId, original?.merchantName)
                choice("消费项目", $editor.draft.expenseProjectId, options.projects,
                       original?.expenseProjectId, original?.expenseProjectName)
            }
            TextField("备注", text: $editor.draft.remark, axis: .vertical)
            if editor.draft.remark.utf16.count > 500 {
                Text("备注最多 500 个字符").foregroundStyle(.red)
            }
        }
    }

    private func choice(_ title: String, _ selection: Binding<String?>, _ choices: [Choice],
                        _ originalID: String?, _ originalName: String?) -> some View {
        Picker(title, selection: selection) {
            Text("无").tag(nil as String?)
            ForEach(choices) { item in Text(item.name).tag(Optional(item.id)) }
            if let originalID, !choices.contains(where: { $0.id == originalID }) {
                Text((originalName ?? title) + "（原关联）").tag(Optional(originalID))
            }
        }
    }

    private func createButton(account: Bool) -> some View {
        let name = account ? $editor.accountName : $editor.categoryName
        return VStack(alignment: .leading) {
            TextField(account ? "现金账户名称" : "分类名称", text: name)
            Button(account ? "创建现金账户（初始余额为零）" : "创建\(editor.draft.kind.title)分类") {
                Task { await editor.create(account: account, model: model, ledger: ledger) }
            }
            .disabled(editor.cachedAt != nil || !(1...(account ? 50 : 12)).contains(name.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).utf16.count))
        }
    }

    @ViewBuilder private var verification: some View {
        Section("保存结果未知") {
            Text("请先核对服务端流水，避免重复记账。当前表单仍保留。")
            if let error = editor.error { Text(error).foregroundStyle(.red) }
            Button("重新查询") {
                Task { await editor.check(model: model, ledger: ledger, original: original) }
            }
        }
        if let candidates = editor.candidates {
            Section(original == nil ? "同一分钟、同账户、同类型及金额共 \(editor.count) 笔" : "服务端当前记录") {
                ForEach(candidates) { item in
                    VStack(alignment: .leading) {
                        EntryRow(item: item)
                        Text([item.memberName, item.merchantName, item.expenseProjectName, item.remark]
                            .compactMap { $0 }.joined(separator: " · ")).font(.caption)
                    }
                }
                if editor.count > candidates.count { Text("仅显示前 30 笔，请到全部流水核对。") }
                Button("已入账，关闭表单") { dismiss() }
                Button("确认未入账，返回编辑") { editor.resumeEditing() }
            }
        }
    }
}

private struct AmountPad: View {
    @Binding var amount: String

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("¥ " + (amount.isEmpty ? "0.00" : amount))
                    .font(Theme.heading.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.45)
                    .privacySensitive()
                Spacer()
                Button("清空") { amount = "" }.buttonStyle(.borderless)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3)) {
                ForEach(["1","2","3","4","5","6","7","8","9",".","0","⌫"], id: \.self) { key in
                    Button { press(key) } label: {
                        Text(key).font(Theme.amount).frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(key == "⌫" ? "退格" : key)
                    .accessibilityIdentifier("amount." + key)
                }
            }
        }
    }

    private func press(_ key: String) {
        if key == "⌫" {
            if !amount.isEmpty { amount.removeLast() }
            return
        }
        if key == "." {
            if !amount.contains(".") { amount = amount.isEmpty ? "0." : amount + "." }
            return
        }
        if let dot = amount.firstIndex(of: ".") {
            guard amount[dot...].count <= 2 else { return }
        } else if amount.count >= 17 { return }
        amount = amount == "0" ? key : amount + key
    }
}
