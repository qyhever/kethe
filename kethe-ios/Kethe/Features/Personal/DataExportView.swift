import SwiftUI

struct DataExportView: View {
    let model: AppModel
    @State private var ledger: Ledger
    @State private var filter: EntryFilter
    @State private var format = ExportFormat.xlsx
    @State private var filtering = false
    @State private var choices: EntryOptions?
    @State private var preview: Preview?
    @State private var retry = 0
    @State private var task: Task<Void, Never>?
    @State private var error: String?
    @State private var share: Share?

    private struct Request: Equatable {
        let ledger: Ledger
        let query: EntryQuery
        let retry: Int
    }

    private struct Preview {
        let request: Request
        let total: Int
    }

    private struct Share: Identifiable {
        let file: ExportFile
        let id: URL
    }

    init(model: AppModel, ledger: Ledger, scope: EntryFilter? = nil) {
        self.model = model
        _ledger = State(initialValue: ledger)
        var defaults = EntryFilter()
        defaults.select(.month)
        _filter = State(initialValue: scope ?? defaults)
    }

    private var request: Request { Request(ledger: ledger, query: filter.query(page: 1), retry: retry) }
    private var total: Int? { preview?.request == request ? preview?.total : nil }
    private var issue: String? {
        if filter.start == nil || filter.end == nil { return "请选择开始和结束日期" }
        if !filter.valid { return "请检查日期和金额范围" }
        if !request.query.canExport { return "单次最多导出 366 天" }
        if total == 0 { return "当前条件下暂无流水" }
        if let total, total > 50000 { return "超过 50000 笔，请缩小范围" }
        return nil
    }

    var body: some View {
        SettingsPage {
            range
            filters
            formats
            Label("文件包含个人财务数据，请妥善保管。", systemImage: "checkmark.shield")
                .font(.footnote).foregroundStyle(Theme.muted)
        }
        .disabled(task != nil)
        .navigationTitle("数据导出")
        .environment(\.timeZone, LedgerTime.zone)
        .environment(\.calendar, LedgerTime.calendar)
        .safeAreaInset(edge: .bottom) { actions }
        .fullScreenCover(isPresented: $filtering) {
            EntryFilters(repository: model.repository, ledger: ledger, draft: filter, advancedOnly: true) { value, options in
                filter = value
                choices = options ?? choices
            } cancel: { filtering = false }
        }
        .sheet(item: $share) { item in
            ActivitySheet(url: item.id).id(item.file.id)
        }
        .task(id: request) { await refresh(request) }
        .task(id: ledger.id) {
            guard !filter.categories.isEmpty else { return }
            let loaded = try? await model.repository.options(ledger, includeDisabled: true)
            if !Task.isCancelled { choices = loaded }
        }
        .onDisappear { task?.cancel() }
    }

    private var range: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("选择账本", systemImage: "book")
                Spacer()
                Picker("选择账本", selection: Binding(get: { ledger }, set: { next in
                    guard ledger != next else { return }
                    ledger = next
                    filter.clearAdvanced()
                    filter.keyword = ""
                    choices = nil
                })) {
                    ForEach(model.ledgers + model.archived) { item in
                        Text(item.name + (item.isArchived ? "（已归档）" : "")).tag(item)
                    }
                }.pickerStyle(.menu).labelsHidden()
            }
            Divider()
            HStack {
                ForEach([EntryPeriod.month, .lastMonth, .year, .lastYear], id: \.self) { period in
                    Button(period == .year ? "今年" : period.rawValue) { filter.select(period) }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(filter.period == period ? Theme.blue : Theme.ink)
                        .background(filter.period == period ? Theme.blue.opacity(0.1) : Theme.canvas,
                                    in: RoundedRectangle(cornerRadius: 12))
                }
            }.font(.subheadline)
            ViewThatFits {
                HStack { date(false); Spacer(); Text("至"); Spacer(); date(true) }
                VStack { date(false); date(true) }
            }
        }.padding(15).reportCard()
    }

    private func date(_ end: Bool) -> some View {
        let current = end ? filter.end?.addingTimeInterval(-1) : filter.start
        let label = end ? "结束日期" : "开始日期"
        return Group {
            if let current {
                DatePicker(label, selection: Binding(get: { current }, set: { value in
                    filter.period = .custom
                    let day = LedgerTime.calendar.dateInterval(of: .day, for: value)
                    if end { filter.end = day?.end } else { filter.start = day?.start }
                }), displayedComponents: .date).labelsHidden()
            } else {
                Button(label) {
                    filter.period = .custom
                    let day = LedgerTime.calendar.dateInterval(of: .day, for: Date())
                    if end { filter.end = day?.end } else { filter.start = day?.start }
                }
            }
        }
    }

    private var filters: some View {
        VStack(spacing: 12) {
            Picker("流水类型", selection: Binding(get: { filter.kind }, set: { kind in
                filter.changeKind(kind, using: choices?.categories)
            })) {
                ForEach(EntryFilter.kinds, id: \.self) { kind in
                    Text(kind?.title ?? "全部").tag(kind)
                }
            }.pickerStyle(.segmented).disabled(!filter.categories.isEmpty && choices == nil)
            Button { filtering = true } label: {
                HStack {
                    Label("更多筛选", systemImage: "slider.horizontal.3")
                    Spacer()
                    Text(filter.advancedCount == 0 ? "不限" : "已选 \(filter.advancedCount) 项").foregroundStyle(Theme.muted)
                    Image(systemName: "chevron.right")
                }.frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain)
            TextField("搜索备注、分类、账户", text: Binding(get: { filter.keyword }, set: {
                if $0.utf16.count <= 100 { filter.keyword = $0 }
            })).textFieldStyle(.roundedBorder)
        }.padding(15).reportCard()
    }

    private var formats: some View {
        VStack(spacing: 0) {
            ForEach(ExportFormat.allCases, id: \.self) { value in
                if value == .csv { Divider() }
                Button { format = value } label: {
                    HStack(spacing: 12) {
                        Image(systemName: value == .xlsx ? "tablecells" : "doc.text")
                            .font(.title2).foregroundStyle(value == .xlsx ? Color.green : Theme.blue)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(value == .xlsx ? "Excel (.xlsx)" : "CSV (.csv)").bold()
                            Text(value == .xlsx ? "适合查看、编辑和统计分析" : "适合数据迁移和其他工具导入")
                                .font(.footnote).foregroundStyle(Theme.muted)
                        }
                        Spacer()
                        Image(systemName: format == value ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(format == value ? Theme.blue : Theme.muted)
                    }.padding(15).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(format == value ? .isSelected : [])
            }
        }.reportCard()
    }

    private var actions: some View {
        VStack(spacing: 8) {
            if let task {
                ProgressView("正在生成文件…")
                Button("取消导出") { task.cancel() }.frame(minHeight: 44)
            } else {
                if let issue { Text(issue) }
                else if let error {
                    Text(error).foregroundStyle(.red)
                    if total == nil { Button("重新查询") { retry += 1 } }
                } else if let total { Text("共 \(total) 笔流水") }
                else { ProgressView("正在统计流水…") }
                Button { task = Task { await generate() } } label: {
                    Label("导出数据", systemImage: "arrow.down.to.line").font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
                    .disabled(issue != nil || total == nil)
                    .accessibilityIdentifier("export.generate")
            }
        }.font(.subheadline).padding(.horizontal, 16).padding(.vertical, 8).background(.regularMaterial)
    }

    private func refresh(_ target: Request) async {
        preview = nil
        error = nil
        guard target.query.canExport, filter.valid else { return }
        do {
            try await Task.sleep(for: .milliseconds(300))
            let count = try await model.repository.exportCount(target.query, ledger: target.ledger)
            if !Task.isCancelled { preview = Preview(request: target, total: count) }
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    private func generate() async {
        defer { task = nil }
        error = nil
        do {
            let name = try format.filename(ledger: ledger, filter: filter)
            let file = try await model.repository.downloadEntries(request.query, ledger: ledger, format: format)
            try Task.checkCancellation()
            share = Share(file: file, id: try file.rename(name))
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}

private struct ActivitySheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
