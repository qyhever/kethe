import SwiftUI

struct HomeView: View {
    let model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let selected = model.selected {
                    Menu {
                        ForEach(model.ledgers) { ledger in
                            Button {
                                Task { await model.select(ledger) }
                            } label: {
                                if selected.id == ledger.id {
                                    Label(ledger.name, systemImage: "checkmark")
                                } else {
                                    Text(ledger.name)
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
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("概览")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Menu {
                Button("退出登录", role: .destructive) { model.logout() }
            } label: {
                Label("账户", systemImage: "person.crop.circle")
            }
        }
        .refreshable { await model.reload() }
    }

    private func summaryRow(_ title: String, _ value: Money) -> some View {
        LabeledContent(title) {
            AmountText(value: value).font(Theme.amount)
        }
    }
}
