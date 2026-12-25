import SwiftUI

struct EntryRow: View {
    let item: Entry

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text(item.categoryName ?? item.transactionType.title).font(.headline)
                Text(item.accounts).font(.subheadline)
                Text(item.dateLabel).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 5) {
                AmountText(value: item.amount).font(Theme.amount)
                Text(item.transactionType.title).font(.caption)
                    .foregroundStyle(item.transactionType == .income ? Theme.action : Color.secondary)
            }
        }
        .contentShape(Rectangle())
    }
}

struct EntryList: View {
    let model: AppModel
    let ledger: Ledger
    var link: EntryLink? = nil
    var report: EntryFilter? = nil
    var caption: String? = nil
    var searching = false
    @FocusState private var focused: Bool
    @State private var keyword = ""
    @State private var filter: EntryFilter?
    @State private var detailID: String?
    @State private var recording = false
    @State private var filtering = false
    @State private var csv: SharedCSV?
    @State private var downloadedQuery: EntryQuery?
    @State private var exporting = false
    @State private var exportError: String?
    @State private var total = 0
    @Environment(\.dismiss) private var dismiss
    @State private var month = LedgerTime.calendar.dateInterval(of: .month, for: Date())!.start
    @State private var items: [Entry] = []
    @State private var next = 1
    @State private var hasMore = false
    @State private var loading = false
    @State private var error: String?
    @State private var request = UUID()

    private var scope: EntryFilter {
        var value = report ?? filter ?? EntryFilter(range: LedgerTime.calendar.dateInterval(of: .month, for: month)!)
        if searching { value.keyword = keyword }
        return value
    }

    private func query(_ page: Int) -> EntryQuery {
        link.map { EntryQuery(link: $0, page: page) } ?? scope.query(page: page)
    }

    var body: some View {
        List {
            if let link {
                Text(link.name + " · 全部日期").font(.headline)
            } else if report != nil || filter != nil {
                VStack(alignment: .leading) {
                    Text(caption ?? "已筛选").font(.headline)
                    Text(scope.dates).font(.subheadline)
                    if !searching && !scope.keyword.isEmpty { Text(scope.keyword) }
                    if report == nil { Button("返回按月查看") { filter = nil } }
                }
            } else {
                HStack {
                    monthButton(-1)
                    Spacer()
                    Text(LedgerTime.label(month, format: "yyyy 年 M 月")).font(.headline)
                    Spacer()
                    monthButton(1)
                }
                .buttonStyle(.borderless)
            }

            if link == nil {
                if report == nil && !searching {
                    Button { filtering = true } label: {
                        Label("搜索与筛选", systemImage: "line.3.horizontal.decrease.circle")
                    }
                }
                if !loading && error == nil {
                    HStack {
                        Text("共 \(total) 笔")
                        Spacer()
                        if let csv, downloadedQuery == query(1) {
                            ShareLink(item: csv, preview: SharePreview(csv.name)) {
                                Label("分享 CSV", systemImage: "square.and.arrow.up")
                            }
                        } else if exporting { ProgressView() }
                        else if query(1).canExport {
                            Button("导出 CSV") { Task { await export() } }
                        } else { Text("导出限 366 天内").font(.caption) }
                    }
                    if let exportError { Text(exportError).foregroundStyle(.red) }
                }
            }
            ForEach(items) { item in
                Button { detailID = item.id } label: { EntryRow(item: item) }
                    .buttonStyle(.plain).accessibilityIdentifier("entry." + item.id)
            }
            if loading {
                LoadingView()
            } else if let error {
                RetryView(message: error) { Task { await load(page: next) } }
            } else if items.isEmpty {
                ContentUnavailableView("没有符合条件的流水", systemImage: "calendar")
            } else if hasMore {
                Button("加载更多") { Task { await load(page: next) } }
            }
        }
        .navigationTitle(ledger.name + " · 流水")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !ledger.isArchived && model.selected == ledger {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("新增流水", systemImage: "plus") { focused = false; recording = true }
                }
            }
            if searching {
                ToolbarItem(placement: .principal) {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                        TextField("搜索备注、分类、账户", text: Binding(get: { keyword }, set: {
                            if $0.utf16.count <= 100 { keyword = $0 }
                        }))
                        .focused($focused).submitLabel(.search)
                    }
                    .font(.subheadline).padding(.horizontal, 12).frame(height: 44)
                    .modifier(GlassCapsule())
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { filtering = true } label: { Label("筛选", systemImage: "slider.horizontal.3") }
                }
            } else {
                ToolbarItem(placement: .topBarTrailing) { Button("完成") { dismiss() } }
            }
        }
        .onAppear { if searching { focused = true } }
        .navigationDestination(item: $detailID) { id in
            EntryDetail(model: model, ledger: ledger, id: id, editOnOpen: !ledger.isArchived)
        }
        .sheet(isPresented: $recording) {
            NavigationStack { EntryEditor(model: model, ledger: ledger, original: nil) }
        }
        .sheet(isPresented: $filtering) {
            EntryFilters(repository: model.repository, ledger: ledger, draft: scope) {
                if searching { keyword = $0.keyword }
                filter = $0
            }
        }
        .task(id: query(1)) {
            if searching {
                request = UUID()
                loading = true
                items = []
                do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            }
            await load(page: 1)
        }
        .onChange(of: model.changes) { Task { await load(page: 1) } }
        .refreshable { await load(page: 1) }
    }

    private func monthButton(_ offset: Int) -> some View {
        Button {
            month = LedgerTime.calendar.date(byAdding: .month, value: offset, to: month)!
        } label: {
            Image(systemName: offset < 0 ? "chevron.left" : "chevron.right")
                .frame(width: 44, height: 44)
        }
        .accessibilityLabel(offset < 0 ? "上个月" : "下个月")
    }

    private func export() async {
        let target = query(1)
        guard target.canExport, !exporting else { return }
        let token = request
        exporting = true
        exportError = nil
        defer { exporting = false }
        do {
            let result: CSVDownload = try await model.repository.authorized(
                "exports/transactions.csv", ledgerID: ledger.id, query: target.exportParameters)
            guard request == token, query(1) == target else { return }
            downloadedQuery = target
            csv = SharedCSV(data: result.bytes, name: "Kethe-\(ledger.id)-\(scope.dates).csv")
        } catch {
            if request == token { exportError = error.localizedDescription }
        }
    }

    private func load(page: Int) async {
        if page > 1 && loading { return }
        let token = UUID()
        request = token
        let target = query(page)
        loading = true
        error = nil
        if page == 1 {
            items = []
            next = 1
            hasMore = false
            csv = nil
            downloadedQuery = nil
            exportError = nil
        }
        defer { if request == token { loading = false } }
        do {
            let result = try await model.repository.entries(target, ledger: ledger)
            guard request == token, query(page) == target else { return }
            total = result.total
            let existing = Set(items.map(\.id))
            items += result.list.filter { !existing.contains($0.id) }
            next = page + 1
            hasMore = page * result.pageSize < result.total
        } catch {
            guard request == token, !Task.isCancelled else { return }
            self.error = error.localizedDescription
        }
    }
}
