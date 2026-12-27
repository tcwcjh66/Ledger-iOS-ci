import WidgetKit
import SwiftUI

// Ledger Watch 表盘/小组件：预算进度环（需要 watchOS Widget Extension target，把本文件与 WatchPayload.swift 加入）

struct WatchBudgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WatchSnapshot
}

struct WatchBudgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> WatchBudgetEntry { WatchBudgetEntry(date: Date(), snapshot: .placeholder) }
    func getSnapshot(in context: Context, completion: @escaping (WatchBudgetEntry) -> Void) {
        completion(WatchBudgetEntry(date: Date(), snapshot: WatchStore.loadSnapshot() ?? .placeholder))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<WatchBudgetEntry>) -> Void) {
        let entry = WatchBudgetEntry(date: Date(), snapshot: WatchStore.loadSnapshot() ?? .placeholder)
        completion(Timeline(entries: [entry], policy: .after(Date().addingTimeInterval(1800))))
    }
}

struct WatchBudgetWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchBudgetEntry

    var body: some View {
        let s = entry.snapshot
        if family == .accessoryCircular {
            Gauge(value: min(1, s.budgetProgress)) {
                Image(systemName: "yensign")
            } currentValueLabel: {
                Text("\(Int(min(999, s.budgetProgress * 100)))%").font(.system(size: 13, weight: .heavy, design: .rounded))
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .containerBackground(for: .widget) { Color.clear }
        } else {
            HStack(spacing: 8) {
                Image(systemName: "yensign.circle.fill").foregroundStyle(Color(red: 0.24, green: 0.65, blue: 1.0))
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(s.monthTitle)已花").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    Text("¥\(String(format: "%.0f", s.monthExpense))").font(.system(size: 16, weight: .heavy, design: .rounded))
                }
                Spacer()
                if s.totalBudget > 0 {
                    Text(s.budgetRemaining >= 0 ? "剩 ¥\(String(format: "%.0f", s.budgetRemaining))" : "超 ¥\(String(format: "%.0f", -s.budgetRemaining))")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                }
            }
            .containerBackground(for: .widget) { Color.clear }
        }
    }
}

struct WatchBudgetWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LedgerWatchBudget", provider: WatchBudgetProvider()) { entry in
            WatchBudgetWidgetView(entry: entry)
        }
        .configurationDisplayName("Ledger 预算")
        .description("本月预算使用率与剩余，一抬腕就知道。")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

@main
struct LedgerWatchWidgetsBundle: WidgetBundle {
    var body: some Widget { WatchBudgetWidget() }
}
