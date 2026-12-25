import SwiftUI

struct AnnualBillView: View {
    let model: AppModel
    let ledger: Ledger
    @State private var selectedYear: Int?
    @State private var choosing = false
    @State private var selectedMonth: String?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let current = LedgerTime.calendar.component(.year, from: Date())
        let year = selectedYear ?? current
        let start = LedgerTime.calendar.date(from: DateComponents(year: year, month: 1, day: 1))!
        let period = ReportPeriod(start, unit: .year)
        ReportPage(model: model, ledger: ledger, scope: period) {
            try await model.repository.annualBill(period, ledger: ledger)
        } controls: {
            ReportHeader(title: ledger.name + " · 账单") {
                Button { choosing = true } label: {
                    HStack(spacing: 6) {
                        Text(String(year) + " 年")
                        Image(systemName: "chevron.down").font(.caption)
                    }.reportPill()
                }.accessibilityLabel(String(year) + " 年")
            }
        } content: { bill in
            if let bill {
                summary(bill)
                VStack(spacing: 0) {
                    if !typeSize.isAccessibilitySize {
                        columns(nil).foregroundStyle(Theme.muted)
                    }
                    ForEach(bill.months.reversed(), id: \.period) { point in
                        Divider()
                        Button { selectedMonth = point.period } label: {
                            if typeSize.isAccessibilitySize {
                                VStack(alignment: .leading) {
                                    Text(point.period).bold()
                                    LabeledContent("月收入", value: point.income.yuan.homeAmount)
                                    LabeledContent("月支出", value: point.expense.yuan.homeAmount)
                                    LabeledContent("月结余", value: point.balance.homeAmount)
                                }.padding()
                            } else { columns(point) }
                        }
                        .accessibilityLabel(point.period + "，月收入 " + point.income.yuan.homeAmount +
                            "，月支出 " + point.expense.yuan.homeAmount + "，月结余 " + point.balance.homeAmount)
                        .accessibilityIdentifier("bill." + point.period)
                    }
                }.privacySensitive().reportCard()
            } else {
                ReportEmpty(title: "这一年暂无账单")
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(item: $selectedMonth) { month in
            if let range = period.interval(month) {
                EntryList(model: model, ledger: ledger, report: EntryFilter(range: range), caption: month)
            }
        }
        .sheet(isPresented: $choosing) {
            ReportChoices(title: "选择年份") {
                ForEach((current - 2...current).reversed(), id: \.self) { value in
                    ReportChoice(title: String(value), selected: value == year) {
                        selectedYear = value
                        choosing = false
                    }
                }
            }
        }
    }

    private func columns(_ point: Bill.Point?) -> some View {
        HStack(spacing: 4) {
            Text(point.map { "\(Int($0.period.suffix(2)) ?? 0)月" } ?? "月份")
                .bold(point != nil).frame(width: 36, alignment: .leading)
            Text(point?.income.yuan.homeAmount ?? "月收入")
                .foregroundStyle(point == nil ? Theme.muted : Theme.blue)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Text(point?.expense.yuan.homeAmount ?? "月支出")
                .frame(maxWidth: .infinity, alignment: .trailing)
            Text(point?.balance.homeAmount ?? "月结余").bold(point != nil)
                .frame(maxWidth: .infinity, alignment: .trailing)
            Image(systemName: "chevron.right").font(.caption2).frame(width: 12).opacity(point == nil ? 0 : 1)
        }
        .font(.footnote).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
        .padding(.horizontal, 12).frame(minHeight: 51).contentShape(Rectangle())
    }

    private func summary(_ bill: Bill) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            Text("本年结余").font(.subheadline.bold())
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("¥").font(.title2.bold())
                Text(bill.balance.yuan.homeAmount).font(.system(size: 37, weight: .bold)).tracking(-1.3)
            }.lineLimit(1).minimumScaleFactor(0.4).accessibilityElement(children: .combine)
            Divider()
            OverviewMetrics(incomeTitle: "本年收入", income: bill.income,
                            secondTitle: "本年支出", second: bill.expense)
        }
        .monospacedDigit().privacySensitive().padding(19).overviewBackground()
    }
}
