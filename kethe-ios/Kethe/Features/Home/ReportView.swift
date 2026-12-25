import SwiftUI

struct ReportView: View {
    let model: AppModel
    let ledger: Ledger
    let yearly: Bool
    @State private var selection = ReportSelection()
    @State private var kind = EntryKind.expense
    @State private var account: Account?
    @State private var choosing = false
    @State private var counting = false

    var body: some View {
        if yearly {
            AnnualBillView(model: model, ledger: ledger)
        } else {
            let scope = ChartScope(period: selection.period, kind: kind, accountID: account?.id)
            ReportPage(model: model, ledger: ledger, scope: scope) {
                try await model.repository.report(scope, ledger: ledger)
            } controls: {
                ReportHeader(title: ledger.name + " · 图表") {
                    Button { counting = true } label: {
                        Text("账户笔数").foregroundStyle(Theme.blue).reportPill()
                    }
                }
                ReportSegments(items: [EntryKind.expense, .income], selection: $kind, label: { $0.title })
                ReportPeriodPicker(selection: $selection) {
                    Button { choosing = true } label: {
                        HStack(spacing: 4) {
                            Text(account?.name ?? "全部账户").lineLimit(1)
                            Image(systemName: "chevron.down").font(.caption)
                        }.foregroundStyle(Theme.blue).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("chart.account")
                }
            } content: { report in
                ReportCharts(model: model, ledger: ledger, scope: scope, accountName: account?.name, report: report)
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $counting) {
                AccountActivityView(model: model, ledger: ledger, selection: $selection)
            }
            .sheet(isPresented: $choosing) {
                ReportChoices(title: "选择账户") {
                    ReportChoice(title: "全部账户", selected: account == nil) {
                        account = nil
                        choosing = false
                    }
                    if let error = model.balanceError {
                        RetryView(message: error) { Task { await model.refreshBalances() } }
                    }
                    ForEach(model.balances) { item in
                        ReportChoice(title: item.selectionTitle, selected: account?.id == item.id) {
                            account = item
                            choosing = false
                        }
                    }
                }
            }
        }
    }
}

struct AccountActivityView: View {
    let model: AppModel
    let ledger: Ledger
    @Binding var selection: ReportSelection
    @State private var iconCache: (changes: UUID, icons: [String: String])?

    var body: some View {
        let period = selection.period
        ReportPage(model: model, ledger: ledger, scope: period) {
            async let activity = model.repository.activity(period, ledger: ledger)
            let icons = await accountIcons()
            return try await (activity, icons)
        } controls: {
            ReportPeriodPicker(selection: $selection) { EmptyView() }
        } content: { activity, icons in
            if activity.list.isEmpty { ReportEmpty(title: "暂无账户") }
            else {
                VStack(spacing: 0) {
                    ForEach(activity.list, id: \.accountId) { row in
                        NavigationLink {
                            EntryList(model: model, ledger: ledger,
                                      report: EntryFilter(range: period.range, accounts: [row.accountId]),
                                      caption: period.caption(account: row.accountName))
                        } label: {
                            ReportRow(title: row.accountName, value: "\(row.totalCount) 笔") {
                                ActivityIcon(source: row.iconKey.flatMap { icons[$0] })
                            }
                        }.accessibilityIdentifier("activity." + row.accountId)
                        if row.accountId != activity.list.last?.accountId { Divider() }
                    }
                }.reportCard()
            }
        }
        .navigationTitle("账户交易笔数")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func accountIcons() async -> [String: String] {
        let changes = model.changes
        if let iconCache, iconCache.changes == changes { return iconCache.icons }
        let scene = DirectoryKind.account.scene
        guard let catalog: IconCatalog = try? await model.repository.authorized(
            "icons", query: [URLQueryItem(name: "scene", value: scene)]
        ), !Task.isCancelled else { return [:] }
        var icons: [String: String] = [:]
        for icon in catalog.items where icon.scene == scene && !icon.iconKey.isEmpty {
            icons[icon.iconKey] = icon.coloredSVG
        }
        iconCache = (changes, icons)
        return icons
    }
}

private struct ActivityIcon: View {
    let source: String?
    @State private var rendered: (source: String, image: UIImage?)?

    var body: some View {
        Group {
            if let source, !source.isEmpty, rendered?.source != source {
                Color.clear
            } else if let image = rendered?.image, rendered?.source == source {
                Image(uiImage: image).renderingMode(.original).resizable().scaledToFit()
                    .frame(width: 30, height: 30)
            } else {
                Image(systemName: "wallet.bifold").foregroundStyle(Theme.blue)
                    .frame(width: 38, height: 38)
                    .background(Theme.blue.opacity(0.11), in: RoundedRectangle(cornerRadius: 13))
            }
        }
        .frame(width: 38, height: 38)
        .accessibilityHidden(true)
        .task(id: source) {
            guard let source, !source.isEmpty else { return }
            let image = await EntryIconRenderer.shared.image(for: source)
            guard !Task.isCancelled else { return }
            rendered = (source, image)
        }
    }
}

struct ReportPage<Scope: Equatable, Value, Controls: View, Content: View>: View {
    let model: AppModel
    let ledger: Ledger
    let scope: Scope
    let fetch: @MainActor () async throws -> Value
    @ViewBuilder let controls: () -> Controls
    @ViewBuilder let content: (Value) -> Content

    private struct Request: Equatable {
        let scope: Scope
        let changes: UUID
    }
    private var current: Request { Request(scope: scope, changes: model.changes) }
    @State private var loaded: Request?
    @State private var result: Result<Value, Error>?
    @State private var request = UUID()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                controls()
                if loaded == current, let result {
                    switch result {
                    case .success(let value): content(value)
                    case .failure(let error):
                        RetryView(message: error.localizedDescription) { Task { await load() } }
                    }
                } else { LoadingView() }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16).padding(.top, 5).padding(.bottom, 24)
        }
        .foregroundStyle(Theme.ink).background(Theme.canvas.ignoresSafeArea())
        .buttonStyle(.plain)
        .task(id: current) {
            if loaded != current { await load() }
        }
        .refreshable { await load() }
    }

    private func load() async {
        let token = UUID()
        let target = current
        request = token
        let response: Result<Value, Error>
        do { response = .success(try await fetch()) }
        catch { response = .failure(error) }
        guard !Task.isCancelled, request == token, model.selected == ledger, target == current else { return }
        result = response
        loaded = target
    }
}

struct ReportHeader<Action: View>: View {
    let title: String
    @ViewBuilder let action: () -> Action
    @ScaledMetric private var size: CGFloat = 24

    var body: some View {
        HStack {
            Text(title).font(.system(size: size, weight: .bold)).tracking(-0.75)
                .lineLimit(1).minimumScaleFactor(0.65).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 4)
            action().font(.subheadline.weight(.medium))
        }
    }
}

private struct ReportSegments<Item: Hashable>: View {
    let items: [Item]
    @Binding var selection: Item
    let label: (Item) -> String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.self) { item in
                let active = selection == item
                Button { selection = item } label: {
                    Text(label(item)).font(.subheadline.weight(active ? .semibold : .regular))
                        .frame(maxWidth: .infinity, minHeight: 33)
                        .background(active ? Theme.adaptive(0xffffff, 0x464e5d) : .clear, in: Capsule())
                        .frame(minHeight: 44).contentShape(Rectangle())
                }.accessibilityAddTraits(active ? .isSelected : [])
            }
        }.padding(.horizontal, 3).padding(.vertical, -2).background(Theme.muted.opacity(0.17), in: Capsule())
    }
}

private struct ReportPeriodPicker<Action: View>: View {
    @Binding var selection: ReportSelection
    @ViewBuilder let action: () -> Action
    @State private var choosing = false

    var body: some View {
        let period = selection.period
        let current = ReportPeriod(Date(), unit: selection.unit)
        ReportSegments(items: ReportUnit.allCases, selection: $selection.unit, label: { $0.title })
        HStack {
            Button { choosing = true } label: {
                HStack(spacing: 4) {
                    Text(period.title(relativeTo: current)).bold()
                    if period.unit == .week {
                        Text(period.weekDates).font(.caption).foregroundStyle(Theme.muted)
                    }
                    Image(systemName: "chevron.down").font(.caption)
                }.frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityIdentifier("report.period")
            .layoutPriority(1)
            .sheet(isPresented: $choosing) {
                ReportPeriodSheet(period: $selection.period)
            }
            Spacer(minLength: 4)
            action()
        }.font(.subheadline).frame(minHeight: 44).padding(.vertical, -10)
    }
}

private struct ReportPeriodSheet: View {
    @Binding var period: ReportPeriod
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let options = ReportPeriod.options(for: period.unit)
        let current = options.first ?? period
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: period.unit == .week ? 142 : 100))]) {
                        ForEach(options, id: \.range.start) { option in
                            let selected = option == period
                            Button {
                                period = option
                                dismiss()
                            } label: {
                                VStack(spacing: 3) {
                                    Text(option.title(relativeTo: current)).font(.subheadline.weight(.medium))
                                    if option.unit == .week {
                                        Text(option.weekDates).font(.caption)
                                    }
                                }
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .padding(.vertical, 4)
                                .foregroundStyle(selected ? Color.white : Theme.ink)
                                .background(selected ? Theme.blue : Theme.muted.opacity(0.1),
                                            in: RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(selected ? .isSelected : [])
                            .accessibilityIdentifier("period." + option.label)
                        }
                    }.padding()
                }
                .onAppear { proxy.scrollTo(period.range.start, anchor: .center) }
            }
            .navigationTitle("选择" + period.unit.title + (period.unit == .week ? "次" : "份"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

struct ReportChoices<Rows: View>: View {
    let title: String
    @ViewBuilder let rows: () -> Rows
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 14) {
            Text(title).font(.title3.bold())
            ScrollView { VStack(spacing: 0) { rows() }.reportCard() }
            Button("取消") { dismiss() }.frame(maxWidth: .infinity, minHeight: 48).reportCard()
        }
        .padding().padding(.top, 10).background(Theme.canvas).foregroundStyle(Theme.ink)
        .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }
}

struct ReportChoice: View {
    let title: String
    let selected: Bool
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            HStack {
                Text(title)
                Spacer()
                if selected { Image(systemName: "checkmark").foregroundStyle(Theme.blue) }
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.muted)
            }.padding(.horizontal).frame(minHeight: 52).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title).accessibilityAddTraits(selected ? .isSelected : [])
        Divider()
    }
}

struct ReportRow<Icon: View>: View {
    let title, value: String
    @ViewBuilder let icon: () -> Icon

    var body: some View {
        HStack(spacing: 10) {
            icon()
            Text(title)
            Spacer(minLength: 0)
            Text(value).foregroundStyle(Theme.muted).monospacedDigit().privacySensitive()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.muted)
        }.lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 15).padding(.vertical, 11).contentShape(Rectangle())
    }
}

struct ReportEmpty: View {
    let title: String
    var body: some View {
        Text(title).foregroundStyle(Theme.muted).frame(maxWidth: .infinity).padding(19).reportCard()
    }
}

extension View {
    func reportPill() -> some View {
        padding(.horizontal, 14).frame(minHeight: 44).modifier(GlassCapsule()).contentShape(Capsule())
    }

    func reportCard() -> some View {
        background(Theme.surface, in: RoundedRectangle(cornerRadius: 23))
    }
}
