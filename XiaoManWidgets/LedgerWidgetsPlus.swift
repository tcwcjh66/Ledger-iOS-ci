import WidgetKit
import SwiftUI
import AppIntents
import ActivityKit

// MARK: - 交互式小组件：按钮直接唤起「记一笔」（可带预设金额）

struct QuickAddIntent: AppIntent {
    static var title: LocalizedStringResource = "记一笔"
    static var openAppWhenRun: Bool = true

    @Parameter(title: "预设金额", default: 0)
    var amount: Double

    init() {}

    init(amount: Double) {
        self.amount = amount
    }

    func perform() async throws -> some IntentResult {
        QuickAddBridge.request(amount: amount > 0 ? amount : nil)
        return .result()
    }
}

// MARK: - 控制中心按钮（iOS 18+）

@available(iOS 18.0, *)
struct LedgerQuickAddControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.xiaoman.ledger.control.add") {
            ControlWidgetButton(action: QuickAddIntent()) {
                Label("记一笔", systemImage: "plus.circle.fill")
            }
        }
        .displayName("Ledger 记一笔")
        .description("从控制中心直接打开 Ledger 记一笔")
    }
}

// MARK: - 控制中心：打开现金流日历 / 打开存钱挑战（v3.4）

struct OpenCashflowControlIntent: AppIntent {
    static var title: LocalizedStringResource = "打开现金流日历"
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult & OpensIntent {
        let url = URL(string: "\(LedgerShared.deepLinkScheme)://cashflow")!
        return .result(opensIntent: OpenURLIntent(url))
    }
}

@available(iOS 18.0, *)
struct LedgerCashflowControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.xiaoman.ledger.control.cashflow") {
            ControlWidgetButton(action: OpenCashflowControlIntent()) {
                Label("现金流日历", systemImage: "calendar.badge.clock")
            }
        }
        .displayName("Ledger 现金流日历")
        .description("从控制中心查看未来 30 天账单与今天可以放心花多少")
    }
}

// MARK: - 灵动岛 / 锁屏实时预算

struct LedgerLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LedgerActivityAttributes.self) { context in
            LiveLockScreenView(state: context.state)
                .activityBackgroundTint(Color(wHex: 0x17335E).opacity(0.72))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let s = context.state
            let pct = s.totalBudget > 0 ? min(1, max(0, s.monthExpense / s.totalBudget)) : 0
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(s.monthTitle)已花").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        Text(WFormat.symbol(s.monthExpense)).font(.system(size: 18, weight: .heavy, design: .rounded).monospacedDigit())
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(s.remaining >= 0 ? "预算剩余" : "已超支").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                        Text(WFormat.symbol(abs(s.remaining)))
                            .font(.system(size: 18, weight: .heavy, design: .rounded).monospacedDigit())
                            .foregroundStyle(s.remaining >= 0 ? WColor.blue : Color(wHex: 0xFF9F0A))
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        if s.totalBudget > 0 {
                            ProgressView(value: pct)
                                .tint(s.monthExpense > s.totalBudget ? Color(wHex: 0xFF9F0A) : WColor.blue)
                            Text("日均还能花 \(WFormat.symbol(s.dailyAvailable))")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .foregroundStyle(.secondary)
                        } else {
                            Text("还没有设置月度预算，点开 Ledger 设置一下")
                                .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                        }
                        HStack(spacing: 6) {
                            Text("\(s.mascotAccessory.isEmpty ? "🐳" : "🐳") Lv.\(s.mascotLevel) \(s.mascotTitle)")
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .lineLimit(1).minimumScaleFactor(0.7)
                            Text("🔥\(s.streakDays)").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(.secondary)
                            Spacer(minLength: 2)
                            if s.fedToday {
                                Text("今天已喂 ✓").font(.system(size: 10.5, weight: .heavy, design: .rounded)).foregroundStyle(WColor.blue)
                                    .padding(.horizontal, 7).padding(.vertical, 4).background(WColor.blue.opacity(0.12), in: Capsule())
                            } else {
                                Link(destination: URL(string: "\(LedgerShared.deepLinkScheme)://mascot?feed=1")!) {
                                    Text("🍽️ 投喂").font(.system(size: 10.5, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                                        .padding(.horizontal, 8).padding(.vertical, 4).background(WColor.blue, in: Capsule())
                                }
                            }
                        }
                    }
                    .padding(.top, 2)
                }
            } compactLeading: {
                Text("🐳").font(.system(size: 15))
            } compactTrailing: {
                Text(WFormat.symbol(s.monthExpense))
                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(s.remaining >= 0 ? WColor.blue : Color(wHex: 0xFF9F0A))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } minimal: {
                Text("🐳").font(.system(size: 15))
            }
            .widgetURL(URL(string: "\(LedgerShared.deepLinkScheme)://stats"))
            .keylineTint(WColor.blue)
        }
    }
}

struct LiveLockScreenView: View {
    let state: LedgerActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "yensign.circle.fill").foregroundStyle(WColor.blue)
                    Text("Ledger · \(state.monthTitle)预算")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer()
                Text(state.totalBudget > 0 ? "\(Int(min(999, (state.monthExpense / state.totalBudget * 100).rounded())))%" : "")
                    .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.9))
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(WFormat.symbol(state.monthExpense))
                    .font(.system(size: 26, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                Text("已花").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.8))
                Spacer()
                if state.totalBudget > 0 {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(state.remaining >= 0 ? "还剩 \(WFormat.symbol(state.remaining))" : "超支 \(WFormat.symbol(-state.remaining))")
                            .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                        Text("日均可用 \(WFormat.symbol(state.dailyAvailable))")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.82))
                    }
                }
            }
            if state.totalBudget > 0 {
                ProgressView(value: min(1, max(0, state.monthExpense / state.totalBudget)))
                    .tint(state.monthExpense > state.totalBudget ? Color(wHex: 0xFFD86B) : .white)
            }
            HStack(spacing: 6) {
                Text("🐳 Lv.\(state.mascotLevel) \(state.mascotTitle)")
                    .font(.system(size: 11.5, weight: .bold, design: .rounded)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
                Text("🔥\(state.streakDays)  🐟\(state.mascotFish)").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.88))
                Spacer(minLength: 2)
                if state.fedToday {
                    Text("已喂 ✓").font(.system(size: 10.5, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                        .padding(.horizontal, 7).padding(.vertical, 3).background(.white.opacity(0.22), in: Capsule())
                } else {
                    Link(destination: URL(string: "\(LedgerShared.deepLinkScheme)://mascot?feed=1")!) {
                        Text("🍽️ 投喂").font(.system(size: 10.5, weight: .heavy, design: .rounded)).foregroundStyle(WColor.ink)
                            .padding(.horizontal, 8).padding(.vertical, 3).background(.white, in: Capsule())
                    }
                }
            }
        }
        .padding(16)
    }
}

// MARK: - 小组件内交互按钮组件（小 / 中尺寸底部）

struct WidgetQuickAddRow: View {
    var body: some View {
        HStack(spacing: 6) {
            Button(intent: QuickAddIntent()) {
                Label("记一笔", systemImage: "plus")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(WColor.blue)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.85), in: Capsule())
            }
            .buttonStyle(.plain)

            Button(intent: QuickAddIntent(amount: 15)) {
                Label("¥15", systemImage: "cup.and.saucer.fill")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundStyle(WColor.sub)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.6), in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - v3.7 控制中心 2.0：问问小账 / 年度预算 / 报告工作室

struct OpenAskControlIntent: AppIntent {
    static var title: LocalizedStringResource = "问问小账"
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult & OpensIntent {
        let url = URL(string: "\(LedgerShared.deepLinkScheme)://ask")!
        return .result(opensIntent: OpenURLIntent(url))
    }
}

@available(iOS 18.0, *)
struct LedgerAskControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.xiaoman.ledger.control.ask") {
            ControlWidgetButton(action: OpenAskControlIntent()) {
                Label("问问小账", systemImage: "bubble.left.and.text.bubble.right.fill")
            }
        }
        .displayName("Ledger 问问小账")
        .description("从控制中心直接打开自然语言查账")
    }
}

struct OpenBudgetPlanControlIntent: AppIntent {
    static var title: LocalizedStringResource = "年度预算"
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult & OpensIntent {
        let url = URL(string: "\(LedgerShared.deepLinkScheme)://budgetplan")!
        return .result(opensIntent: OpenURLIntent(url))
    }
}

@available(iOS 18.0, *)
struct LedgerBudgetControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.xiaoman.ledger.control.budget") {
            ControlWidgetButton(action: OpenBudgetPlanControlIntent()) {
                Label("年度预算", systemImage: "calendar.badge.checkmark")
            }
        }
        .displayName("Ledger 年度预算")
        .description("从控制中心打开年度 / 季度 / 家庭预算")
    }
}

struct OpenReportControlIntent: AppIntent {
    static var title: LocalizedStringResource = "报告工作室"
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult & OpensIntent {
        let url = URL(string: "\(LedgerShared.deepLinkScheme)://report")!
        return .result(opensIntent: OpenURLIntent(url))
    }
}

@available(iOS 18.0, *)
struct LedgerReportControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.xiaoman.ledger.control.report") {
            ControlWidgetButton(action: OpenReportControlIntent()) {
                Label("报告工作室", systemImage: "doc.richtext.fill")
            }
        }
        .displayName("Ledger 报告工作室")
        .description("从控制中心打开 PDF 月报与分享长图")
    }
}

// MARK: - v3.7 交互式小组件：问问小账（点击直接进入自然语言查账）

struct AskWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: LedgerSnapshot
}

struct AskWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> AskWidgetEntry { AskWidgetEntry(date: Date(), snapshot: .placeholder) }
    func getSnapshot(in context: Context, completion: @escaping (AskWidgetEntry) -> Void) {
        completion(AskWidgetEntry(date: Date(), snapshot: SnapshotStore.load() ?? .placeholder))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<AskWidgetEntry>) -> Void) {
        let entry = AskWidgetEntry(date: Date(), snapshot: SnapshotStore.load() ?? .placeholder)
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

struct LedgerAskWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LedgerAskWidget", provider: AskWidgetProvider()) { entry in
            AskWidgetView(entry: entry)
                .widgetURL(URL(string: "\(LedgerShared.deepLinkScheme)://ask"))
                .containerBackground(for: .widget) {
                    LinearGradient(colors: [Color(wHex: 0xFFFFFF), Color(wHex: 0xEAF4FF), Color(wHex: 0xCFE4FF)],
                                   startPoint: .top, endPoint: .bottom)
                }
        }
        .configurationDisplayName("Ledger 问问小账")
        .description("把「本月餐饮花了多少 / 预算还剩多少」放到桌面，点一下就能问。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct AskWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: AskWidgetEntry

    private var left: Double { max(0, entry.snapshot.totalBudget - entry.snapshot.monthExpense) }

    var body: some View {
        if family == .systemMedium { medium } else { small }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("💬").font(.system(size: 24)).frame(width: 42, height: 42)
                    .background(LinearGradient(colors: [Color(wHex: 0xA9F7E0), Color(wHex: 0x7FD8FF)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                Spacer()
                Text("问").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                    .frame(width: 24, height: 24).background(WColor.blue, in: Circle())
            }
            Text("问问小账").font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundStyle(WColor.ink)
            Text("本月餐饮花了多少？").font(.system(size: 11, weight: .bold)).foregroundStyle(WColor.blue).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            Text("本月还剩 \(WFormat.symbol(left))").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(WColor.ink)
                .lineLimit(1).minimumScaleFactor(0.65)
        }
        .padding(4)
    }

    private var medium: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text("💬 问问小账").font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundStyle(WColor.ink)
                Text("点一下，用大白话查账").font(.system(size: 11, weight: .semibold)).foregroundStyle(WColor.sub)
                Spacer(minLength: 0)
                Text("本月还剩 \(WFormat.symbol(left)) · 已花 \(WFormat.symbol(entry.snapshot.monthExpense))")
                    .font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(WColor.blue).lineLimit(1).minimumScaleFactor(0.65)
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 5) {
                queryChip("本月餐饮花了多少？")
                queryChip("这个月预算还剩多少？")
                queryChip("花得最多的分类是？")
            }
            .frame(maxWidth: .infinity)
        }
        .padding(4)
    }

    private func queryChip(_ text: String) -> some View {
        Text(text).font(.system(size: 10, weight: .bold)).foregroundStyle(WColor.ink).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 7).padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.72), in: Capsule())
    }
}
