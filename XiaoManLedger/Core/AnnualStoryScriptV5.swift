import Foundation

// MARK: - v5.0 年度回顾 5.0：主题模板 / 分镜章节 / 旁白脚本 / 分享长文

enum AnnualStoryTheme: String, CaseIterable, Identifiable, Sendable {
    case aurora, ocean, sunset, forest, polaroid

    var id: String { rawValue }
    var title: String {
        switch self {
        case .aurora: return "极光冰蓝"
        case .ocean: return "深海之心"
        case .sunset: return "橘子汽水"
        case .forest: return "森林呼吸"
        case .polaroid: return "胶片白昼"
        }
    }
    var emoji: String {
        switch self {
        case .aurora: return "🌌"
        case .ocean: return "🌊"
        case .sunset: return "🌅"
        case .forest: return "🌿"
        case .polaroid: return "📸"
        }
    }
    /// 三色渐变：起始 / 中间 / 结束（十六进制）
    var hexColors: [String] {
        switch self {
        case .aurora: return ["#F4F9FF", "#9FD4FF", "#5E8BFF"]
        case .ocean: return ["#EFFBFF", "#7AD7F0", "#2E7DD1"]
        case .sunset: return ["#FFF7F0", "#FFC48A", "#FF7E6B"]
        case .forest: return ["#F5FFF7", "#A8E6B8", "#3FA776"]
        case .polaroid: return ["#FBFBF8", "#E7E3DA", "#8E8A83"]
        }
    }
    var accentHex: String { hexColors[2] }
}

struct AnnualStoryChapter: Identifiable, Equatable, Sendable {
    var id: String
    var index: Int
    var emoji: String
    var kicker: String
    var title: String
    var metric: String
    var narration: String
}

enum AnnualStoryDirectorV5 {

    private static func monthName(_ m: Int?) -> String {
        guard let m, (1...12).contains(m) else { return "某个月" }
        return "\(m) 月"
    }

    static func chapters(story: AnnualStoryV4, nickname: String = "你") -> [AnnualStoryChapter] {
        let who = nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "你" : nickname
        let year = story.year
        var out: [AnnualStoryChapter] = []

        out.append(AnnualStoryChapter(
            id: "\(year)-open", index: 1, emoji: "✨", kicker: "CHAPTER 01 · 开场",
            title: "\(year) 的每一笔，都算数",
            metric: "\(story.txCount) 笔记录 · \(story.activeDays) 天有记下生活",
            narration: story.txCount == 0
                ? "这一年的账本还是空白。没关系，从今天记下第一笔开始，明年的故事就会很精彩。"
                : "\(who)在 \(year) 年一共记下了 \(story.txCount) 笔账，有 \(story.activeDays) 天认真记录，还有 \(story.noSpendDays) 天一分钱都没花。这些看似普通的数字，拼起来就是你真实的一年。"
        ))

        let topName = story.topCategory.map { "\($0.icon) \($0.name)" } ?? "还没有分类"
        out.append(AnnualStoryChapter(
            id: "\(year)-overview", index: 2, emoji: "💰", kicker: "CHAPTER 02 · 年度总览",
            title: "这一年，你的钱去哪了",
            metric: "支出 \(Money.symbol(story.totalExpense)) · 收入 \(Money.symbol(story.totalIncome))",
            narration: "全年总支出 \(Money.symbol(story.totalExpense))，总收入 \(Money.symbol(story.totalIncome))，结余 \(Money.symbol(story.netSaved))。平均每个花钱的日子花掉 \(Money.symbol(story.averagePerSpendDay))，最常去的分类是 \(topName)。"
        ))

        let peak = story.peakMonth
        let quiet = story.quietestMonth
        let peakAmount = (peak.map { (1...12).contains($0) && $0 - 1 < story.monthlyExpense.count ? story.monthlyExpense[$0 - 1] : 0 }) ?? 0
        out.append(AnnualStoryChapter(
            id: "\(year)-rhythm", index: 3, emoji: "🌙", kicker: "CHAPTER 03 · 月度节奏",
            title: "你的年度消费节奏",
            metric: "峰值 \(monthName(peak)) · 低谷 \(monthName(quiet))",
            narration: "\(monthName(peak))是你的消费高峰，花掉了 \(Money.symbol(peakAmount))；而 \(monthName(quiet))花得最少，像是给钱包放了个假。有张有弛，才是生活本来的节奏。"
        ))

        let catLines = story.categories.prefix(3).map { "\($0.icon) \($0.name) \(Money.symbol($0.amount))（\(Int(($0.share * 100).rounded()))%）" }.joined(separator: "、")
        out.append(AnnualStoryChapter(
            id: "\(year)-category", index: 4, emoji: "🍰", kicker: "CHAPTER 04 · 分类流向",
            title: "钱都花去哪了",
            metric: "Top \(min(3, story.categories.count)) 分类",
            narration: story.categories.isEmpty
                ? "还没有分类支出数据，记几笔带分类的账，这里就会长出一张年度口味地图。"
                : "支出最多的分类是 \(topName)。前几名分别是：\(catLines)。原来你的钱，大部分都花在了自己真正在意的地方。"
        ))

        let merchantLines = story.merchants.prefix(3).map { "\($0.name)（\($0.count) 次 / \(Money.symbol($0.amount))）" }.joined(separator: "、")
        out.append(AnnualStoryChapter(
            id: "\(year)-merchant", index: 5, emoji: "🏪", kicker: "CHAPTER 05 · 商户记忆",
            title: "最常出现的身影",
            metric: story.merchants.isEmpty ? "暂无商户记录" : "\(story.merchants.count) 家常去的店",
            narration: story.merchants.isEmpty
                ? "账单里没有留下商户名称，明年可以多写几个备注，让回忆更具体。"
                : "这一年你最常打交道的商户是：\(merchantLines)。它们记得你的口味，也记得你的每个加班夜。"
        ))

        let bigDay = story.mostExpensiveDay.map { "\($0.dayKey) 花了 \(Money.symbol($0.amount))" } ?? "还没有大额支出记录"
        out.append(AnnualStoryChapter(
            id: "\(year)-highlight", index: 6, emoji: "🎆", kicker: "CHAPTER 06 · 高光时刻",
            title: "最舍得的一天",
            metric: bigDay,
            narration: "年度单日最高支出出现在 \(bigDay)。全年最长连续记账 \(story.longestStreak) 天，坚持这件事本身，就已经很了不起。"
        ))

        let badgeLine = story.badges.prefix(3).map { "\($0.icon) \($0.title)" }.joined(separator: "、")
        out.append(AnnualStoryChapter(
            id: "\(year)-ending", index: 7, emoji: "🫧", kicker: "CHAPTER 07 · 写在最后",
            title: "谢谢你，认真生活",
            metric: "年度结余 \(Money.symbol(story.netSaved))",
            narration: "\(badgeLine.isEmpty ? "这一年辛苦啦。" : "你解锁了 \(badgeLine) 等徽章。")记账不是为了限制自己，而是为了更清楚地看见生活。愿新的一年，\(who)依然有余钱、有余力、有热爱。"
        ))
        return out
    }

    static func shareText(story: AnnualStoryV4, nickname: String = "我", theme: AnnualStoryTheme = .aurora) -> String {
        let list = chapters(story: story, nickname: nickname)
        let head = "📘 Ledger · \(story.year) 年度账本故事（\(theme.emoji) \(theme.title)）\n"
        let body = list.map { "\($0.emoji) \($0.title)\n\($0.narration)" }.joined(separator: "\n\n")
        return head + "\n" + body + "\n\n—— 来自 Ledger 的年度回顾"
    }

    static func chapter(_ chapters: [AnnualStoryChapter], at index: Int) -> AnnualStoryChapter? {
        guard index >= 0, index < chapters.count else { return nil }
        return chapters[index]
    }
}