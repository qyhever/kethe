import SwiftUI

struct HomeView: View {
    let model: AppModel
    let openChart: () -> Void
    @ScaledMetric(relativeTo: .title2) private var headingSize: CGFloat = 24
    @State private var recording: Ledger?
    @State private var detailID: String?
    @State private var editTarget: EntryEditTarget?
    @State private var choosing = false
    @State private var managing = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.width <= 370
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    if let ledger = model.selected {
                        if ledger.isArchived { Label("已归档 · 仅可查看", systemImage: "lock") }
                    }
                    if let date = model.cachedAt {
                        Text("只读缓存 · 更新于 \(date.formatted())，未计入待提交流水")
                            .font(.footnote).foregroundStyle(Theme.muted)
                    }
                    SyncStatus(model: model)
                    switch model.dashboard {
                    case .loading:
                        LoadingView()
                    case .empty:
                        EmptyLedgerView { Task { await model.reload() } }
                        NavigationLink("账本管理") { LedgerManager(model: model) }
                    case .failed(let message):
                        RetryView(message: message) { Task { await model.reload() } }
                    case .ready(let overview):
                        if let ledger = model.selected {
                            MonthCard(month: overview.month, compact: compact, openChart: openChart)
                            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 11)) :
                                AnyLayout(HStackLayout(spacing: 11))
                            layout {
                                period(.today, overview.today, ledger, compact)
                                period(.week, overview.week, ledger, compact)
                            }
                            recent(overview.recent, ledger)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, compact ? 10 : 16)
                .padding(.bottom, 24)
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                if let ledger = model.selected {
                    header(ledger, compact: compact)
                        .padding(.horizontal, compact ? 10 : 16)
                        .background(Theme.canvas)
                }
            }
            .refreshable { await model.reload() }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.ink)
        .background(Theme.canvas.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $recording) { ledger in
            NavigationStack { EntryEditor(model: model, ledger: ledger, original: nil) }
        }
        .sheet(item: $editTarget) { target in
            NavigationStack {
                EntryDetail(model: model, ledger: target.ledger, id: target.id, editOnOpen: true)
            }
        }
        .navigationDestination(item: $detailID) { id in
            if let ledger = model.selected {
                EntryDetail(model: model, ledger: ledger, id: id)
            }
        }
        .navigationDestination(isPresented: $managing) { LedgerManager(model: model) }
        .sheet(isPresented: $choosing) {
            ledgerPicker
        }
    }

    private func header(_ ledger: Ledger, compact: Bool) -> some View {
        HStack(spacing: 8) {
            Button { choosing = true } label: {
                HStack(spacing: 8) {
                    Text(ledger.name).font(.system(size: compact ? headingSize * 21 / 24 : headingSize, weight: .bold)).tracking(-0.75)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    Image(systemName: "chevron.down").font(.footnote)
                }.frame(minHeight: 44)
            }
            .accessibilityLabel(ledger.name)
            .accessibilityHint("切换账本")
            Spacer(minLength: 0)
            NavigationLink {
                EntryList(model: model, ledger: ledger, searching: true)
            } label: {
                Image(systemName: "magnifyingglass").font(.title3)
                    .frame(width: 44, height: 44).modifier(GlassCapsule())
            }
            .accessibilityLabel("搜索流水")
            NavigationLink {
                EntryList(model: model, ledger: ledger)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "line.3.horizontal.decrease")
                    Text("流水")
                }
                .font(.subheadline.weight(.semibold)).fixedSize()
                .padding(.horizontal, 14).frame(minHeight: 44).modifier(GlassCapsule())
            }
            Button { recording = ledger } label: {
                Image(systemName: "plus").font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.action)
                    .frame(width: 44, height: 44).modifier(GlassCapsule())
            }
            .accessibilityLabel("记一笔")
            .disabled(ledger.isArchived)
            .opacity(ledger.isArchived ? 0.4 : 1)
        }
        .frame(minHeight: 62)
    }

    private var ledgerPicker: some View {
        NavigationStack {
            List {
                ForEach(model.ledgers + model.archived) { ledger in
                    Button {
                        choosing = false
                        if ledger != model.selected { Task { await model.select(ledger) } }
                    } label: {
                        HStack {
                            Text(ledger.name + (ledger.isArchived ? "（归档）" : ""))
                            Spacer()
                            if model.selected == ledger { Image(systemName: "checkmark").foregroundStyle(Theme.blue) }
                        }.foregroundStyle(Theme.ink).contentShape(Rectangle())
                    }
                }
                Button("账本管理") {
                    choosing = false
                    managing = true
                }
            }
            .navigationTitle("切换账本").navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }

    private func period(_ period: HomePeriod, _ summary: Summary?, _ ledger: Ledger, _ compact: Bool) -> some View {
        NavigationLink {
            EntryList(model: model, ledger: ledger, report: EntryFilter(range: period.range(at: Date())),
                      caption: period.rawValue)
        } label: {
            PeriodCard(period: period, summary: summary, compact: compact)
        }
        .accessibilityIdentifier("home." + period.rawValue)
    }

    @ViewBuilder private func recent(_ recent: RecentEntries, _ ledger: Ledger) -> some View {
        HStack {
            Text("最近流水").font(.title3.bold())
            Spacer()
            NavigationLink {
                EntryList(model: model, ledger: ledger)
            } label: {
                HStack(spacing: 3) {
                    Text("更多")
                    Image(systemName: "chevron.right").font(.caption2)
                }.font(.footnote).foregroundStyle(Theme.blue).frame(minWidth: 44, minHeight: 44)
            }
        }
        .padding(.bottom, -8)
        if recent.list.isEmpty {
            Text("还没有流水").foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity).padding(19)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 23))
        }
        ForEach(RecentDay.groups(recent.list)) { day in
            RecentDayCard(day: day) { id in
                if ledger.isArchived { detailID = id }
                else { editTarget = EntryEditTarget(id: id, ledger: ledger) }
            }
        }
        NavigationLink {
            EntryList(model: model, ledger: ledger)
        } label: {
            Text("查看更多流水").font(.subheadline.bold()).foregroundStyle(Theme.blue)
                .frame(maxWidth: .infinity, minHeight: 48).background(Theme.surface, in: Capsule())
        }
    }
}

private struct SyncStatus: View {
    let model: AppModel

    var body: some View {
        if let warning = model.outbox.warning { Text(warning).foregroundStyle(.red) }
        let others = model.outbox.items.filter { $0.receipt == nil && $0.ledger.id != model.selected?.id }
        if !others.isEmpty {
            Text("其他账本有 \(others.count) 笔未同步，请切换账本查看。")
                .font(.footnote).foregroundStyle(.secondary)
        }
        ForEach(model.outbox.items.filter { $0.ledger.id == model.selected?.id }) { item in
            VStack(alignment: .leading, spacing: 6) {
                if let entry = item.receipt {
                    Text("已同步 · 服务端流水 #\(entry.id)")
                        .foregroundStyle(.secondary)
                } else {
                    Text("\(item.issue == nil ? "待提交" : "需处理") · \(item.body.transactionType.title) ¥\(item.amount)")
                    Text("\(item.ledger.name) · \(item.body.transactionTime)")
                    if let remark = item.body.remark { Text(remark) }
                    if let issue = item.issue {
                        Text(issue + " 请恢复原账本或相关资料后重试。").foregroundStyle(.red)
                    }
                    Button("重试同步") { Task { await model.outbox.sync(model, only: item.id) } }
                }
            }
            .font(.footnote)
        }
    }
}
