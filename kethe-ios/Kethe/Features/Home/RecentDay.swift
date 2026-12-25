import SwiftUI

struct RecentDay: Identifiable {
    let id: Date?
    let items: [Entry]

    static func groups(_ entries: [Entry], limit: Int = 3) -> [RecentDay] {
        let byDay = Dictionary(grouping: entries) { entry in
            LedgerTime.parse(entry.transactionTime).map { LedgerTime.calendar.startOfDay(for: $0) }
        }
        return byDay.keys.sorted { ($0 ?? .distantPast) > ($1 ?? .distantPast) }
            .prefix(limit).map { RecentDay(id: $0, items: byDay[$0] ?? []) }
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
            RecentDayHeader(day: day)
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
}

struct RecentDayHeader: View {
    let day: RecentDay
    var partial = false

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack { date; Spacer(); totals }
            VStack(alignment: .leading) { date; totals }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 15).padding(.vertical, 13)
        .background(Theme.canvas.opacity(0.36))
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
            if partial { Text("已加载").foregroundStyle(Theme.muted) }
            Text("支出 " + day.total(.expense).homeAmount).foregroundStyle(Theme.muted)
            Text("收入 " + day.total(.income).homeAmount).foregroundStyle(Theme.blue)
        }.font(.caption2).monospacedDigit().privacySensitive()
    }
}

extension Entry {
    private func joined(_ parts: String?...) -> String {
        parts.compactMap { $0?.trimmed }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var rowTitle: String {
        if transactionType == .transfer { return "转账" }
        let title = joined(parentCategoryName, categoryName)
        return title.isEmpty ? "未分类" : title
    }

    var rowSubject: String {
        var account = accountName.isEmpty ? "未知账户" : accountName
        if transactionType == .transfer {
            account += " → " + (targetAccountName.flatMap { $0.isEmpty ? nil : $0 } ?? "未知账户")
        }
        guard timePrecision != 1, let date = LedgerTime.parse(transactionTime) else { return account }
        return joined(LedgerTime.label(date, format: "HH:mm"), account)
    }

    var rowDetails: String { joined(memberName, merchantName, remark) }
}

struct RecentRow: View {
    let entry: Entry
    @Environment(\.dynamicTypeSize) private var typeSize

    private var amountColor: Color {
        switch entry.transactionType {
        case .expense: Theme.ink
        case .income: Theme.adaptive(0x168357, 0x53d49a)
        case .transfer: Theme.muted
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            EntryIcon(entry: entry)
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading)) :
                AnyLayout(HStackLayout(spacing: 8))
            layout {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.rowTitle).font(.callout.weight(.semibold)).foregroundStyle(Theme.ink)
                    Text(entry.rowSubject).foregroundStyle(Theme.muted)
                    let details = entry.rowDetails
                    if !details.isEmpty {
                        Text(details).foregroundStyle(Theme.muted)
                    }
                }
                .font(.footnote).lineLimit(typeSize.isAccessibilitySize ? nil : 1)
                .frame(maxWidth: .infinity, alignment: .leading)
                let sign = entry.transactionType == .income ? "+" : entry.transactionType == .expense ? "−" : ""
                Text(sign + "¥ " + entry.amount.yuan.homeAmount)
                    .font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.5)
                    .foregroundStyle(amountColor).monospacedDigit().layoutPriority(1)
            }
        }
        .padding(.horizontal, 15).padding(.vertical, 10)
        .frame(minHeight: 88)
        .contentShape(Rectangle()).privacySensitive()
        .accessibilityElement(children: .combine)
    }
}
