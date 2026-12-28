import WidgetKit
import SwiftUI

// MARK: - 小组件数据源：只读主 App 写入 App Group 的快照，读不到就回退到占位数据

struct LedgerEntry: TimelineEntry {
    let date: Date
    let snapshot: LedgerSnapshot
}

struct LedgerProvider: TimelineProvider {
    func placeholder(in context: Context) -> LedgerEntry {
        LedgerEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (LedgerEntry) -> Void) {
        completion(LedgerEntry(date: Date(), snapshot: SnapshotStore.load() ?? .placeholder))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LedgerEntry>) -> Void) {
        let entry = LedgerEntry(date: Date(), snapshot: SnapshotStore.load() ?? .placeholder)
        let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }
}

enum WColor {
    static let blue = Color(wHex: 0x3EA5FF)
    static let deepBlue = Color(wHex: 0x55A8FF)
    static let ink = Color(wHex: 0x17335E)
    static let sub = Color(wHex: 0x5F7699)
    static let track = Color(wHex: 0x3EA5FF).opacity(0.12)
}

enum WFormat {
    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.numberStyle = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        return f
    }()

    /// ¥1,827.89 / −¥12.00
    static func symbol(_ v: Double) -> String {
        let r = (v * 100).rounded() / 100
        let body = formatter.string(from: NSNumber(value: abs(r))) ?? String(format: "%.2f", abs(r))
        return (r < 0 ? "−¥" : "¥") + body
    }
}

extension Color {
    init(wHex: UInt32) {
        self.init(.sRGB,
                  red: Double((wHex >> 16) & 0xFF) / 255,
                  green: Double((wHex >> 8) & 0xFF) / 255,
                  blue: Double(wHex & 0xFF) / 255, opacity: 1)
    }
}

// MARK: - Widget 声明

struct XiaoManLedgerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: LedgerShared.widgetKind, provider: LedgerProvider()) { entry in
            XiaoManWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Ledger")
        .description("不用打开 App，也能看到本月支出、预算进度、净资产与存钱目标。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

@main
struct XiaoManWidgetsBundle: WidgetBundle {
    var body: some Widget {
        XiaoManLedgerWidget()
        LedgerQuickLaunchWidgetV5()
        LedgerWhaleWidget()
        LedgerAskWidget()
        LedgerLiveActivityWidget()
        LedgerQuickAddControl()
        LedgerCashflowControl()
        LedgerAskControl()
        LedgerBudgetControl()
        LedgerReportControl()
        LedgerSafeTodayWidgetV7()
        LedgerV7GlanceWidget()
        LedgerReconcileControlV7()
        LedgerV75CoachControl()
        LedgerV8StudioControl()
        LedgerV8DirectorControl()
    }
}

// MARK: - 入口视图

struct XiaoManWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LedgerEntry

    var body: some View {
        content
            .widgetURL(URL(string: "\(LedgerShared.deepLinkScheme)://home"))
            .containerBackground(for: .widget) { background }
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .systemSmall:
            SmallWidgetView(snapshot: entry.snapshot)
        case .systemMedium:
            MediumWidgetView(snapshot: entry.snapshot)
        case .accessoryRectangular:
            AccessoryRectangularView(snapshot: entry.snapshot)
        case .accessoryCircular:
            AccessoryCircularView(snapshot: entry.snapshot)
        case .accessoryInline:
            AccessoryInlineView(snapshot: entry.snapshot)
        default:
            SmallWidgetView(snapshot: entry.snapshot)
        }
    }

    @ViewBuilder
    private var background: some View {
        switch family {
        case .accessoryRectangular, .accessoryCircular, .accessoryInline:
            Color.clear
        default:
            ZStack {
                LinearGradient(colors: [Color(wHex: 0xFFFFFF), Color(wHex: 0xEAF4FF), Color(wHex: 0xCFE4FF)],
                               startPoint: .top, endPoint: .bottom)
                Circle().fill(Color(wHex: 0x9BDCFF).opacity(0.30))
                    .frame(width: 160, height: 160).blur(radius: 36).offset(x: 70, y: -60)
            }
        }
    }
}

// MARK: - 小尺寸：本月支出 + 预算进度

struct SmallWidgetView: View {
    let snapshot: LedgerSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(LinearGradient(colors: [Color(wHex: 0x3AA4FF), WColor.blue], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Text("¥").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                }
                .frame(width: 22, height: 22)
                Text("\(snapshot.monthTitle)支出")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(WColor.sub)
                Spacer(minLength: 0)
            }
            Text(WFormat.symbol(snapshot.monthExpense))
                .font(.system(size: 24, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(WColor.ink)
                .minimumScaleFactor(0.55)
                .lineLimit(1)
                .padding(.top, 8)

            if snapshot.totalBudget > 0 {
                ProgressView(value: min(1, snapshot.budgetProgress))
                    .progressViewStyle(.linear)
                    .tint(snapshot.budgetProgress > 1 ? Color(wHex: 0xFF9F0A) : WColor.blue)
                    .padding(.top, 8)
                Text(snapshot.budgetRemaining >= 0
                     ? "预算还剩 \(WFormat.symbol(snapshot.budgetRemaining))"
                     : "已超支 \(WFormat.symbol(-snapshot.budgetRemaining))")
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(WColor.sub)
                    .lineLimit(1)
                    .padding(.top, 5)
            } else {
                Text("还没有设置月度预算")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(WColor.sub)
                    .padding(.top, 6)
            }
            Spacer(minLength: 0)
            WidgetQuickAddRow()
        }
        .padding(0)
    }
}

// MARK: - 中尺寸：支出 + 净资产 + 分类 / 存钱目标

struct MediumWidgetView: View {
    let snapshot: LedgerSnapshot

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(snapshot.monthTitle)支出")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(WColor.sub)
                Text(WFormat.symbol(snapshot.monthExpense))
                    .font(.system(size: 26, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(WColor.ink)
                    .minimumScaleFactor(0.55)
                    .lineLimit(1)
                    .padding(.top, 4)
                if snapshot.totalBudget > 0 {
                    ProgressView(value: min(1, snapshot.budgetProgress))
                        .progressViewStyle(.linear)
                        .tint(snapshot.budgetProgress > 1 ? Color(wHex: 0xFF9F0A) : WColor.blue)
                        .padding(.top, 8)
                    Text(snapshot.budgetRemaining >= 0
                         ? "预算还剩 \(WFormat.symbol(snapshot.budgetRemaining))"
                         : "已超支 \(WFormat.symbol(-snapshot.budgetRemaining))")
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(WColor.sub)
                        .padding(.top, 5)
                }
                Spacer(minLength: 0)
                Text("收入 \(WFormat.symbol(snapshot.monthIncome)) · \(snapshot.monthCount) 笔")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(WColor.sub)
                    .lineLimit(1)
                WidgetQuickAddRow()
                    .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 8) {
                infoRow(icon: snapshot.topCategoryIcon, title: snapshot.topCategoryName,
                        value: WFormat.symbol(snapshot.topCategoryAmount))
                infoRow(icon: "💎", title: "净资产", value: WFormat.symbol(snapshot.netWorth))
                if snapshot.goalCount > 0 {
                    infoRow(icon: "🐷", title: "存钱目标", value: "\(WFormat.symbol(snapshot.goalSaved)) / \(WFormat.symbol(snapshot.goalTarget))")
                } else {
                    infoRow(icon: "🐷", title: "存钱目标", value: "去设一个")
                }
            }
            .padding(10)
            .frame(maxWidth: 150, alignment: .leading)
            .background(Color.white.opacity(0.66), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.9), lineWidth: 1)
            }
        }
    }

    private func infoRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 5) {
            Text(icon).font(.system(size: 12))
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 10, weight: .medium)).foregroundStyle(WColor.sub).lineLimit(1)
                Text(value)
                    .font(.system(size: 12.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(WColor.ink)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
            }
        }
    }
}

// MARK: - 锁屏矩形：本月支出 + 预算

struct AccessoryRectangularView: View {
    let snapshot: LedgerSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: "yensign.circle.fill")
                Text("Ledger · \(snapshot.monthTitle)支出").font(.system(size: 11, weight: .semibold))
            }
            .widgetAccentable()
            Text(WFormat.symbol(snapshot.monthExpense))
                .font(.system(size: 20, weight: .heavy, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if snapshot.totalBudget > 0 {
                Text(snapshot.budgetRemaining >= 0
                     ? "预算还剩 \(WFormat.symbol(snapshot.budgetRemaining)) · \(Int(min(999, (snapshot.budgetProgress * 100).rounded())))%"
                     : "已超支 \(WFormat.symbol(-snapshot.budgetRemaining))")
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            } else {
                Text("净资产 \(WFormat.symbol(snapshot.netWorth))")
                    .font(.system(size: 11, weight: .medium))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 锁屏单行：本月支出 + 预算状态（v4.0）

struct AccessoryInlineView: View {
    let snapshot: LedgerSnapshot

    var body: some View {
        if snapshot.totalBudget > 0 {
            Label("\(snapshot.monthTitle) \(WFormat.symbol(snapshot.monthExpense)) · \(snapshot.budgetRemaining >= 0 ? "剩" : "超")\(WFormat.symbol(abs(snapshot.budgetRemaining)))",
                  systemImage: snapshot.budgetProgress > 1 ? "exclamationmark.triangle.fill" : "yensign.circle.fill")
        } else {
            Label("\(snapshot.monthTitle)支出 \(WFormat.symbol(snapshot.monthExpense))", systemImage: "yensign.circle.fill")
        }
    }
}

// MARK: - 锁屏圆形：预算使用百分比环

struct AccessoryCircularView: View {
    let snapshot: LedgerSnapshot

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            Circle()
                .stroke(Color.primary.opacity(0.18), lineWidth: 4)
            Circle()
                .trim(from: 0, to: CGFloat(min(1, max(0, snapshot.budgetProgress))))
                .stroke(Color.primary, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(Int(min(999, (snapshot.budgetProgress * 100).rounded())))%")
                    .font(.system(size: 15, weight: .heavy, design: .rounded).monospacedDigit())
                Text("预算").font(.system(size: 8, weight: .semibold))
            }
            .widgetAccentable()
        }
    }
}

