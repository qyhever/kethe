import SwiftUI

struct RecentDay: Identifiable {
    let id: Date?
    let items: [Entry]

    static func groups(_ entries: [Entry]) -> [RecentDay] {
        let byDay = Dictionary(grouping: entries) { entry in
            LedgerTime.parse(entry.transactionTime).map { LedgerTime.calendar.startOfDay(for: $0) }
        }
        return byDay.keys.sorted { ($0 ?? .distantPast) > ($1 ?? .distantPast) }
            .prefix(3).map { RecentDay(id: $0, items: byDay[$0] ?? []) }
    }

    func total(_ kind: EntryKind) -> Decimal {
        items.reduce(Decimal.zero) { $0 + ($1.transactionType == kind ? $1.amount.yuan : 0) }
    }

    var relative: String {
        guard let id else { return "" }
        let calendar = LedgerTime.calendar
        if calendar.isDateInToday(id) { return "今天" }
        if calendar.isDateInYesterday(id) { return "昨天" }
        return ""
    }
}

struct RecentDayCard: View {
    let day: RecentDay
    let open: (String) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack { date; Spacer(); totals }
                VStack(alignment: .leading) { date; totals }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 15).padding(.vertical, 13)
            .background(Theme.canvas.opacity(0.36))
            ForEach(day.items) { entry in
                if entry.id != day.items.first?.id {
                    Rectangle().fill(Theme.line).frame(height: 1)
                }
                Button { open(entry.id) } label: {
                    RecentRow(entry: entry)
                }
                .accessibilityIdentifier("recent." + entry.id)
            }
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 23))
    }

    private var date: some View {
        HStack(spacing: 13) {
            if !day.relative.isEmpty { Text(day.relative).bold() }
            Text(day.id.map { LedgerTime.label($0, format: "M 月 d 日") } ?? "未知日期")
                .foregroundStyle(Theme.muted)
        }.font(.footnote)
    }

    private var totals: some View {
        HStack(spacing: 11) {
            Text("支出 " + day.total(.expense).homeAmount).foregroundStyle(Theme.muted)
            Text("收入 " + day.total(.income).homeAmount).foregroundStyle(Theme.blue)
        }.font(.caption2).monospacedDigit().privacySensitive()
    }
}

private struct RecentRow: View {
    let entry: Entry
    @Environment(\.dynamicTypeSize) private var typeSize

    private var icon: (name: String, tint: Color) {
        if entry.transactionType == .transfer { return ("arrow.left.arrow.right", Theme.muted) }
        switch entry.iconKey ?? "" {
        case "food", "breakfast", "lunch", "dinner", "drinks", "dessert", "snack", "fruit":
            return ("fork.knife", .orange)
        case "transport", "bus", "train", "railway": return ("tram", Theme.blue)
        case "taxi", "fuel", "private-car": return ("car", Theme.blue)
        case "shopping", "shopping-other", "cart", "clothes": return ("bag", .purple)
        case "housing", "rent", "utilities": return ("house", .teal)
        case "entertainment", "movie", "music": return ("headphones", .pink)
        case "salary": return ("creditcard", Theme.blue)
        case "part-time": return ("briefcase", .teal)
        default: return (entry.transactionType == .income ? "plus.circle" : "tag", Theme.blue)
        }
    }

    private var subtitle: String {
        [entry.accounts, entry.remark?.trimmed].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon.name).font(.body)
                .foregroundStyle(icon.tint).frame(width: 38, height: 38)
                .background(icon.tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 14))
                .accessibilityHidden(true)
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) :
                AnyLayout(HStackLayout(spacing: 8))
            layout {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.categoryName ?? entry.transactionType.title).font(.subheadline)
                    Text(subtitle).font(.footnote).foregroundStyle(Theme.muted).lineLimit(1)
                }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 4) {
                    let sign = entry.transactionType == .income ? "+" : entry.transactionType == .expense ? "−" : ""
                    Text(sign + entry.amount.yuan.homeAmount)
                        .font(.callout.bold()).lineLimit(1).minimumScaleFactor(0.5)
                        .foregroundStyle(entry.transactionType == .income ? Theme.blue : Theme.ink)
                    if entry.timePrecision != 1, let time = LedgerTime.parse(entry.transactionTime) {
                        Text(LedgerTime.label(time, format: "HH:mm")).font(.footnote).foregroundStyle(Theme.muted)
                    }
                }.monospacedDigit().layoutPriority(1)
            }
        }
        .padding(.horizontal, 15).padding(.vertical, 13)
        .contentShape(Rectangle()).privacySensitive()
        .accessibilityElement(children: .combine)
    }
}
