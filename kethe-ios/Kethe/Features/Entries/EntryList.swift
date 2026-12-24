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
    @Environment(\.dismiss) private var dismiss
    @State private var month = LedgerTime.calendar.dateInterval(of: .month, for: Date())!.start
    @State private var items: [Entry] = []
    @State private var next = 1
    @State private var hasMore = false
    @State private var loading = false
    @State private var error: String?
    @State private var request = UUID()

    var body: some View {
        List {
            if let link {
                Text(link.name + " · 全部日期").font(.headline)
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

            ForEach(items) { item in
                NavigationLink {
                    EntryDetail(model: model, ledger: ledger, id: item.id)
                } label: {
                    EntryRow(item: item)
                }
            }
            if loading {
                LoadingView()
            } else if let error {
                RetryView(message: error) { Task { await load(page: next) } }
            } else if items.isEmpty {
                ContentUnavailableView(link == nil ? "本月暂无流水" : "暂无关联流水", systemImage: "calendar")
            } else if hasMore {
                Button("加载更多") { Task { await load(page: next) } }
            }
        }
        .navigationTitle(ledger.name + " · 流水")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("完成") { dismiss() } }
        .task(id: month.ISO8601Format() + model.changes.uuidString) { await load(page: 1) }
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

    private func load(page: Int) async {
        if page > 1 && loading { return }
        let token = UUID()
        request = token
        let target = month
        loading = true
        error = nil
        if page == 1 { items = []; next = 1; hasMore = false }
        defer { if request == token { loading = false } }
        do {
            let query = link.map { EntryQuery(link: $0, page: page) } ?? EntryQuery(month: target, page: page)
            let result = try await model.repository.entries(query, ledger: ledger)
            guard request == token, month == target else { return }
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
