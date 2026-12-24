import SwiftUI

struct HomeView: View {
    let model: AppModel
    private enum Route: Identifiable {
        case create(Ledger), list(Ledger), detail(Ledger, Entry)
        var id: String {
            switch self {
            case .create: "create"
            case .list: "list"
            case .detail(_, let item): item.id
            }
        }
    }
    @State private var route: Route?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let selected = model.selected {
                    Menu {
                        ForEach(model.ledgers + model.archived) { ledger in
                            Button {
                                Task { await model.select(ledger) }
                            } label: {
                                if selected.id == ledger.id {
                                    Label(ledger.name + (ledger.isArchived ? "（归档）" : ""), systemImage: "checkmark")
                                } else {
                                    Text(ledger.name + (ledger.isArchived ? "（归档）" : ""))
                                }
                            }
                        }
                    } label: {
                        HStack {
                            Text(selected.name).font(Theme.heading).foregroundStyle(.primary)
                            Image(systemName: "chevron.down.circle.fill").font(.title2)
                        }
                    }
                    .accessibilityHint("切换账本")
                    .accessibilityLabel(selected.name)
                    NavigationLink {
                        ReportView(model: model, ledger: selected)
                    } label: {
                        Label("账单与报表", systemImage: "chart.bar.xaxis")
                    }
                    if selected.isArchived {
                        Label("已归档 · 仅可查看", systemImage: "lock")
                    } else {
                        Button { route = .create(selected) } label: {
                            Label("记一笔", systemImage: "plus").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                }

                switch model.dashboard {
                case .loading:
                    LoadingView()
                case .empty:
                    EmptyLedgerView { Task { await model.reload() } }
                case .failed(let message):
                    RetryView(message: message) { Task { await model.reload() } }
                case .ready(let overview):
                    VStack(alignment: .leading, spacing: 12) {
                        Text("本月结余").foregroundStyle(.secondary)
                        AmountText(value: overview.month.balance).font(Theme.heading)
                        Divider()
                        summaryRow("收入", overview.month.income)
                        summaryRow("支出", overview.month.expense)
                    }
                    .padding(20)
                    .background(Color(uiColor: .secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 20))

                    VStack(spacing: 16) {
                        summaryRow("今日支出", overview.today.expense)
                        Divider()
                        summaryRow("本周支出", overview.week.expense)
                    }
                    .padding(20)
                    .background(Color(uiColor: .secondarySystemGroupedBackground),
                                in: RoundedRectangle(cornerRadius: 20))
                    HStack {
                        Text("近期流水").font(.headline)
                        Spacer()
                        Button("全部流水") {
                            if let ledger = model.selected { route = .list(ledger) }
                        }
                    }
                    if overview.recent.list.isEmpty {
                        Text("还没有流水").foregroundStyle(.secondary)
                    }
                    ForEach(overview.recent.list) { item in
                        Button {
                            if let ledger = model.selected { route = .detail(ledger, item) }
                        } label: { EntryRow(item: item) }
                        .accessibilityIdentifier("recent." + item.id)
                        .buttonStyle(.plain)
                        Divider()
                    }
                    if let error = model.balanceError {
                        RetryView(message: error) { Task { await model.refreshBalances() } }
                    } else if !model.balances.isEmpty {
                        DisclosureGroup("账户余额（所有账本共用）") {
                            ForEach(model.balances) { account in
                                summaryRow(account.name, account.currentBalance)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("概览")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink("管理") { ManagementView(model: model) }
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    PersonalView(model: model)
                } label: {
                    Label("个人中心", systemImage: "person.crop.circle")
                }
            }
        }
        .sheet(item: $route) { destination in
            NavigationStack {
                switch destination {
                case .create(let ledger): EntryEditor(model: model, ledger: ledger, original: nil)
                case .list(let ledger): EntryList(model: model, ledger: ledger)
                case .detail(let ledger, let item): EntryDetail(model: model, ledger: ledger, id: item.id)
                }
            }
        }
        .onChange(of: model.selected) { _, _ in route = nil }
        .refreshable { await model.reload() }
    }

    private func summaryRow(_ title: String, _ value: Money) -> some View {
        LabeledContent(title) {
            AmountText(value: value).font(Theme.amount)
        }
    }
}
