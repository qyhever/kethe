import SwiftUI

struct EntryDetail: View {
    let model: AppModel
    let ledger: Ledger
    let id: String
    var editOnOpen = false
    var deleteOnOpen = false
    @State private var openedEditor = false
    @Environment(\.dismiss) private var dismiss
    @State private var entry: Entry?
    @State private var editing: Entry?
    @State private var error: String?
    @State private var deleteAfterDismiss = false
    @State private var confirm = false
    @State private var busy = false
    @State private var checking = false

    var body: some View {
        List {
            if let error {
                RetryView(message: error) { Task { await load() } }
            }
            if let entry {
                Section(ledger.name) {
                    EntryRow(item: entry)
                    if let parent = entry.parentCategoryName { LabeledContent("一级分类", value: parent) }
                    if let member = entry.memberName { LabeledContent("成员", value: member) }
                    if let merchant = entry.merchantName { LabeledContent("商家", value: merchant) }
                    if let project = entry.expenseProjectName { LabeledContent("消费项目", value: project) }
                    if let remark = entry.remark { LabeledContent("备注", value: remark) }
                }
                if ledger.isArchived || model.selected != ledger {
                    Label("仅可查看", systemImage: "lock")
                } else if !checking && error == nil {
                    Button("编辑") { editing = entry }
                    Button("删除流水", role: .destructive) { confirm = true }
                        .confirmationDialog("删除后将同步调整账户余额，无法撤销。", isPresented: $confirm,
                                            titleVisibility: .visible) {
                            Button("确认删除", role: .destructive) { Task { await remove(entry) } }
                        }
                }
            }
            if busy { LoadingView() }
        }
        .disabled(busy)
        .interactiveDismissDisabled(busy)
        .navigationBarBackButtonHidden(busy)
        .navigationTitle("流水详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("关闭") { dismiss() }.disabled(busy) }
        .task {
            await load()
            if (editOnOpen || deleteOnOpen), !openedEditor, !ledger.isArchived, model.selected == ledger,
               !Task.isCancelled, let entry {
                openedEditor = true
                if deleteOnOpen { confirm = true } else { editing = entry }
            }
        }
        .sheet(item: $editing, onDismiss: {
            if deleteAfterDismiss, let entry {
                deleteAfterDismiss = false
                Task { await remove(entry) }
            } else if editOnOpen {
                dismiss()
            } else {
                Task { await load() }
            }
        }) { item in
            NavigationStack {
                EntryEditor(model: model, ledger: ledger, original: item,
                            onDelete: { deleteAfterDismiss = true })
            }
        }
    }

    private func load() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            entry = try await model.repository.entry(id, ledger: ledger)
            error = nil
            checking = false
        } catch APIError.server(404, _) where checking {
            await finishDeletion()
        } catch {
            self.error = (checking ? "删除结果未知，请先核对流水。\n" : "") + error.localizedDescription
        }
    }

    private func remove(_ item: Entry) async {
        guard !busy, model.selected == ledger else { return }
        busy = true
        do { try await model.requireWritable(ledger) }
        catch {
            busy = false
            self.error = error.localizedDescription
            return
        }
        do {
            try await model.repository.delete(item, ledger: ledger)
            await finishDeletion()
        } catch {
            busy = false
            if EntryError.needsCheck(error) {
                checking = true
                await load()
            } else {
                self.error = error.localizedDescription
            }
        }
        busy = false
    }

    private func finishDeletion() async {
        entry = nil
        dismiss()
        await model.entriesChanged(in: ledger)
    }
}
