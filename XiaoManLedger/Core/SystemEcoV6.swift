import Foundation

// MARK: - v6.0 系统生态 4.0：灵动岛 / 锁屏 / 控制中心 / Siri / Watch 的统一能力目录与状态计算

struct WeeklySpentV6: Equatable, Sendable {
    var total: Double
    var count: Int
    var weekStartKey: String
    var weekEndKey: String
}

struct SystemEntryV6: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var subtitle: String
    var icon: String
    var phrase: String
    var deepLinkHost: String
    var tip: String
    var isActive: Bool
}

struct SystemEcoStatusV6: Equatable, Sendable {
    var liveActivityOn: Bool
    var todaySpent: Double
    var monthSpent: Double
    var budget: Double
    var budgetRemaining: Double
    var safeToday: Double
    var weekly: WeeklySpentV6
    var entries: [SystemEntryV6]
    var activeCount: Int
    var summary: String
}

enum SystemEcoV6 {

    static func deepLink(_ host: String) -> String {
        "\(LedgerShared.deepLinkScheme)://\(host)"
    }

    static func weeklySpent(txs: [Tx], now: Date = Date()) -> WeeklySpentV6 {
        var cal = DateKey.calendar
        cal.firstWeekday = 2
        let interval = cal.dateInterval(of: .weekOfYear, for: now)
        let start = DateKey.key(from: interval?.start ?? now)
        let end = DateKey.key(from: interval?.end.addingTimeInterval(-1) ?? now)
        let scoped = txs.filter { $0.type == .expense && $0.goalId == nil && $0.date >= start && $0.date <= end }
        return WeeklySpentV6(total: Money.round2(scoped.reduce(0) { $0 + $1.amount }), count: scoped.count,
                             weekStartKey: start, weekEndKey: end)
    }

    static func entries(liveActivityOn: Bool) -> [SystemEntryV6] {
        [
            SystemEntryV6(id: "live", title: "灵动岛 · 锁屏实时活动", subtitle: "本月预算进度 + 今天还能放心花多少，常驻锁屏与灵动岛",
                          icon: "🔴", phrase: "嘿 Siri，打开 Ledger 本月预算",
                          deepLinkHost: "home", tip: "在系统生态中心打开「实时活动」开关，回到桌面即可在灵动岛看到预算进度。",
                          isActive: liveActivityOn),
            SystemEntryV6(id: "controls", title: "控制中心控件 × 5", subtitle: "快速记一笔 / 现金流 / AI 管家 / 预算 / 报表一键直达",
                          icon: "🎛️", phrase: "", deepLinkHost: "quick",
                          tip: "下拉控制中心 → 长按空白处 → 添加控制 → 搜索 Ledger，即可添加 5 个控件。", isActive: true),
            SystemEntryV6(id: "lock", title: "锁屏小组件", subtitle: "环形预算、矩形今日支出、内联一句话，锁屏就能看",
                          icon: "🔒", phrase: "", deepLinkHost: "cashflow",
                          tip: "锁屏长按 → 自定义 → 添加小组件 → Ledger，可选环形 / 矩形 / 内联三种。", isActive: true),
            SystemEntryV6(id: "siri", title: "Siri 连续语音记账", subtitle: "「记一笔 25 元午饭」自动分类入账；「今天花了多少」直接播报",
                          icon: "🎙️", phrase: "嘿 Siri，用 Ledger 记一笔 25 元午饭",
                          deepLinkHost: "say", tip: "支持连续说多笔，例如「午饭 25 奶茶 12 打车 18」，也支持记收入与外币。", isActive: true),
            SystemEntryV6(id: "receipt", title: "小票扫描 · 快捷指令", subtitle: "相册 / 剪贴板 OCR 小票、电子发票，多商品自动拆行",
                          icon: "🧾", phrase: "截屏后运行 Ledger 截图记账",
                          deepLinkHost: "receipt", tip: "在「快捷指令」里添加「截屏 → 拷贝到剪贴板 → Ledger 截图记账」，或直接打开智能收单 4.0 粘贴小票文本。",
                          isActive: true),
            SystemEntryV6(id: "watch", title: "Apple Watch 独立端", subtitle: "手腕三秒记账、今日支出、7 日柱状与预算 complication",
                          icon: "⌚️", phrase: "抬起手腕点 Ledger 记一笔",
                          deepLinkHost: "home", tip: "在 Watch App 中安装 Ledger，表盘可添加 Ledger 复杂功能。", isActive: true),
            SystemEntryV6(id: "coach", title: "财务教练 · Siri 问答", subtitle: "问「这个月还能花多少」「哪类超支最多」，离线回答",
                          icon: "🧠", phrase: "嘿 Siri，问 Ledger 这个月还能花多少",
                          deepLinkHost: "coach", tip: "也可以在快捷指令里使用「问问 Ledger」动作，把回答播报出来。", isActive: true),
            SystemEntryV6(id: "menu", title: "长按 App 图标快捷菜单", subtitle: "记一笔 / 截图记账 / 小票扫描 / AI 管家 / 预算 5.0",
                          icon: "⚡️", phrase: "", deepLinkHost: "home",
                          tip: "长按主屏幕 Ledger 图标即可弹出快捷菜单（iOS 16+）。", isActive: true)
        ]
    }

    static func status(data: LedgerData, settings: LedgerSettings, upcoming: Double, now: Date = Date()) -> SystemEcoStatusV6 {
        let ym = DateKey.currentYM(now: now)
        let stats = LedgerMath.monthStats(ym, txs: data.transactions)
        let budget = settings.totalBudget
        let safe = CashflowEngine.safeToSpend(budget: budget, spent: stats.expense, upcoming: upcoming, now: now)
        let today = DateKey.key(from: now)
        let todaySpent = Money.round2(data.transactions.filter { $0.type == .expense && $0.goalId == nil && $0.date == today }.reduce(0) { $0 + $1.amount })
        let weekly = weeklySpent(txs: data.transactions, now: now)
        let list = entries(liveActivityOn: settings.liveActivityEnabled)
        let active = list.filter(\.isActive).count
        let remaining = Money.round2(budget - stats.expense)
        let summary = "系统生态已接入 \(active) / \(list.count) 项：实时活动\(settings.liveActivityEnabled ? "已开启" : "待开启")，本周已花 \(Money.symbol(weekly.total))，今天还能放心花 \(Money.symbol(safe.perDay))。"
        return SystemEcoStatusV6(liveActivityOn: settings.liveActivityEnabled, todaySpent: todaySpent,
                                 monthSpent: stats.expense, budget: budget, budgetRemaining: remaining,
                                 safeToday: safe.perDay, weekly: weekly, entries: list,
                                 activeCount: active, summary: summary)
    }
}