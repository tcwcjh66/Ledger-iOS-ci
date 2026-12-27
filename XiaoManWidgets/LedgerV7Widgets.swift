import WidgetKit
import SwiftUI
import AppIntents

// MARK: - v7.0 小组件 4.0：今日可花锁屏组件 + 白蓝渐变财务速览（主屏 / StandBy）+ 对账控制中心

struct LedgerV7Entry: TimelineEntry {
    let date: Date
    let snapshot: LedgerSnapshot
}

struct LedgerV7Provider: TimelineProvider {
    func placeholder(in context: Context) -> LedgerV7Entry {
        LedgerV7Entry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (LedgerV7Entry) -> Void) {
        completion(LedgerV7Entry(date: Date(), snapshot: SnapshotStore.load() ?? .placeholder))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LedgerV7Entry>) -> Void) {
        let entry = LedgerV7Entry(date: Date(), snapshot: SnapshotStore.load() ?? .placeholder)
        let next = Calendar.current.date(byAdding: .minute, value: 20, to: Date()) ?? Date().addingTimeInterval(1200)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

private enum V7WidgetMath {
    static func daysLeft(_ date: Date = Date()) -> Int {
        let cal = Calendar.current
        let dim = cal.range(of: .day, in: .month, for: date)?.count ?? 30
        let day = cal.component(.day, from: date)
        return max(1, dim - day + 1)
    }

    static func dailySafe(_ s: LedgerSnapshot, now: Date = Date()) -> Double {
        guard s.totalBudget > 0 else { return 0 }
        return max(0, s.budgetRemaining / Double(daysLeft(now)))
    }

    /// 紧凑金额：适合锁屏圆环 / 单行
    static func compact(_ v: Double) -> String {
        if v >= 10000 { return String(format: "¥%.1f万", v / 10000) }
        if v >= 100 { return "¥\(Int(v.rounded()))" }
        return "¥\(String(format: "%.1f", v))"
    }
}

// MARK: 锁屏 / 表盘：今日可花额度

struct LedgerSafeTodayWidgetV7: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LedgerSafeTodayV7", provider: LedgerV7Provider()) { entry in
            LedgerSafeTodayEntryView(entry: entry)
                .widgetURL(URL(string: "\(LedgerShared.deepLinkScheme)://budget"))
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Ledger 今日可花")
        .description("按剩余预算与本月剩余天数，显示今天可以放心花的额度。")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct LedgerSafeTodayEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LedgerV7Entry

    var body: some View {
        let safe = V7WidgetMath.dailySafe(entry.snapshot)
        if family == .accessoryCircular {
            ZStack {
                AccessoryWidgetBackground()
                Circle().stroke(Color.primary.opacity(0.18), lineWidth: 4)
                Circle()
                    .trim(from: 0, to: CGFloat(min(1, max(0, entry.snapshot.budgetProgress))))
                    .stroke(Color.primary, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 1) {
                    Text(V7WidgetMath.compact(entry.snapshot.totalBudget > 0 ? safe : entry.snapshot.monthExpense))
                        .font(.system(size: 12, weight: .heavy, design: .rounded).monospacedDigit())
                        .minimumScaleFactor(0.55)
                        .lineLimit(1)
                    Text(entry.snapshot.totalBudget > 0 ? "今日可花" : "本月支出")
                        .font(.system(size: 8, weight: .semibold))
                        .lineLimit(1)
                }
                .widgetAccentable()
                .padding(4)
            }
        } else if family == .accessoryInline {
            Label(entry.snapshot.totalBudget > 0 ? "今日可花 \(WFormat.symbol(safe))" : "本月支出 \(WFormat.symbol(entry.snapshot.monthExpense))",
                  systemImage: "sparkles")
        } else {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                    Text("Ledger · 今日可花").font(.system(size: 11, weight: .semibold))
                }
                .widgetAccentable()
                Text(entry.snapshot.totalBudget > 0 ? WFormat.symbol(safe) : "未设预算")
                    .font(.system(size: 20, weight: .heavy, design: .rounded).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                Text(entry.snapshot.totalBudget > 0
                     ? "预算剩 \(WFormat.symbol(max(0, entry.snapshot.budgetRemaining))) · \(V7WidgetMath.daysLeft()) 天"
                     : "本月已花 \(WFormat.symbol(entry.snapshot.monthExpense))")
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: 主屏 / StandBy：白蓝渐变财务速览 + 深链入口

struct LedgerV7GlanceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LedgerV7GlanceWidget", provider: LedgerV7Provider()) { entry in
            LedgerV7GlanceView(entry: entry)
        }
        .configurationDisplayName("Ledger 7.0 速览")
        .description("今日可花、本月支出与 v7 新中心快捷入口，支持主屏与待机 StandBy。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct LedgerV7GlanceView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LedgerV7Entry

    var body: some View {
        let s = entry.snapshot
        let safe = V7WidgetMath.dailySafe(s)
        Group {
            if family == .systemSmall {
                smallBody(s, safe: safe)
                    .widgetURL(URL(string: "\(LedgerShared.deepLinkScheme)://forecast7"))
            } else {
                mediumBody(s, safe: safe)
            }
        }
        .containerBackground(for: .widget) {
            ZStack {
                LinearGradient(colors: [Color.white, Color(wHex: 0xEEF7FF), Color(wHex: 0xD6EAFF)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(Color(wHex: 0x8ED1FF).opacity(0.32))
                    .frame(width: 150, height: 150).blur(radius: 34).offset(x: 72, y: -62)
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(Color.white.opacity(0.35))
                    .padding(4)
            }
        }
    }

    private func smallBody(_ s: LedgerSnapshot, safe: Double) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Text("🪩").font(.system(size: 15))
                Text("Ledger 7.0").font(.system(size: 11.5, weight: .heavy, design: .rounded)).foregroundStyle(WColor.ink)
                Spacer(minLength: 0)
                Text("AI").font(.system(size: 9, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(WColor.blue, in: Capsule())
            }
            Text(s.totalBudget > 0 ? "今日可花" : "本月支出")
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .foregroundStyle(WColor.sub)
                .padding(.top, 8)
            Text(WFormat.symbol(s.totalBudget > 0 ? safe : s.monthExpense))
                .font(.system(size: 23, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(WColor.ink)
                .minimumScaleFactor(0.55)
                .lineLimit(1)
                .padding(.top, 1)
            if s.totalBudget > 0 {
                ProgressView(value: min(1, s.budgetProgress))
                    .progressViewStyle(.linear)
                    .tint(s.budgetProgress > 1 ? Color(wHex: 0xFF9F0A) : WColor.blue)
                    .padding(.top, 7)
                Text("预算剩 \(WFormat.symbol(s.budgetRemaining))")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(s.budgetRemaining >= 0 ? WColor.sub : Color(wHex: 0xFF9F0A))
                    .lineLimit(1)
                    .padding(.top, 4)
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                Image(systemName: "sparkles").font(.system(size: 10, weight: .bold))
                Text("预测 · 对账 · AI").font(.system(size: 10.5, weight: .bold, design: .rounded))
            }
            .foregroundStyle(WColor.blue)
        }
        .padding(2)
    }

    private func mediumBody(_ s: LedgerSnapshot, safe: Double) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text("🪩").font(.system(size: 15))
                    Text("Ledger 7.0 · AI 原生").font(.system(size: 11.5, weight: .heavy, design: .rounded)).foregroundStyle(WColor.ink)
                }
                Text(s.totalBudget > 0 ? "今日可花" : "本月支出")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(WColor.sub)
                Text(WFormat.symbol(s.totalBudget > 0 ? safe : s.monthExpense))
                    .font(.system(size: 26, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(WColor.ink)
                    .minimumScaleFactor(0.55)
                    .lineLimit(1)
                Text("本月支出 \(WFormat.symbol(s.monthExpense)) · 预算 \(WFormat.symbol(s.totalBudget))")
                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(WColor.sub)
                    .lineLimit(1)
                Spacer(minLength: 0)
                ProgressView(value: min(1, s.budgetProgress))
                    .progressViewStyle(.linear)
                    .tint(s.budgetProgress > 1 ? Color(wHex: 0xFF9F0A) : WColor.blue)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 7) {
                linkRow(title: "对账中心 2.0", subtitle: "账单去重补录", icon: "checklist", host: "reconcile7")
                linkRow(title: "12 个月预测", subtitle: "现金流压力测试", icon: "chart.line.uptrend.xyaxis", host: "forecast7")
                linkRow(title: "订阅雷达 2.0", subtitle: "查涨价与闲置", icon: "dot.radiowaves.left.and.right", host: "radar7")
            }
            .frame(width: 142)
        }
        .padding(2)
    }

    private func linkRow(title: String, subtitle: String, icon: String, host: String) -> some View {
        Link(destination: URL(string: "\(LedgerShared.deepLinkScheme)://\(host)")!) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(WColor.blue, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(WColor.ink).lineLimit(1)
                    Text(subtitle).font(.system(size: 8.8, weight: .medium, design: .rounded)).foregroundStyle(WColor.sub).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.9), lineWidth: 0.8))
        }
    }
}

// MARK: 控制中心：一键打开对账中心 2.0（iOS 18+）

struct OpenReconcileControlIntentV7: AppIntent {
    static var title: LocalizedStringResource = "打开对账中心"
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & OpensIntent {
        let url = URL(string: "\(LedgerShared.deepLinkScheme)://reconcile7")!
        return .result(opensIntent: OpenURLIntent(url))
    }
}

@available(iOS 18.0, *)
struct LedgerReconcileControlV7: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.xiaoman.ledger.control.reconcile7") {
            ControlWidgetButton(action: OpenReconcileControlIntentV7()) {
                Label("对账中心", systemImage: "checklist")
            }
        }
        .displayName("Ledger 对账中心 2.0")
        .description("从控制中心直达对账中心，补录微信 / 支付宝缺失流水")
    }
}