import SwiftUI
import WidgetKit

struct Snapshot: TimelineEntry {
    let date: Date
    let summary: WidgetSummary?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Snapshot { Snapshot(date: Date(), summary: nil) }

    func getSnapshot(in context: Context, completion: @escaping (Snapshot) -> Void) {
        completion(placeholder(in: context))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Snapshot>) -> Void) {
        let now = Date()
        let calendar = WidgetSummary.calendar
        var entries = [Snapshot(date: now, summary: nil)]
        if let summary = WidgetSummary.current,
           calendar.isDate(summary.date, equalTo: now, toGranularity: .month),
           let end = calendar.dateInterval(of: .month, for: now)?.end {
            entries = [Snapshot(date: now, summary: summary), Snapshot(date: end, summary: nil)]
        }
        completion(Timeline(entries: entries, policy: .never))
    }
}

struct OverviewWidgetView: View {
    let entry: Snapshot
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .accessoryCircular {
                Image(systemName: "plus.circle.fill").font(.title).accessibilityLabel("记一笔")
            } else if family == .accessoryRectangular {
                Label("记一笔", systemImage: "plus.circle")
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("本月").bold()
                        Spacer()
                        Label("记一笔", systemImage: "plus.circle.fill").foregroundStyle(.teal)
                    }
                    Text("收入  " + (entry.summary?.income ?? "••••")).privacySensitive()
                    Text("支出  " + (entry.summary?.expense ?? "••••")).privacySensitive()
                    if let summary = entry.summary {
                        Text(summary.date, style: .relative).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .font(.subheadline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .containerBackground(.background, for: .widget)
        .widgetURL(WidgetSummary.recordURL)
    }
}

@main
struct KetheWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "KetheOverview", provider: Provider()) { entry in
            OverviewWidgetView(entry: entry)
        }
        .configurationDisplayName("Kethe 记一笔")
        .description("查看本月收支，轻点进入记账。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}
