import Foundation

// MARK: - 轻量中英双语文案表（主导航 / 新功能中心 / 首页问候 / 设置）
// 用法：L10n.t("首页", lang) —— 以中文原文为 key，en 找不到时回退中文。

enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case zh, en
    var id: String { rawValue }
    var title: String { self == .zh ? "简体中文" : "English" }
}

enum L10n {
        static let table: [String: String] = [
        "首页": "Home", "账单": "Bills", "记一笔": "Add", "统计": "Stats", "我的": "Me", "完成": "Done",
        "取消": "Cancel", "保存": "Save", "删除": "Delete", "添加": "Add", "返回": "Back", "全部": "All",
        "支出": "Expense", "收入": "Income", "转账": "Transfer", "本月支出 · 本月概览": "This Month · Overview", "预算": "Budget", "设预算": "Set Budget",
        "小得盈满": "Little Joys", "提醒与安全": "Reminders & Security", "外观": "Appearance", "语言": "Language", "账本与趣味": "Books & Fun", "多账本": "Books",
        "借还款 / AA": "Debts & Split", "分期与订阅": "Installments & Subscriptions", "标签与搜索": "Tags & Search", "周报与对比": "Weekly & Compare", "外币记账": "Multi-currency", "自动备份": "Auto Backup",
        "营销截图": "Marketing Shots", "导出账本": "Export", "我的账本": "My Books", "换一本": "Switch", "新建账本": "New Book", "归档": "Archive",
        "借出": "Lent", "借入": "Borrowed", "净应收": "Net Receivable", "已结清": "Settled", "AA 分账": "Split Bill", "每人应付": "Per Person",
        "记一笔分期": "Add Installment", "本月固定支出": "Fixed Monthly", "订阅": "Subscriptions", "分期": "Installments", "标签": "Tags", "搜索": "Search",
        "最近 7 天": "Last 7 Days", "立即备份": "Back Up Now", "恢复": "Restore", "生成截图": "Generate Shots", "外币换算": "Currency Converter", "记一笔外币": "Add Foreign Expense",
        "每周小结": "Weekly Digest", "月度环比": "Month over Month", "预算建议": "Budget Tips", "现金流日历": "Cashflow Calendar", "预算 2.0": "Budget 2.0", "互动月报": "Story Report",
        "合并账本": "Merge Books", "订阅体检": "Subscription Checkup", "语音记账": "Voice Entry", "主题编辑器": "Theme Editor", "App 图标": "App Icons", "今天能放心花": "Safe to Spend Today",
        "未来 30 天": "Next 30 Days", "信封预算": "Envelope Budget", "结余滚存": "Rollover", "必要开支": "Needs", "想要开支": "Wants", "储蓄投资": "Savings",
        "附近设备": "Nearby Devices", "合并完成": "Merge Complete", "自动发现订阅": "Detected Subscriptions", "健康分": "Health Score", "云同步与家庭账本": "Cloud Sync & Family", "投资资产": "Investments",
        "截图记账": "Screenshot Entry", "家庭共享账本": "Family Ledger", "私有库双向同步": "Private Cloud Sync", "共享码": "Share Code", "基金": "Funds", "股票": "Stocks",
        "定期存款": "Fixed Deposits", "其他": "Other", "立即双向同步": "Sync Now", "同步共享账本": "Sync Family Ledger", "生成新共享码": "New Code", "资产与负债 2.0": "Net Worth 2.0",
        "投资交易流水": "Trades", "自动规则 2.0": "Automation 2.0", "家庭账本 2.0": "Family Ledger 2.0", "数据搬家中心": "Data Migration", "预算 3.0": "Budget 3.0", "报告工作室": "Report Studio",
        "鱼干商店": "Fish Shop", "自动备份 & CSV": "Backup & CSV", "主题皮肤": "Themes", "小鲸鱼养成": "Little Whale", "成就徽章": "Achievements", "消费人格": "Money Personality",
        "存钱挑战": "Savings Challenges", "报销与退款": "Reimbursements", "真实利率": "Real APR", "消费地图": "Spending Map", "年度回顾短片": "Year in Review", "加密传输": "Encrypted Transfer",
        "问问小账": "Ask Ledger", "家庭贡献榜": "Family Leaderboard", "家庭月报": "Family Monthly Report", "汇率历史 2.0": "Rate History 2.0", "批量更新行情 2.0": "Bulk Quote Update 2.0", "还款规划 2.0": "Payoff Planner 2.0",
        "订阅价格历史": "Subscription Price History", "年度订阅账单": "Annual Subscription Bill", "下次扣款倒计时": "Next Charge Countdown", "订阅家庭分摊": "Split Subscriptions", "还款提醒": "Repayment Reminders"
    ]

    static func t(_ key: String, _ lang: String) -> String {
        guard lang == AppLanguage.en.rawValue else { return key }
        return table[key] ?? v73Table[key] ?? key
    }
}
