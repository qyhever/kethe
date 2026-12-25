import Charts
import SwiftUI

struct ReportView: View {
    let model: AppModel
    let ledger: Ledger
    let yearly: Bool
    @State private var period: ReportPeriod

    init(model: AppModel, ledger: Ledger, yearly: Bool = false) {
        self.model = model
        self.ledger = ledger
        self.yearly = yearly
        _period = State(initialValue: ReportPeriod(Date(), yearly: yearly))
    }
    @State private var selectedMonth: String?
    @State private var kind = EntryKind.expense
    private struct ReportRequest: Equatable {
        let period: ReportPeriod
        let changes: UUID
    }
    private var current: ReportRequest { ReportRequest(period: period, changes: model.changes) }
    @State private var loaded: ReportRequest?
    @State private var result: LedgerReport?
    @State private var error: String?
    @State private var request = UUID()

    var body: some View {
        List {
            Section {
                Picker("账单周期", selection: Binding(get: { period.yearly }, set: {
                    period = ReportPeriod(period.range.contains(Date()) ? Date() : period.range.start, yearly: $0)
                })) {
                    Text("月账单").tag(false)
                    Text("年账单").tag(true)
                }.pickerStyle(.segmented)
                HStack {
                    Button { period = period.shifted(-1) } label: { Label("上一期", systemImage: "chevron.left") }
                    Spacer()
                    Text(period.label).font(.headline)
                    Spacer()
                    Button { period = period.shifted(1) } label: { Label("下一期", systemImage: "chevron.right") }
                }.buttonStyle(.borderless).labelStyle(.iconOnly)
            }
            if let result {
                Section("收支汇总 · 不含转账") {
                    LabeledContent("结余") { AmountText(value: result.bill.balance) }
                    amountLink(.income, result.bill.income, period.range)
                    amountLink(.expense, result.bill.expense, period.range)
                    NavigationLink("全部流水与导出（含转账）") {
                        details(period.label, EntryFilter(range: period.range))
                    }
                }
                if yearly && period.yearly {
                    Section("月份 · 收入 · 支出 · 结余") {
                        ForEach(result.points.reversed(), id: \.period) { point in
                            Button { selectedMonth = point.period } label: {
                                HStack {
                                    Text("\(Int(point.period.suffix(2)) ?? 0)月")
                                    Spacer()
                                    Text(point.income.yuan.homeAmount).foregroundStyle(Theme.blue)
                                    Text(point.expense.yuan.homeAmount).foregroundStyle(Theme.ink)
                                    Text((point.income.yuan - point.expense.yuan).homeAmount).bold()
                                        .foregroundStyle(Theme.ink)
                                    Image(systemName: "chevron.right").font(.caption)
                                }.font(.subheadline).monospacedDigit().lineLimit(1)
                                    .minimumScaleFactor(0.6).privacySensitive()
                            }.accessibilityIdentifier("bill." + point.period)
                        }
                    }
                }
                trend(result.points)
                categories(result.categories)
                accounts(result.accounts)
            } else if let error {
                RetryView(message: error) { Task { await load() } }
            } else { LoadingView() }
        }
        .navigationTitle(ledger.name + (yearly ? " · 账单" : " · 图表"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $selectedMonth) { month in
            if let range = period.interval(month) {
                details(month, EntryFilter(range: range))
            }
        }
        .task(id: current) {
            if loaded != current { await load() }
        }
        .refreshable { await load() }
    }

    private func details(_ title: String, _ filter: EntryFilter) -> some View {
        EntryList(model: model, ledger: ledger, report: filter, caption: title)
    }

    private func amountLink(_ kind: EntryKind, _ value: Money, _ range: DateInterval) -> some View {
        NavigationLink {
            details(kind.title, EntryFilter(range: range, kind: kind))
        } label: {
            LabeledContent(kind.title) { AmountText(value: value) }
        }
    }

    private func trend(_ points: [Bill.Point]) -> some View {
        Section("收支趋势（元）") {
            Chart(points, id: \.period) { point in
                ForEach([EntryKind.income, .expense], id: \.self) { type in
                    let amount = type == .income ? point.income : point.expense
                    LineMark(x: .value("周期", Int(point.period.suffix(2)) ?? 0),
                             y: .value("金额", NSDecimalNumber(decimal: amount.yuan).doubleValue))
                        .foregroundStyle(by: .value("类型", type.title))
                        .symbol(by: .value("类型", type.title))
                }
            }.frame(height: 200)
            DisclosureGroup(period.yearly ? "逐月明细" : "逐日明细") {
                ForEach(points, id: \.period) { point in
                    if let range = period.interval(point.period) {
                        Text(point.period).font(.headline)
                        amountLink(.income, point.income, range)
                        amountLink(.expense, point.expense, range)
                    }
                }
            }
        }
    }

    private func categories(_ groups: Bill.Categories) -> some View {
        let rows = (kind == .income ? groups.income : groups.expense).list
        return Section("分类分布") {
            Picker("收支", selection: $kind) {
                Text("支出").tag(EntryKind.expense)
                Text("收入").tag(EntryKind.income)
            }.pickerStyle(.segmented)
            if rows.isEmpty { Text("暂无分类数据").foregroundStyle(.secondary) }
            else {
                Chart(rows, id: \.categoryId) { row in
                    SectorMark(angle: .value("金额", NSDecimalNumber(decimal: row.amount.yuan).doubleValue),
                               innerRadius: .ratio(0.6), angularInset: 1)
                        .foregroundStyle(by: .value("分类", row.categoryName))
                }.frame(minHeight: 200)
                ForEach(rows, id: \.categoryId) { row in
                    NavigationLink {
                        details(row.categoryName, EntryFilter(range: period.range, kind: kind, categories: [row.categoryId]))
                    } label: {
                        LabeledContent(row.categoryName + " · \(row.percentage)%") { AmountText(value: row.amount) }
                    }
                }
            }
        }
    }

    private func accounts(_ activity: AccountActivity) -> some View {
        let rows = activity.list.filter { $0.totalCount > 0 }
        return Section("账户流水笔数 · 转账两端各计一次") {
            if rows.isEmpty { Text("暂无账户流水").foregroundStyle(.secondary) }
            else {
                Chart(rows.prefix(8), id: \.accountId) { row in
                    BarMark(x: .value("笔数", row.totalCount), y: .value("账户", row.accountName))
                        .foregroundStyle(Theme.action)
                }.frame(height: CGFloat(min(8, rows.count)) * 34 + 32)
                ForEach(rows, id: \.accountId) { row in
                    NavigationLink {
                        details(row.accountName, EntryFilter(range: period.range, accounts: [row.accountId]))
                    } label: {
                        VStack(alignment: .leading) {
                            LabeledContent(row.accountName, value: "\(row.totalCount) 笔")
                            Text("支出 \(row.expenseCount) · 收入 \(row.incomeCount) · 转出 \(row.transferOutCount) · 转入 \(row.transferInCount)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }

    private func load() async {
        let token = UUID()
        let target = current
        request = token
        loaded = nil
        result = nil
        error = nil
        do {
            let report = try await model.repository.report(target.period, ledger: ledger)
            guard token == request, target == current, model.selected == ledger else { return }
            loaded = target
            result = report
        } catch {
            if token == request, !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}
