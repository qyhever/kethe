import SwiftUI

enum HomePeriod: String {
    case today = "今日", week = "本周"

    func range(at date: Date) -> DateInterval {
        var calendar = LedgerTime.calendar
        calendar.firstWeekday = 2
        return calendar.dateInterval(of: self == .today ? .day : .weekOfYear, for: date)!
    }
}

extension Decimal {
    var homeAmount: String {
        formatted(.number.locale(Locale(identifier: "zh_CN")).precision(.fractionLength(2)))
    }
}

private struct Waves: View {
    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 360, y: size.height / 190)
            for index in 0..<20 {
                let i = CGFloat(index)
                var path = Path()
                path.move(to: CGPoint(x: 90, y: 114))
                path.addCurve(to: CGPoint(x: 271, y: 68 + i * 2),
                              control1: CGPoint(x: 205, y: 103 + i),
                              control2: CGPoint(x: 202, y: 36 + i * 4))
                path.addCurve(to: CGPoint(x: 380, y: 4 + i * 4),
                              control1: CGPoint(x: 340, y: 100),
                              control2: CGPoint(x: 337, y: 19 + i * 4))
                path.addLine(to: CGPoint(x: 380, y: 118))
                context.fill(path, with: .linearGradient(
                    Gradient(colors: [Color(red: 0.63, green: 0.92, blue: 1).opacity(0.025),
                                      Color(red: 0.15, green: 0.5, blue: 1).opacity(0.025)]),
                    startPoint: CGPoint(x: 90, y: 4 + i * 4), endPoint: CGPoint(x: 337, y: 118)))
                context.stroke(path, with: .color(Color(red: 0.275, green: 0.608, blue: 1).opacity(0.22)),
                               lineWidth: 0.8)
            }
        }
        .accessibilityHidden(true)
    }
}

struct MonthCard: View {
    let month: Summary
    let compact: Bool
    let openChart: () -> Void
    @ScaledMetric private var amountSize: CGFloat = 37

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("本月支出").font(.subheadline.bold())
                Spacer()
                Button(action: openChart) {
                    Image(systemName: "chart.xyaxis.line").font(.title3)
                        .foregroundStyle(Theme.blue).frame(width: 44, height: 44)
                        .modifier(GlassCapsule())
                }
                .accessibilityLabel("查看图表")
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("¥").font(.title2.bold())
                Text(month.expense.yuan.homeAmount)
                    .font(.system(size: compact ? amountSize * 32 / 37 : amountSize, weight: .bold)).tracking(-1.3)
            }
            .lineLimit(1).minimumScaleFactor(0.4)
            .padding(.top, 5).padding(.bottom, 8)
            .accessibilityElement(children: .combine)
            HStack(spacing: 13) {
                Text("较上月").foregroundStyle(Theme.muted)
                Text(month.trends?.expense?.label ?? "—").foregroundStyle(Theme.blue)
            }
            .font(.footnote)
            Rectangle().fill(Theme.muted.opacity(0.16)).frame(height: 1)
                .padding(.top, 15).padding(.bottom, 13)
            OverviewMetrics(incomeTitle: "本月收入", income: month.income,
                            secondTitle: "本月结余", second: month.balance)
        }
        .monospacedDigit().privacySensitive()
        .padding(19)
        .overviewBackground()
    }
}

extension View {
    func overviewBackground() -> some View {
        self.background {
            LinearGradient(colors: [Theme.adaptive(0xffffff, 0x202939), Theme.adaptive(0xdfedff, 0x112950)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay { Waves() }
        }
        .clipShape(RoundedRectangle(cornerRadius: 23))
    }
}

struct OverviewMetrics: View {
    let incomeTitle: String
    let income: Money
    let secondTitle: String
    let second: Money
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) :
            AnyLayout(HStackLayout(spacing: 11))
        layout {
            metric(incomeTitle, income).foregroundStyle(Theme.blue)
            metric(secondTitle, second)
                .padding(.leading, typeSize.isAccessibilitySize ? 0 : 18)
                .overlay(alignment: .leading) {
                    if !typeSize.isAccessibilitySize {
                        Rectangle().fill(Theme.muted.opacity(0.2)).frame(width: 1)
                    }
                }
        }
    }

    private func metric(_ name: String, _ amount: Money) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.footnote).foregroundStyle(Theme.muted)
            Text("¥ " + amount.yuan.homeAmount).font(.body.bold()).lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct PeriodCard: View {
    let period: HomePeriod
    let summary: Summary?
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Image(systemName: period == .today ? "sun.max" : "calendar")
                    .font(.body).foregroundStyle(period == .today ? Color.orange : Theme.blue)
                Text(period.rawValue).foregroundStyle(Theme.muted)
            }
            row("支出", summary?.expense, Theme.ink)
            row("收入", summary?.income, Theme.blue)
        }
        .font(.subheadline.bold()).monospacedDigit()
        .padding(.vertical, compact ? 12 : 14)
        .padding(.horizontal, compact ? 9 : 15)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 23))
    }

    private func row(_ name: String, _ money: Money?, _ color: Color) -> some View {
        HStack(spacing: 2) {
            Text(name).font(.caption).fixedSize()
            Spacer(minLength: 0)
            Text(money.map { "¥ " + $0.yuan.homeAmount } ?? "—")
                .foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.5).privacySensitive()
        }
    }
}
