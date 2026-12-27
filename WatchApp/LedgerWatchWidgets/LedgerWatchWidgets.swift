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

// MARK: - v7.0 Watch 独立端 3.0：今日可花额度 complication

struct WatchSafeTodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WatchBudgetEntry

    var body: some View {
        let s = entry.snapshot
        let safe = max(0, s.dailyAvailable)
        if family == .accessoryCircular {
            Gauge(value: min(1, s.budgetProgress)) {
                Image(systemName: "yensign")
            } currentValueLabel: {
                Text("¥\(Int(safe.rounded()))")
                    .font(.system(size: 12, weight: .heavy, design: .rounded))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .containerBackground(for: .widget) { Color.clear }
        } else if family == .accessoryInline {
            Label("今日可花 ¥\(Int(safe.rounded()))", systemImage: "sparkles")
                .containerBackground(for: .widget) { Color.clear }
        } else {
            HStack(spacing: 8) {
                Image(systemName: "sparkles").foregroundStyle(Color(red: 0.24, green: 0.65, blue: 1.0))
                VStack(alignment: .leading, spacing: 1) {
                    Text("今日可花").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                    Text("¥\(String(format: "%.0f", safe))").font(.system(size: 17, weight: .heavy, design: .rounded))
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 1) {
                    Text("本月剩").font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                    Text("¥\(Int(max(0, s.budgetRemaining).rounded()))").font(.system(size: 12, weight: .bold, design: .rounded))
                }
            }
            .containerBackground(for: .widget) { Color.clear }
        }
    }
}

struct WatchSafeTodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LedgerWatchSafeToday", provider: WatchBudgetProvider()) { entry in
            WatchSafeTodayWidgetView(entry: entry)
        }
        .configurationDisplayName("Ledger 今日可花")
        .description("按本月剩余预算和剩余天数，抬腕看到今天还能放心花多少。")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

@main
struct LedgerWatchWidgetsBundle: WidgetBundle {
    var body: some Widget {
        WatchBudgetWidget()
        WatchSafeTodayWidget()
    }
}
