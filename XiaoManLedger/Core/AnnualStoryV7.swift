import Foundation

// MARK: - v7.0 年度消费故事 2.0：消费人格、成就徽章、年度高光、分享文案

struct ConsumptionPersonaV7: Equatable, Sendable {
    var id: String
    var title: String
    var emoji: String
    var tagline: String
    var traits: [String]
    var colorHex: String
}

struct AnnualBadgeV7: Identifiable, Equatable, Sendable {
    var id: String
    var emoji: String
    var title: String
    var detail: String
    var unlocked: Bool
}

struct AnnualStoryCardV7: Identifiable, Equatable, Sendable {
    var id: String
    var emoji: String
    var title: String
    var body: String
    var tintHex: String
}

struct AnnualStoryPlusV7: Equatable, Sendable {
    var year: Int
    var story: AnnualStoryV4
    var persona: ConsumptionPersonaV7
    var badges: [AnnualBadgeV7]
    var highlights: [String]
    var cards: [AnnualStoryCardV7]
    var shareText: String
    var unlockedBadgeCount: Int
}

enum AnnualStoryV7Engine {

    static func persona(story: AnnualStoryV4, data: LedgerData) -> ConsumptionPersonaV7 {
        guard story.totalExpense > 0.005 else {
            return ConsumptionPersonaV7(id: "observer", title: "生活观察员", emoji: "🌱",
                                        tagline: "故事才刚刚开始，每一笔都会成为未来的线索。",
                                        traits: ["刚开始记录", "潜力股", "轻装上阵"], colorHex: "#5FE0C4")
        }
        let topId = story.topCategory?.id ?? ""
        let topShare = story.topCategory?.share ?? 0
        let savingsRate = story.totalIncome > 0 ? story.netSaved / story.totalIncome : 0

        if savingsRate >= 0.35 {
            return ConsumptionPersonaV7(id: "saver", title: "稳健攒钱派", emoji: "🌳",
                                        tagline: "花钱有分寸，攒钱有节奏，账户余额是你的底气。",
                                        traits: ["储蓄率高", "长期主义", "抗风险强"], colorHex: "#5AB8FF")
        }
        if topId == "food" && topShare >= 0.35 {
            return ConsumptionPersonaV7(id: "foodie", title: "美食生活家", emoji: "🍜",
                                        tagline: "好好吃饭就是好好生活，你的钱都变成了幸福感。",
                                        traits: ["热爱美食", "烟火气", "会犒劳自己"], colorHex: "#FFB07C")
        }
        if topId == "fun" && topShare >= 0.25 {
            return ConsumptionPersonaV7(id: "fun", title: "快乐收藏家", emoji: "🎮",
                                        tagline: "体验优先，愿意为快乐和热爱买单。",
                                        traits: ["体验派", "兴趣驱动", "情绪价值高"], colorHex: "#C79BFF")
        }
        if topId == "shopping" && topShare >= 0.3 {
            return ConsumptionPersonaV7(id: "shopper", title: "品质发现官", emoji: "🛍️",
                                        tagline: "不将就，喜欢把生活过得精致一点。",
                                        traits: ["审美在线", "重品质", "懂得挑选"], colorHex: "#FF9CC8")
        }
        if topId == "transport" && topShare >= 0.25 {
            return ConsumptionPersonaV7(id: "walker", title: "城市漫游者", emoji: "🚇",
                                        tagline: "路上时间多，城市地图被你走出了花样。",
                                        traits: ["行动力强", "在路上", "节奏快"], colorHex: "#5FE0C4")
        }
        if let peak = story.mostExpensiveDay, story.averagePerSpendDay > 0,
           peak.amount >= story.averagePerSpendDay * 5 {
            return ConsumptionPersonaV7(id: "highlight", title: "高光体验派", emoji: "✨",
                                        tagline: "日常很克制，但愿意为重要时刻认真花一笔。",
                                        traits: ["会制造回忆", "该花就花", "张弛有度"], colorHex: "#FFD45E")
        }
        return ConsumptionPersonaV7(id: "balanced", title: "均衡生活家", emoji: "⚖️",
                                    tagline: "各类支出有来有往，生活节奏稳稳的。",
                                    traits: ["收支平衡", "理性消费", "节奏稳定"], colorHex: "#6FA8FF")
    }

    static func badges(story: AnnualStoryV4) -> [AnnualBadgeV7] {
        let allMonthsActive = story.monthlyExpense.count >= 12 && story.monthlyExpense.allSatisfy { $0 > 0 }
        let topShare = story.topCategory?.share ?? 0
        return [
            AnnualBadgeV7(id: "recorder", emoji: "📒", title: "记账达人", detail: "全年记录 100 笔以上", unlocked: story.txCount >= 100),
            AnnualBadgeV7(id: "active", emoji: "🏃", title: "活跃记录者", detail: "全年活跃 200 天以上", unlocked: story.activeDays >= 200),
            AnnualBadgeV7(id: "noSpend", emoji: "🧘", title: "克制力大师", detail: "无消费日达到 100 天", unlocked: story.noSpendDays >= 100),
            AnnualBadgeV7(id: "streak", emoji: "🔥", title: "连续打卡王", detail: "连续记账 21 天以上", unlocked: story.longestStreak >= 21),
            AnnualBadgeV7(id: "saver", emoji: "💎", title: "年度攒钱星", detail: "全年结余为正", unlocked: story.netSaved > 0.005),
            AnnualBadgeV7(id: "explorer", emoji: "🧭", title: "城市探索家", detail: "消费商户达到 15 个", unlocked: story.merchants.count >= 15),
            AnnualBadgeV7(id: "loyal", emoji: "🎯", title: "专一爱好者", detail: "最大分类占比达到 40%", unlocked: topShare >= 0.4),
            AnnualBadgeV7(id: "monthly", emoji: "🗓️", title: "月月有记录", detail: "12 个月都有支出记录", unlocked: allMonthsActive)
        ]
    }

    static func make(data: LedgerData, year: Int? = nil, now: Date = Date()) -> AnnualStoryPlusV7 {
        let targetYear = year ?? (Int(DateKey.todayKey(now: now).prefix(4)) ?? 2026)
        let story = AnnualStoryEngine.make(data: data, year: targetYear, netWorthPoints: [], now: now)
        let persona = persona(story: story, data: data)
        let badgeList = badges(story: story)
        let unlocked = badgeList.filter { $0.unlocked }

        var highlights: [String] = []
        if let top = story.topCategory {
            highlights.append("最偏爱的分类是「\(top.name)」，全年 \(Money.symbol(top.amount))，占 \(Int((top.share * 100).rounded()))%。")
        }
        if let peak = story.peakMonth, peak >= 1, peak <= 12 {
            highlights.append("消费峰值出现在 \(peak) 月，共花 \(Money.symbol(story.monthlyExpense[peak - 1]))。")
        }
        if let day = story.mostExpensiveDay {
            highlights.append("最贵的一天是 \(day.dayKey)，单日支出 \(Money.symbol(day.amount))。")
        }
        highlights.append(story.netSaved >= 0
            ? "全年结余 \(Money.symbol(story.netSaved))，比昨天更有底气。"
            : "全年超支 \(Money.symbol(-story.netSaved))，新的一年先把收支拉回正轨。")
        if story.noSpendDays > 0 {
            highlights.append("有 \(story.noSpendDays) 天一分钱没花，克制力在线。")
        }

        let topName = story.topCategory?.name ?? "还没有支出"
        let cards = [
            AnnualStoryCardV7(id: "overview", emoji: "📊", title: "\(targetYear) 年度总览",
                              body: "收入 \(Money.symbol(story.totalIncome))\n支出 \(Money.symbol(story.totalExpense))\n结余 \(Money.symbol(story.netSaved))\n共记录 \(story.txCount) 笔，活跃 \(story.activeDays) 天", tintHex: "#5AB8FF"),
            AnnualStoryCardV7(id: "persona", emoji: persona.emoji, title: "消费人格 · \(persona.title)",
                              body: "\(persona.tagline)\n关键词：\(persona.traits.joined(separator: " / "))", tintHex: persona.colorHex),
            AnnualStoryCardV7(id: "top", emoji: "🏆", title: "分类之最",
                              body: "最大支出类别：\(topName)\n峰值月份：\(story.peakMonth.map { "\($0) 月" } ?? "暂无")\n最贵一天：\(story.mostExpensiveDay?.dayKey ?? "暂无")", tintHex: "#FFB07C"),
            AnnualStoryCardV7(id: "badges", emoji: "🎖️", title: "解锁 \(unlocked.count) 枚徽章",
                              body: unlocked.isEmpty ? "还没有解锁徽章，新的一年继续记录。" : unlocked.map { "\($0.emoji) \($0.title)" }.joined(separator: "  "), tintHex: "#FFD45E"),
            AnnualStoryCardV7(id: "next", emoji: "🌅", title: "写给下一年",
                              body: story.netSaved >= 0 ? "保持记录，让每一笔钱都更靠近想要的生活。" : "先守住预算，再慢慢攒出第一笔应急金。", tintHex: "#5FE0C4")
        ]

        var shareLines = ["🧾 我的 \(targetYear) 年度消费故事",
                          "人格：\(persona.emoji) \(persona.title) — \(persona.tagline)",
                          "收入 \(Money.symbol(story.totalIncome)) ｜ 支出 \(Money.symbol(story.totalExpense)) ｜ 结余 \(Money.symbol(story.netSaved))",
                          "共 \(story.txCount) 笔记录 · 活跃 \(story.activeDays) 天 · 无消费日 \(story.noSpendDays) 天"]
        if !unlocked.isEmpty { shareLines.append("徽章：" + unlocked.map { "\($0.emoji)\($0.title)" }.joined(separator: " ")) }
        if let h = highlights.first { shareLines.append("年度高光：\(h)") }
        shareLines.append("— Ledger 年度故事 · 数据只在本机")

        return AnnualStoryPlusV7(year: targetYear, story: story, persona: persona, badges: badgeList,
                                 highlights: highlights, cards: cards, shareText: shareLines.joined(separator: "\n"),
                                 unlockedBadgeCount: unlocked.count)
    }
}