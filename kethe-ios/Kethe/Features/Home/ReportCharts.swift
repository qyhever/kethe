import Charts
import SwiftUI

struct ReportCharts: View {
    let model: AppModel
    let ledger: Ledger
    let scope: ChartScope
    let accountName: String?
    let report: LedgerReport
    @Environment(\.dynamicTypeSize) private var typeSize

    private var title: String { scope.kind.title }
    private var rows: [Distribution.Slice] { report.categories.list }

    var body: some View {
        TrendCard(scope: scope, report: report)
        heading(title + "分类占比", action: "查看详情")
        if rows.isEmpty {
            ReportEmpty(title: "暂无数据")
        } else {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 16)) :
                AnyLayout(HStackLayout(spacing: 20))
            layout {
                ring
                legend
            }.padding(19).reportCard()
            heading(title + "排行榜", action: "查看全部")
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.categoryId) { index, row in
                    NavigationLink { details(row) } label: {
                        rankingRow(row, rank: index + 1)
                    }.accessibilityIdentifier("ranking." + row.categoryId)
                    if index + 1 < rows.count { Divider() }
                }
            }.reportCard()
        }
    }

    private func share(of row: Distribution.Slice) -> Decimal {
        let total = report.categories.total.yuan
        guard total > 0 else { return 0 }
        if let percentage = row.percentage { return percentage / 100 }
        return row.amount.yuan / total
    }

    private func rankingRow(_ row: Distribution.Slice, rank: Int) -> some View {
        let share = share(of: row)
        let fraction = CGFloat(NSDecimalNumber(decimal: share).doubleValue)
        let width = min(1, max(0.02, fraction))
        return HStack(spacing: 8) {
            Text(String(rank))
                .fontWeight(rank == 1 ? .bold : .regular)
                .foregroundStyle(rank == 1 ? Theme.adaptive(0xb48500, 0xffcc49) : Theme.muted)
                .frame(width: 23)
                .accessibilityLabel("第\(rank)名")
            RankingIcon(row: row, kind: scope.kind, tint: tint(row))
            VStack(spacing: 8) {
                let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) :
                    AnyLayout(HStackLayout(spacing: 7))
                layout {
                    Text(row.categoryName).bold().frame(maxWidth: .infinity, alignment: .leading)
                    Text("¥ " + row.amount.yuan.homeAmount).monospacedDigit().privacySensitive()
                }
                GeometryReader { proxy in
                    Capsule().fill(Theme.line)
                        .overlay(alignment: .leading) {
                            Capsule().fill(Theme.blue).frame(width: proxy.size.width * width)
                        }
                }.frame(height: 5).accessibilityHidden(true).privacySensitive()
            }
            Text(share.formatted(.percent.precision(.fractionLength(1))))
                .font(.footnote).monospacedDigit().foregroundStyle(Theme.muted)
                .padding(.bottom, 13).frame(minWidth: 48, alignment: .trailing).privacySensitive()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.muted).padding(.bottom, 13)
        }.font(.subheadline).lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, 15).padding(.vertical, 14).contentShape(Rectangle())
    }

    private func details(_ row: Distribution.Slice? = nil) -> some View {
        EntryList(model: model, ledger: ledger, report: scope.filter(category: row?.categoryId),
                  caption: scope.period.caption(account: accountName, category: row?.categoryName))
    }

    private func heading(_ text: String, action: String) -> some View {
        HStack {
            Text(text).font(.title3.bold()).accessibilityAddTraits(.isHeader)
            Spacer()
            NavigationLink { details() } label: {
                HStack(spacing: 3) {
                    Text(action)
                    Image(systemName: "chevron.right").font(.caption)
                }.font(.subheadline).foregroundStyle(Theme.blue).frame(minHeight: 44).contentShape(Rectangle())
            }
        }.padding(.top, 6).padding(.bottom, -10)
    }

    private func tint(_ row: Distribution.Slice) -> Color {
        if let hex = row.iconColor, hex.count == 7, hex.first == "#", let rgb = Int(hex.dropFirst(), radix: 16) {
            return Theme.adaptive(rgb, rgb)
        }
        return CategoryTile.symbol(row.iconKey, kind: scope.kind).tint
    }

    private var ring: some View {
        Chart(rows, id: \.categoryId) { row in
            SectorMark(angle: .value("金额", NSDecimalNumber(decimal: row.amount.yuan).doubleValue),
                       innerRadius: .ratio(0.74))
                .foregroundStyle(tint(row))
                .accessibilityLabel(Text(row.categoryName))
                .accessibilityValue(Text(row.amount.yuan.homeAmount + " 元"))
        }
        .chartLegend(.hidden)
        .aspectRatio(1, contentMode: .fit).frame(maxWidth: 138)
        .overlay {
            VStack(spacing: 3) {
                Text("总" + title).foregroundStyle(Theme.muted)
                Text(report.categories.total.yuan.homeAmount).bold()
            }.font(.footnote).lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 5)
                .frame(maxWidth: .infinity).scaleEffect(0.95)
                .padding(.horizontal, 16)
        }.privacySensitive()
    }

    private var legend: some View {
        VStack(spacing: 0) {
            ForEach(rows, id: \.categoryId) { row in
                let share = share(of: row)
                NavigationLink { details(row) } label: {
                    HStack(spacing: 6) {
                        Circle().fill(tint(row)).frame(width: 6, height: 6)
                        Text(row.categoryName)
                        Spacer(minLength: 0)
                        Text(share.formatted(.percent.precision(.fractionLength(1))))
                            .monospacedDigit().privacySensitive().layoutPriority(1)
                    }.font(.footnote).lineLimit(1).minimumScaleFactor(0.7)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }.accessibilityIdentifier("category." + row.categoryId)
            }
        }.frame(maxWidth: .infinity)
    }
}

private struct RankingIcon: View {
    let row: Distribution.Slice
    let kind: EntryKind
    let tint: Color
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).renderingMode(.template).resizable().scaledToFit()
            } else {
                Image(systemName: CategoryTile.symbol(row.iconKey, kind: kind).name)
                    .resizable().scaledToFit()
            }
        }
        .frame(width: 22, height: 22)
        .foregroundStyle(tint)
        .frame(width: 38, height: 38)
        .background(tint.opacity(0.11), in: Circle())
        .accessibilityHidden(true)
        .task(id: row.svgContent) {
            image = nil
            guard let source = row.svgContent, !source.isEmpty else { return }
            let rendered = await EntryIconRenderer.shared.image(for: source)
            if !Task.isCancelled { image = rendered }
        }
    }
}

private struct TrendCard: View {
    let scope: ChartScope
    let report: LedgerReport
    @State private var selected: Int?
    @ScaledMetric private var amountSize: CGFloat = 37

    private var values: [Double] {
        report.points.map { NSDecimalNumber(decimal: $0.amount(scope.kind)).doubleValue }
    }

    private var ticks: [Int] {
        switch scope.period.unit {
        case .week: Array(0...6)
        case .month: Array(stride(from: 0, to: values.count, by: 6))
        case .year: [0, 3, 6, 9, 11]
        }
    }

    private func label(_ index: Int) -> String {
        switch scope.period.unit {
        case .week: ["一", "二", "三", "四", "五", "六", "日"][index]
        case .month: "\(index + 1)日"
        case .year: "\(index + 1)月"
        }
    }

    var body: some View {
        let amounts = values
        let peak = max(1, amounts.max() ?? 0)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(scope.kind.title + "总额")
                Spacer()
                if let selected, report.points.indices.contains(selected) {
                    let point = report.points[selected]
                    Text(point.period + " · ¥ " + point.amount(scope.kind).homeAmount)
                        .foregroundStyle(Theme.blue)
                }
            }.font(.subheadline).foregroundStyle(Theme.muted)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text("¥").font(.title2.bold())
                Text(report.categories.total.yuan.homeAmount)
                    .font(.system(size: amountSize, weight: .bold)).tracking(-1.3)
            }.lineLimit(1).minimumScaleFactor(0.4).accessibilityElement(children: .combine)
            Chart {
                ForEach(amounts.indices, id: \.self) { index in
                    let x = PlottableValue.value("周期", index)
                    let y = PlottableValue.value("金额", amounts[index])
                    AreaMark(x: x, y: y)
                        .foregroundStyle(LinearGradient(colors: [Theme.blue.opacity(0.35), .clear],
                                                        startPoint: .top, endPoint: .bottom))
                        .accessibilityHidden(true)
                    LineMark(x: x, y: y).foregroundStyle(Theme.blue)
                        .lineStyle(StrokeStyle(lineWidth: 2.6, lineJoin: .round))
                        .accessibilityHidden(true)
                    PointMark(x: x, y: y)
                        .symbol {
                            Circle().fill(Theme.surface).overlay(Circle().strokeBorder(Theme.blue, lineWidth: 1.6))
                                .frame(width: selected == index ? 9 : 6, height: selected == index ? 9 : 6)
                        }
                        .accessibilityLabel(Text(report.points[index].period))
                        .accessibilityValue(Text(report.points[index].amount(scope.kind).homeAmount + " 元"))
                }
            }
            .chartYScale(domain: 0...(peak * 1.08))
            .chartYAxis {
                AxisMarks(values: [0, peak / 2, peak]) { _ in
                    AxisGridLine(stroke: StrokeStyle(dash: [4, 3])).foregroundStyle(Theme.line)
                }
            }
            .chartXAxis {
                AxisMarks(values: ticks) { tick in
                    if let index = tick.as(Int.self) {
                        AxisValueLabel { Text(label(index)).font(.caption).foregroundStyle(Theme.muted) }
                    }
                }
            }
            .chartXSelection(value: $selected)
            .frame(height: 117)
        }
        .onChange(of: scope) { _, _ in selected = nil }
        .monospacedDigit().privacySensitive().padding(19).reportCard()
    }
}
