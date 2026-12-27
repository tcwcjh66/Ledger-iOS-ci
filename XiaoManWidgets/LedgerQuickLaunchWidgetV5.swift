import SwiftUI
import WidgetKit

// MARK: - v5.0 小组件 3.0：中号「快捷入口」桌面小组件（4 个深链快捷操作）

struct LedgerQuickLaunchEntry: TimelineEntry {
    let date: Date
    let snapshot: LedgerSnapshot
}

struct LedgerQuickLaunchProvider: TimelineProvider {
    func placeholder(in context: Context) -> LedgerQuickLaunchEntry {
        LedgerQuickLaunchEntry(date: Date(), snapshot: LedgerSnapshot.placeholder)
    }
    func getSnapshot(in context: Context, completion: @escaping (LedgerQuickLaunchEntry) -> Void) {
        completion(LedgerQuickLaunchEntry(date: Date(), snapshot: SnapshotStore.load() ?? LedgerSnapshot.placeholder))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<LedgerQuickLaunchEntry>) -> Void) {
        let entry = LedgerQuickLaunchEntry(date: Date(), snapshot: SnapshotStore.load() ?? LedgerSnapshot.placeholder)
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

struct LedgerQuickLaunchWidgetV5View: View {
    let entry: LedgerQuickLaunchEntry

    private let tiles: [(title: String, subtitle: String, emoji: String, link: String, tint: Color)] = [
        ("记一笔", "3 秒入账", "✏️", "add", WColor.blue),
        ("截图记账", "支付截图识别", "📸", "autobook?clipboard=1", WColor.deepBlue),
        ("AI 管家", "预测 · 省钱模拟", "🤖", "butler", Color(wHex: 0x6C7CFF)),
        ("报表导出", "PDF / Excel", "📤", "report", Color(wHex: 0x38BFA0))
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "book.closed.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(WColor.blue)
                    Text("Ledger · 快捷入口").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(WColor.ink)
                }
                Spacer()
                Text("\(entry.snapshot.monthTitle) 已花 \(WFormat.symbol(entry.snapshot.monthExpense))")
                    .font(.system(size: 11, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(WColor.sub)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(Array(tiles.enumerated()), id: \.offset) { _, tile in
                    Link(destination: URL(string: "\(LedgerShared.deepLinkScheme)://\(tile.link)")!) {
                        HStack(spacing: 7) {
                            Text(tile.emoji).font(.system(size: 19))
                                .frame(width: 32, height: 32)
                                .background(tile.tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(tile.title).font(.system(size: 12.5, weight: .bold, design: .rounded)).foregroundStyle(WColor.ink).lineLimit(1)
                                Text(tile.subtitle).font(.system(size: 9.5, weight: .medium)).foregroundStyle(WColor.sub).lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.62), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
        }
        .padding(14)
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(wHex: 0xFFFFFF), Color(wHex: 0xE6F3FF), Color(wHex: 0xC7E4FF)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

struct LedgerQuickLaunchWidgetV5: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LedgerQuickLaunchWidgetV5", provider: LedgerQuickLaunchProvider()) { entry in
            LedgerQuickLaunchWidgetV5View(entry: entry)
        }
        .configurationDisplayName("Ledger 快捷入口")
        .description("桌面直接记一笔、截图记账、叫 AI 管家或导出报表。")
        .supportedFamilies([.systemMedium])
    }
}