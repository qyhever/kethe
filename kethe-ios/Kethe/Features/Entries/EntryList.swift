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
    @State private var applied: EntryFilter?
    @State private var initialYear = EntryPeriod.year.interval(at: Date())!
    @State private var options: EntryOptions?
    @State private var detailID: String?
    @State private var editTarget: EntryEditTarget?
    @State private var deleteTarget: Entry?
    @State private var deleting = false
    @State private var deleteError: String?
    @State private var recording = false
    @State private var filtering = false
    @State private var csv: SharedCSV?
    @State private var downloadedQuery: EntryQuery?
    @State private var exporting = false
    @State private var exportError: String?
    @State private var total = 0
    @State private var items: [Entry] = []
    @State private var summaries: [EntryPage.Year] = []
    @State private var collapsedYears = Set<String>()
    @State private var collapsedMonths = Set<String>()
    @State private var next = 1
    @State private var hasMore = false
    @State private var loading = false
    @State private var error: String?
    @State private var request = UUID()
    @State private var revision = UUID()
    @State private var loaded: Request?
    @State private var didFocus = false

    private struct Request: Equatable {
        let query: EntryQuery
        let changes, revision: UUID
    }

    private var scope: EntryFilter {
        if let applied { return applied }
        if let report { return report }
        if let link { return EntryFilter(link: link) }
        var value = EntryFilter(range: initialYear)
        value.period = .year
        return value
    }

    private var current: Request {
        Request(query: scope.query(page: 1), changes: model.changes, revision: revision)
    }

    private var writable: Bool { !ledger.isArchived && model.selected == ledger }

    var body: some View {
        VStack(spacing: 0) {
            types.padding(.horizontal, 16).padding(.vertical, 10)
            results.disabled(deleting)
        }
        .background(Theme.canvas)
        .navigationTitle(searching ? "" : ledger.name + " · 流水")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { controls }
        .onAppear {
            if searching && !didFocus { didFocus = true; focused = true }
        }
        .sheet(item: $editTarget) { target in
            NavigationStack {
                EntryDetail(model: model, ledger: target.ledger, id: target.id, editOnOpen: true)
            }
        }
        .navigationDestination(item: $detailID) { id in
            EntryDetail(model: model, ledger: ledger, id: id)
        }
        .alert(item: $deleteTarget) { item in
            Alert(title: Text("删除流水？"),
                  message: Text("删除后将同步调整账户余额，无法撤销。"),
                  primaryButton: .destructive(Text("确认删除")) { Task { await remove(item) } },
                  secondaryButton: .cancel(Text("取消")))
        }
        .alert("删除流水", isPresented: Binding(
            get: { deleteError != nil }, set: { if !$0 { deleteError = nil } }
        )) { Button("好", role: .cancel) {} } message: { Text(deleteError ?? "") }
        .sheet(isPresented: $recording) {
            NavigationStack { EntryEditor(model: model, ledger: ledger, original: nil) }
        }
        .fullScreenCover(isPresented: $filtering) {
            EntryFilters(repository: model.repository, ledger: ledger, draft: scope) { value, choices in
                applied = value
                options = choices ?? options
                revision = UUID()
            } cancel: { showFilters(false) }
        }
        .task(id: current) {
            guard loaded != current else { return }
            if searching && loaded?.query != current.query {
                request = UUID()
                loading = true
                items = []
                loaded = nil
                do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
            }
            await load(page: 1)
        }
        .task {
            if !scope.categories.isEmpty && options == nil {
                options = try? await model.repository.options(ledger, includeDisabled: true)
            }
        }
    }

    private func showFilters(_ show: Bool) {
        focused = false
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { filtering = show }
    }

    @ToolbarContentBuilder private var controls: some ToolbarContent {
        if searching {
            ToolbarItem(placement: .principal) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                    TextField("搜索备注、分类、账户", text: Binding(get: { scope.keyword }, set: { text in
                        guard text.utf16.count <= 100 else { return }
                        var value = scope
                        value.keyword = text
                        applied = value
                    }))
                    .focused($focused).submitLabel(.search)
                }
                .font(.subheadline).padding(.horizontal, 12).frame(height: 44)
                .modifier(GlassCapsule())
            }
        } else {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    EntryList(model: model, ledger: ledger, report: scope, caption: caption, searching: true)
                } label: { Label("搜索", systemImage: "magnifyingglass") }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { showFilters(true) } label: { Label("筛选", systemImage: "slider.horizontal.3") }
        }
        if !searching && writable {
            ToolbarItem(placement: .topBarTrailing) {
                Button("新增流水", systemImage: "plus") { recording = true }
            }
        }
    }

    private var types: some View {
        HStack(spacing: 0) {
            ForEach(EntryFilter.kinds, id: \.self) { kind in
                let active = kind == scope.kind
                Button {
                    var value = scope
                    value.changeKind(kind, using: options?.categories)
                    applied = value
                } label: {
                    Text(kind?.title ?? "全部").font(.subheadline.weight(active ? .semibold : .regular))
                        .foregroundStyle(active ? Theme.ink : Theme.muted)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background {
                            if active { Capsule().fill(Theme.surface).shadow(color: .black.opacity(0.08), radius: 3) }
                        }
                        .contentShape(Rectangle())
                }
                .disabled(options == nil && !scope.categories.isEmpty && kind != nil && kind != .transfer)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }.padding(3).background(Theme.muted.opacity(0.12), in: Capsule())
    }

    private var summary: String {
        var labels = FilterField.allCases.compactMap { $0.summary(scope, options: options) }
        if applied == nil, let name = link?.name ?? caption, !labels.isEmpty { labels = [name] }
        if !scope.minimum.isEmpty || !scope.maximum.isEmpty {
            labels.append("¥ " + (scope.minimum.isEmpty ? "0" : scope.minimum) + " – " +
                          (scope.maximum.isEmpty ? "不限" : scope.maximum))
        }
        return labels.joined(separator: " · ")
    }

    private var results: some View {
        List {
            if applied == nil, let caption, summary.isEmpty, caption != summaries.first?.months.first?.month {
                Text(caption).font(.headline).listRowBackground(Color.clear)
            }
            if !summary.isEmpty {
                Button {
                    var value = scope
                    value.categories = []
                    value.members = []
                    value.accounts = []
                    value.projects = []
                    value.merchants = []
                    value.minimum = ""
                    value.maximum = ""
                    applied = value
                } label: {
                    Text(summary + "  ×").font(.footnote).foregroundStyle(Theme.blue)
                        .padding(.horizontal, 13).padding(.vertical, 9).modifier(GlassCapsule())
                }
                .buttonStyle(.plain).accessibilityHint("清除关联资料和金额条件")
                .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            }
            ForEach(years, id: \.key) { year in
                let totals = summaries.first { $0.year == year.key }
                Section {
                    disclosure(year.key, collapsed: $collapsedYears) {
                        Text(year.key == "未知年份" ? year.key : year.key + "年").font(.title2.bold())
                        Spacer()
                        Text("结余 " + amount(totals?.balance)).font(.headline)
                    }
                    .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                }
                if !collapsedYears.contains(year.key) {
                    ForEach(year.value, id: \.key) { month in
                        monthSection(month.key, days: month.value,
                                     totals: totals?.months.first { $0.month == month.key })
                    }
                }
            }
            if loading { LoadingView() }
            else if let error { RetryView(message: error) { Task { await load(page: next) } } }
            else {
                if items.isEmpty {
                    ContentUnavailableView("没有符合条件的流水", systemImage: "calendar")
                } else if hasMore {
                    Button("加载更多") { Task { await load(page: next) } }
                }
                footer
            }
        }
        .listStyle(.insetGrouped).listSectionSpacing(12).scrollContentBackground(.hidden)
        .contentMargins(.top, 8, for: .scrollContent)
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await load(page: 1) }
        .id(revision)
    }

    private typealias MonthGroup = (key: String, value: [RecentDay])

    private var years: [(key: String, value: [MonthGroup])] {
        let months = Dictionary(grouping: RecentDay.groups(items, limit: .max)) { day in
            day.id.map { LedgerTime.label($0, format: "yyyy-MM") } ?? "未知月份"
        }.sorted { $0.key > $1.key }
        return Dictionary(grouping: months) { month in
            month.key == "未知月份" ? "未知年份" : String(month.key.prefix(4))
        }.sorted { $0.key > $1.key }
    }

    private func amount(_ money: Money?) -> String {
        money.map { "¥ " + $0.yuan.homeAmount } ?? "—"
    }

    private func disclosure<Content: View>(_ key: String, collapsed: Binding<Set<String>>,
                                           @ViewBuilder label: () -> Content) -> some View {
        let folded = collapsed.wrappedValue.contains(key)
        return Button {
            if folded { collapsed.wrappedValue.remove(key) }
            else { collapsed.wrappedValue.insert(key) }
        } label: {
            HStack(spacing: 10) {
                label()
                Image(systemName: folded ? "chevron.down" : "chevron.up")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.muted)
            }
            .foregroundStyle(Theme.ink).monospacedDigit().privacySensitive()
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(folded ? "已折叠" : "已展开")
        .accessibilityIdentifier("flow." + key)
    }

    private func monthSection(_ key: String, days: [RecentDay], totals: EntryMonth?) -> some View {
        Section {
            disclosure(key, collapsed: $collapsedMonths) {
                VStack(alignment: .leading, spacing: 3) {
                    if let number = Int(key.suffix(2)) {
                        Text("\(number)月").font(.title3.bold())
                        Text(String(key.prefix(4))).font(.caption).foregroundStyle(Theme.muted)
                    } else { Text(key) }
                }.fixedSize()
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 5) {
                    Text(amount(totals?.balance)).font(.headline)
                    Text("收入 " + amount(totals?.income) + "  |  支出 " + amount(totals?.expense))
                        .font(.caption).foregroundStyle(Theme.muted).multilineTextAlignment(.trailing)
                }
            }
            if !collapsedMonths.contains(key) {
                ForEach(days) { day in
                    RecentDayHeader(day: day, partial: hasMore && day.items.last?.id == items.last?.id)
                        .listRowInsets(EdgeInsets()).listRowSeparator(.hidden)
                    ForEach(day.items) { item in row(item) }
                }
            }
        }.listRowBackground(Theme.surface)
    }

    private func row(_ item: Entry) -> some View {
        Button {
            if writable { editTarget = EntryEditTarget(id: item.id, ledger: ledger) }
            else { detailID = item.id }
        } label: { RecentRow(entry: item) }
            .buttonStyle(.plain).accessibilityIdentifier("entry." + item.id)
            .listRowInsets(EdgeInsets()).listRowSeparatorTint(Theme.line)
            .swipeActions(allowsFullSwipe: false) {
                if writable {
                    Button { deleteTarget = item } label: {
                        Label("删除", systemImage: "trash")
                    }.tint(.red)
                    Button { editTarget = EntryEditTarget(id: item.id, ledger: ledger) } label: {
                        Label("编辑", systemImage: "pencil")
                    }.tint(Theme.blue)
                }
            }
    }

    private func remove(_ item: Entry) async {
        guard writable, !deleting else { return }
        deleting = true
        defer { deleting = false }
        do {
            try await model.requireWritable(ledger)
        } catch {
            deleteError = error.localizedDescription
            return
        }
        do {
            try await model.repository.delete(item, ledger: ledger)
        } catch {
            guard EntryError.needsCheck(error) else {
                deleteError = error.localizedDescription
                return
            }
            do {
                _ = try await model.repository.entry(item.id, ledger: ledger)
                deleteError = error.localizedDescription
                return
            } catch APIError.server(404, _) {
                // The entry is already gone. Refresh the list and balances below.
            } catch {
                deleteError = "删除结果未知，请先核对流水。\n" + error.localizedDescription
            }
        }
        await model.entriesChanged(in: ledger)
    }

    @ViewBuilder private var footer: some View {
        HStack {
            Text("共 \(total) 笔")
            Spacer()
            if let csv, downloadedQuery == current.query {
                ShareLink(item: csv, preview: SharePreview(csv.name)) {
                    Label("分享 CSV", systemImage: "square.and.arrow.up")
                }
            } else if exporting { ProgressView() }
            else if current.query.canExport {
                Button("导出 CSV") { Task { await export() } }
            } else { Text("导出限 366 天内").font(.caption) }
        }.font(.footnote).listRowBackground(Color.clear)
        if let exportError { Text(exportError).foregroundStyle(.red) }
    }

    private func export() async {
        let target = current.query
        guard target.canExport, !exporting else { return }
        let token = request
        exporting = true
        exportError = nil
        defer { exporting = false }
        do {
            let result = try await model.repository.exportEntries(target, ledger: ledger)
            guard request == token, current.query == target else { return }
            downloadedQuery = target
            csv = SharedCSV(data: result.bytes, name: "Kethe-\(ledger.id)-\(scope.dates).csv")
        } catch {
            if request == token { exportError = error.localizedDescription }
        }
    }

    private func load(page: Int) async {
        if page > 1 && (loading || loaded != current) { return }
        let token = UUID()
        request = token
        let target = current
        let filter = scope
        // Keep stable row identities while refreshing an edited, paginated list.
        let restoring = page == 1 && loaded?.query == target.query && loaded?.revision == target.revision
        let lastPage = restoring ? max(1, next - 1) : page
        loading = true
        error = nil
        if page == 1 {
            if !restoring {
                loaded = nil
                items = []
                summaries = []
                collapsedYears = []
                collapsedMonths = []
                next = 1
                hasMore = false
            }
            csv = nil
            downloadedQuery = nil
            exportError = nil
        }
        defer { if request == token { loading = false } }
        do {
            var rows = page == 1 ? [] : items
            var ids = Set(rows.map(\.id))
            for index in page...lastPage {
                let result = try await model.repository.entries(filter.query(page: index), ledger: ledger)
                guard request == token, current == target, !Task.isCancelled else { return }
                rows += result.list.filter { ids.insert($0.id).inserted }
                let more = index * result.pageSize < result.total
                if index == lastPage || !more {
                    loaded = target
                    total = result.total
                    summaries = result.summaries ?? []
                    items = rows
                    next = index + 1
                    hasMore = more
                    break
                }
            }
        } catch {
            guard request == token, current == target, !Task.isCancelled else { return }
            if page == 1 { next = 1 }
            self.error = error.localizedDescription
        }
    }
}
