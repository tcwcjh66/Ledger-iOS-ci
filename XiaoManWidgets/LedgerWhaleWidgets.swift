import WidgetKit
import SwiftUI

// MARK: - v3.2 趣味小组件：小鲸鱼喂食 / 连续记账天数 / 每日花钱箴言

struct WhaleWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: LedgerSnapshot
}

struct WhaleWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> WhaleWidgetEntry { WhaleWidgetEntry(date: Date(), snapshot: .placeholder) }
    func getSnapshot(in context: Context, completion: @escaping (WhaleWidgetEntry) -> Void) {
        completion(WhaleWidgetEntry(date: Date(), snapshot: SnapshotStore.load() ?? .placeholder))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<WhaleWidgetEntry>) -> Void) {
        let entry = WhaleWidgetEntry(date: Date(), snapshot: SnapshotStore.load() ?? .placeholder)
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

struct LedgerWhaleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LedgerWhaleWidget", provider: WhaleWidgetProvider()) { entry in
            LedgerWhaleWidgetView(entry: entry)
        }
        .configurationDisplayName("Ledger 小鲸鱼")
        .description("小鲸鱼的连续记账天数、小鱼干、今天能不能喂鱼，还有每日花钱箴言。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct LedgerWhaleWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WhaleWidgetEntry

    var body: some View {
        switch family {
        case .systemSmall: smallView
        case .systemMedium: mediumView
        case .accessoryCircular: circularView
        case .accessoryRectangular: rectangularView
        case .accessoryInline: inlineView
        default: smallView
        }
    }

    private var streak: Int { entry.snapshot.streakDays ?? 1 }
    private var fish: Int { entry.snapshot.mascotFish ?? 12 }
    private var level: Int { entry.snapshot.mascotLevel ?? 1 }
    private var title: String { entry.snapshot.mascotTitle ?? "记账小鲸鱼" }
    private var accessory: String { entry.snapshot.mascotAccessory ?? "" }
    private var fedToday: Bool { entry.snapshot.fedToday ?? false }
    private var motto: String { entry.snapshot.mascotMotto ?? "每天记一笔，快乐多一点。" }

    private var smallView: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        Circle().fill(LinearGradient(colors: [Color(wHex: 0xA9F7E0), Color(wHex: 0x6FD3FF)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        Circle().fill(.white.opacity(0.3)).frame(width: 22, height: 22).offset(x: -9, y: -10)
                        Text("🐳").font(.system(size: 27))
                        if !accessory.isEmpty {
                            Text(accessory).font(.system(size: 16)).offset(x: 12, y: -9)
                        }
                    }
                    .frame(width: 48, height: 48)
                }
                Spacer(minLength: 2)
                VStack(alignment: .trailing, spacing: 1) {
                    Text("Lv.\(level)").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(WColor.blue)
                    Text("\(streak) 天").font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundStyle(WColor.ink)
                    Text("连续记账").font(.system(size: 9, weight: .semibold)).foregroundStyle(WColor.sub)
                }
            }
            Text(title).font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(WColor.ink).lineLimit(1).minimumScaleFactor(0.75)
            HStack(spacing: 5) {
                Text("🐟 \(fish)").font(.system(size: 11.5, weight: .heavy, design: .rounded)).foregroundStyle(WColor.ink)
                Spacer(minLength: 0)
                Text(fedToday ? "今天已喂 ✓" : "今天可喂 🍽️")
                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                    .foregroundStyle(fedToday ? WColor.sub : WColor.blue)
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(.white.opacity(0.75), in: Capsule())
            }
        }
        .padding(2)
        .widgetURL(URL(string: "xiaoman://me"))
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(wHex: 0xFFFFFF), Color(wHex: 0xEAF9FF), Color(wHex: 0xF3EEFF)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private var mediumView: some View {
        HStack(spacing: 12) {
            VStack(spacing: 3) {
                ZStack(alignment: .topTrailing) {
                    ZStack {
                        Circle().fill(LinearGradient(colors: [Color(wHex: 0xFFE0B8), Color(wHex: 0x6FD3FF)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        Text("🐳").font(.system(size: 32))
                        if !accessory.isEmpty { Text(accessory).font(.system(size: 17)).offset(x: 12, y: -10) }
                    }
                    .frame(width: 56, height: 56)
                }
                Text("Lv.\(level) \(title)").font(.system(size: 10.5, weight: .bold, design: .rounded)).foregroundStyle(WColor.sub).lineLimit(1).minimumScaleFactor(0.7)
            }
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Text("🔥 连续 \(streak) 天").font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(WColor.ink)
                    Text("🐟 \(fish)").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(WColor.ink)
                        .padding(.horizontal, 6).padding(.vertical, 2).background(.white.opacity(0.8), in: Capsule())
                }
                Text(motto).font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(WColor.sub).lineLimit(2).minimumScaleFactor(0.85)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(WColor.track)
                        Capsule().fill(LinearGradient(colors: [Color(wHex: 0x7AD7FF), Color(wHex: 0x8E9BFF)], startPoint: .leading, endPoint: .trailing))
                            .frame(width: max(8, geo.size.width * CGFloat(min(1.0, entry.snapshot.budgetProgress))))
                    }
                }.frame(height: 7)
                Text(fedToday ? "小鲸鱼今天吃饱啦 ✓" : "小鲸鱼肚子饿啦，点进来喂它 🐟").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(fedToday ? WColor.sub : WColor.blue)
            }
        }
        .padding(2)
        .widgetURL(URL(string: "xiaoman://me"))
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(wHex: 0xFFFFFF), Color(wHex: 0xEEFAFF), Color(wHex: 0xF1EBFF)], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }

    private var circularView: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 0) {
                Text("🐳").font(.system(size: 15))
                Text("\(streak)天").font(.system(size: 15, weight: .heavy, design: .rounded))
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }

    private var rectangularView: some View {
        HStack(spacing: 6) {
            Text("🐳").font(.system(size: 24))
            VStack(alignment: .leading, spacing: 1) {
                Text("连续记账 \(streak) 天").font(.system(size: 13, weight: .heavy, design: .rounded))
                Text("Lv.\(level) · 🐟 \(fish) · \(fedToday ? "今天已喂" : "今天可喂")").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
            }
        }
        .containerBackground(for: .widget) { Color.clear }
    }

    private var inlineView: some View {
        Label("连续 \(streak) 天 · 🐟 \(fish)", systemImage: "sparkles")
    }
}
