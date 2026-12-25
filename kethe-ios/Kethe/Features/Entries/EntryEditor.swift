import SwiftUI

struct EntryEditor: View {
    let model: AppModel
    let ledger: Ledger
    let original: Entry?
    var quick = false
    var onDelete: (() -> Void)?
    @State private var validation: String?
    @State private var confirming = false
    @State private var discarding = false
    @State private var deleting = false
    @State private var editor = EntryEditorModel()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if editor.pending != nil {
                Form { verification }
            } else if let options = editor.options {
                tally(options)
            } else if let error = editor.error {
                RetryView(message: error) { Task { await load() } }
            } else { LoadingView() }
        }
        .disabled(editor.busy)
        .background(DiscardGuard(protect: editor.dirty && !editor.busy && editor.pending == nil,
                                 attempted: { discarding = true }))
        .interactiveDismissDisabled(editor.busy || editor.pending != nil || editor.dirty)
        .navigationTitle(ledger.name + (original == nil ? " · 记一笔" : " · 编辑流水"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button {
                    if editor.dirty && editor.pending == nil { discarding = true }
                    else { dismiss() }
                } label: {
                    Image(systemName: "xmark").foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 44).modifier(GlassCapsule())
                }.accessibilityLabel(editor.pending == nil ? "取消" : "关闭").disabled(editor.busy)
            }
            ToolbarItem(placement: .confirmationAction) {
                if editor.busy { ProgressView() }
                else if onDelete != nil && editor.pending == nil && editor.options != nil {
                    Button(role: .destructive) { deleting = true } label: {
                        Label("删除流水", systemImage: "trash")
                    }
                }
            }
        }
        .confirmationDialog("放弃未保存的内容？", isPresented: $discarding, titleVisibility: .visible) {
            Button("放弃修改", role: .destructive) { dismiss() }
            Button("继续编辑", role: .cancel) {}
        }
        .confirmationDialog("删除这笔流水？", isPresented: $deleting, titleVisibility: .visible) {
            Button("确认删除", role: .destructive) { onDelete?(); dismiss() }
        }
        .alert(validation ?? "", isPresented: Binding(get: { validation != nil }, set: { if !$0 { validation = nil } })) {
            Button("好", role: .cancel) {}
        }
        .alert("确认记账", isPresented: $confirming) {
            Button("取消", role: .cancel) {}
            Button("确认保存") { save(more: false, confirmed: true) }
        } message: { Text(confirmation) }
        .task { await load() }
    }

    private func save(more: Bool, confirmed: Bool = false) {
        guard editor.valid else {
            let draft = editor.draft
            if Money.cents(draft.amount) == nil { validation = "请输入有效金额" }
            else if draft.remark.utf16.count > 500 { validation = "备注最多 500 个字符" }
            else if draft.kind == .transfer { validation = "请选择不同的转出和转入账户" }
            else { validation = "请选择可用的账户和分类" }
            return
        }
        if quick && !confirmed { confirming = true; return }
        Task {
            if await editor.save(model: model, ledger: ledger, original: original, quick: quick, more: more), !more {
                dismiss()
            }
        }
    }

    private func tally(_ options: EntryOptions) -> some View {
        ScrollView {
            VStack(spacing: 12) {
                Picker("类型", selection: Binding(get: { editor.draft.kind }, set: { editor.changeKind($0) })) {
                    Text("支出").tag(EntryKind.expense)
                    Text("收入").tag(EntryKind.income)
                    if editor.cachedAt == nil { Text("转账").tag(EntryKind.transfer) }
                }.pickerStyle(.segmented).frame(minHeight: 44)
                if let error = editor.error { Text(error).foregroundStyle(.red) }
                if let notice = editor.notice { Text(notice).foregroundStyle(Theme.blue) }
                if quick && editor.cachedAt != nil {
                    Text("快捷记账需要联网核对账户，请使用首页记一笔保存离线收支。")
                } else if let date = editor.cachedAt {
                    Text("离线 · 仅可新增收支，联网后自动提交。选项更新于 \(date.formatted())").font(.footnote)
                }
                Button { editor.draft.amount = "" } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text("¥").font(.title2.bold())
                        Text(editor.draft.amount.isEmpty ? "0.00" : editor.draft.amount)
                            .font(.largeTitle.bold().monospacedDigit()).lineLimit(1).minimumScaleFactor(0.45)
                        Rectangle().fill(Theme.blue).frame(width: 2, height: 36).alignmentGuide(.firstTextBaseline) { $0.height }
                        Spacer()
                    }.frame(minHeight: 44).privacySensitive()
                }.buttonStyle(.plain).accessibilityLabel("清空").accessibilityValue(editor.draft.amount)
                if options.accounts.isEmpty || (editor.draft.kind == .transfer && options.accounts.count < 2) {
                    createButton(account: true)
                }
                if editor.draft.kind != .transfer && editor.tree.roots.isEmpty { createButton(account: false) }
                EntryFields(editor: editor, options: options, original: original)
                if editor.draft.remark.utf16.count > 500 { Text("备注最多 500 个字符").foregroundStyle(.red) }
                AmountPad(amount: $editor.draft.amount)
                HStack(spacing: 10) {
                    if original == nil && !quick {
                        Button("再记一笔") { save(more: true) }.buttonStyle(EntryActionStyle(primary: false))
                    }
                    Button(quick ? "核对" : "保存") {
                        save(more: false)
                    }.buttonStyle(EntryActionStyle(primary: true))
                }.disabled(quick && editor.cachedAt != nil)
            }.padding(.horizontal, 16).padding(.vertical, 10)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(Theme.ink).background(Theme.canvas)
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
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
            ForEach(["1","2","3","4","5","6","7","8","9",".","0","⌫"], id: \.self) { key in
                Button { press(key) } label: {
                    Text(key).font(.title2.weight(.medium)).frame(maxWidth: .infinity, minHeight: 44)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(key == "⌫" ? "退格" : key)
                .accessibilityIdentifier("amount." + key)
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
        } else if amount.count >= 7 { return }
        amount = amount == "0" ? key : amount + key
    }
}

struct EntryActionStyle: ButtonStyle {
    let primary: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.bold()).frame(maxWidth: .infinity, minHeight: 48)
            .foregroundStyle(primary ? Color.white : Theme.blue)
            .background {
                if primary {
                    Capsule().fill(LinearGradient(colors: [Color(red: 0.25, green: 0.62, blue: 1),
                                                          Color(red: 0.016, green: 0.404, blue: 0.96)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                        .shadow(color: Theme.blue.opacity(0.2), radius: 6, y: 4)
                } else { Capsule().fill(Theme.surface) }
            }
            .opacity(configuration.isPressed ? 0.65 : 1)
    }
}
