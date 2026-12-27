import Foundation

// MARK: - 成就徽章 + 每日小任务（游戏化）

struct Badge: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var emoji: String
    var title: String
    var detail: String
    var hint: String
    var rewardFish: Int
    var hidden: Bool = false
}

struct AchievementInput: Equatable, Sendable {
    var totalCount: Int = 0
    var expenseCount: Int = 0
    var incomeCount: Int = 0
    var todayCount: Int = 0
    var streakDays: Int = 0
    var bestStreak: Int = 0
    var monthExpense: Double = 0
    var monthIncome: Double = 0
    var totalBudget: Double = 0
    var budgetKept: Bool = false
    var booksCount: Int = 1
    var debtsCount: Int = 0
    var aaDebtsCount: Int = 0
    var installmentsCount: Int = 0
    var foreignCount: Int = 0
    var tagsCount: Int = 0
    var goalsDone: Int = 0
    var decoratedCount: Int = 0
    var monthsTracked: Int = 0
    var hasTinyAmount: Bool = false
    var hasFortuneNote: Bool = false
    var fedCount: Int = 0
    var themesUsed: Int = 1
}

enum AchievementEngine {
    static let catalog: [Badge] = [
        Badge(id: "first_tx", emoji: "🌟", title: "第一笔", detail: "完成了人生第一笔记账", hint: "记下第一笔账", rewardFish: 5),
        Badge(id: "tx_10", emoji: "📒", title: "小有记录", detail: "累计记账 10 笔", hint: "累计记 10 笔", rewardFish: 5),
        Badge(id: "tx_100", emoji: "📚", title: "百笔达人", detail: "累计记账 100 笔", hint: "累计记 100 笔", rewardFish: 10),
        Badge(id: "tx_500", emoji: "🏛️", title: "账本收藏家", detail: "累计记账 500 笔", hint: "累计记 500 笔", rewardFish: 20),
        Badge(id: "streak_7", emoji: "🔥", title: "一周不断更", detail: "连续记账 7 天", hint: "连续记账 7 天", rewardFish: 10),
        Badge(id: "streak_30", emoji: "🚀", title: "满月坚持", detail: "连续记账 30 天", hint: "连续记账 30 天", rewardFish: 20),
        Badge(id: "streak_100", emoji: "🐉", title: "百日传说", detail: "连续记账 100 天，你做到了！", hint: "???（隐藏成就）", rewardFish: 50, hidden: true),
        Badge(id: "budget_guard", emoji: "🛡️", title: "预算守护者", detail: "本月支出控制在预算内", hint: "本月不超预算", rewardFish: 10),
        Badge(id: "books_2", emoji: "📚", title: "账本分册", detail: "同时使用 2 本以上账本", hint: "创建第 2 本账本", rewardFish: 10),
        Badge(id: "books_5", emoji: "🗂️", title: "账本管理员", detail: "同时使用 5 本以上账本", hint: "创建 5 本账本", rewardFish: 20),
        Badge(id: "debt_1", emoji: "🤝", title: "人情明白账", detail: "记录第一笔借还款", hint: "记一笔借还款", rewardFish: 5),
        Badge(id: "aa_1", emoji: "🍲", title: "AA 大师", detail: "用 AA 分账生成过借出记录", hint: "AA 分账一次", rewardFish: 10),
        Badge(id: "installment_1", emoji: "💳", title: "分期规划师", detail: "添加过一笔分期计划", hint: "添加分期计划", rewardFish: 5),
        Badge(id: "fx_1", emoji: "🌍", title: "外币探险家", detail: "记录过一笔外币消费", hint: "记一笔外币消费", rewardFish: 10),
        Badge(id: "tag_5", emoji: "🏷️", title: "标签控", detail: "使用过 5 个不同 #标签", hint: "使用 5 个标签", rewardFish: 10),
        Badge(id: "goal_1", emoji: "🎯", title: "目标达成", detail: "完成了一个存钱目标", hint: "完成 1 个存钱目标", rewardFish: 15),
        Badge(id: "deco_3", emoji: "🎨", title: "生活美学家", detail: "给 3 笔账贴上了贴纸或心情", hint: "给 3 笔账贴贴纸", rewardFish: 10),
        Badge(id: "tiny", emoji: "🪙", title: "一分也是爱", detail: "记录了一笔 0.01 元的账单", hint: "???（隐藏成就）", rewardFish: 10, hidden: true),
        Badge(id: "fortune", emoji: "🧧", title: "暴富预言家", detail: "在备注里写下了「暴富」", hint: "???（隐藏成就）", rewardFish: 10, hidden: true),
        Badge(id: "year_book", emoji: "📅", title: "年度账本", detail: "记录了 12 个不同月份的账目", hint: "记录满 12 个月", rewardFish: 20),
        Badge(id: "fed_5", emoji: "🐟", title: "投喂小能手", detail: "给小鲸鱼投喂 5 次", hint: "投喂小鲸鱼 5 次", rewardFish: 5),
        Badge(id: "saver", emoji: "💰", title: "本月有余", detail: "本月收入大于支出且已记账", hint: "本月收入 > 支出", rewardFish: 10)
    ]

    static func isUnlocked(_ id: String, input: AchievementInput) -> Bool {
        switch id {
        case "first_tx": return input.totalCount >= 1
        case "tx_10": return input.totalCount >= 10
        case "tx_100": return input.totalCount >= 100
        case "tx_500": return input.totalCount >= 500
        case "streak_7": return max(input.streakDays, input.bestStreak) >= 7
        case "streak_30": return max(input.streakDays, input.bestStreak) >= 30
        case "streak_100": return max(input.streakDays, input.bestStreak) >= 100
        case "budget_guard": return input.budgetKept
        case "books_2": return input.booksCount >= 2
        case "books_5": return input.booksCount >= 5
        case "debt_1": return input.debtsCount >= 1
        case "aa_1": return input.aaDebtsCount >= 1
        case "installment_1": return input.installmentsCount >= 1
        case "fx_1": return input.foreignCount >= 1
        case "tag_5": return input.tagsCount >= 5
        case "goal_1": return input.goalsDone >= 1
        case "deco_3": return input.decoratedCount >= 3
        case "tiny": return input.hasTinyAmount
        case "fortune": return input.hasFortuneNote
        case "year_book": return input.monthsTracked >= 12
        case "fed_5": return input.fedCount >= 5
        case "saver": return input.monthIncome > input.monthExpense && input.monthExpense > 0
        default: return false
        }
    }

    static func unlockedIDs(input: AchievementInput) -> [String] {
        catalog.filter { isUnlocked($0.id, input: input) }.map(\.id)
    }

    static func progress(id: String, input: AchievementInput) -> (current: Int, target: Int) {
        switch id {
        case "first_tx": return (min(1, input.totalCount), 1)
        case "tx_10": return (min(10, input.totalCount), 10)
        case "tx_100": return (min(100, input.totalCount), 100)
        case "tx_500": return (min(500, input.totalCount), 500)
        case "streak_7": return (min(7, max(input.streakDays, input.bestStreak)), 7)
        case "streak_30": return (min(30, max(input.streakDays, input.bestStreak)), 30)
        case "streak_100": return (min(100, max(input.streakDays, input.bestStreak)), 100)
        case "budget_guard": return (input.budgetKept ? 1 : 0, 1)
        case "books_2": return (min(2, input.booksCount), 2)
        case "books_5": return (min(5, input.booksCount), 5)
        case "debt_1": return (min(1, input.debtsCount), 1)
        case "aa_1": return (min(1, input.aaDebtsCount), 1)
        case "installment_1": return (min(1, input.installmentsCount), 1)
        case "fx_1": return (min(1, input.foreignCount), 1)
        case "tag_5": return (min(5, input.tagsCount), 5)
        case "goal_1": return (min(1, input.goalsDone), 1)
        case "deco_3": return (min(3, input.decoratedCount), 3)
        case "fed_5": return (min(5, input.fedCount), 5)
        default: return (isUnlocked(id, input: input) ? 1 : 0, 1)
        }
    }
}

// MARK: - 每日小任务

struct DailyQuest: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var emoji: String
    var title: String
    var detail: String
    var rewardFish: Int
    var target: Int
}

enum DailyQuestEngine {
    static let daily: [DailyQuest] = [
        DailyQuest(id: "record", emoji: "✏️", title: "今天记一笔", detail: "至少记录 1 笔今天的账单", rewardFish: 2, target: 1),
        DailyQuest(id: "tag", emoji: "🏷️", title: "给账单加点料", detail: "今天的一笔账带 #标签 或贴纸", rewardFish: 2, target: 1),
        DailyQuest(id: "stats", emoji: "📊", title: "看看数据", detail: "打开一次统计页，了解钱花在哪", rewardFish: 1, target: 1)
    ]

    /// 返回每个任务当前进度（0...target）
    static func progress(questId: String, todayTxs: [Tx], decoratedToday: Int, viewedStatsToday: Bool) -> Int {
        switch questId {
        case "record": return min(1, todayTxs.filter { $0.type != .transfer }.count)
        case "tag": return (todayTxs.contains { $0.note.contains("#") } || decoratedToday > 0) ? 1 : 0
        case "stats": return viewedStatsToday ? 1 : 0
        default: return 0
        }
    }
}
