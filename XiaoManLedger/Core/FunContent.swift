import Foundation

// MARK: - 每日冷知识 / 节日彩蛋 / 消费人格测试（纯离线内容与规则）

struct DailyFact: Codable, Hashable, Sendable {
    var emoji: String
    var text: String
}

struct SeasonEvent: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var emoji: String
    var name: String
    var tagline: String
    var gradientIndex: Int
}

enum FunContent {
    static let facts: [DailyFact] = [
        DailyFact(emoji: "🧋", text: "一杯 18 元的奶茶，一年每天一杯 = 6570 元，够买一台不错的手机啦。"),
        DailyFact(emoji: "📦", text: "网购先放购物车 24 小时，第二天下单的冲动会少一半。"),
        DailyFact(emoji: "💧", text: "自带水杯和帆布袋，是最容易坚持的「无痛省钱」。"),
        DailyFact(emoji: "🍚", text: "食堂一顿比外卖平均便宜 8–12 元，一周省下的钱能看一场电影。"),
        DailyFact(emoji: "📈", text: "每天记一笔只要 10 秒，月底却能看到完全不一样的自己。"),
        DailyFact(emoji: "🧾", text: "把固定支出（话费、会员、房租）单独记清，预算就成功了一半。"),
        DailyFact(emoji: "🐷", text: "存钱不是「花剩下才存」，而是「先存再花」，哪怕每次只存 10 元。"),
        DailyFact(emoji: "🎁", text: "大促凑单前问自己：不买它，我的生活会有任何变化吗？"),
        DailyFact(emoji: "🚌", text: "学生证、月卡、积分兑换，都是隐藏的折扣，记得用起来。"),
        DailyFact(emoji: "📝", text: "给一笔账写上 #标签，月底就知道钱都流向了哪些爱好。"),
        DailyFact(emoji: "🎯", text: "设一个看得见的小目标（比如 500 元耳机），比「我要省钱」更有动力。"),
        DailyFact(emoji: "⏰", text: "深夜下单前先睡一觉，第二天还想要再买也不迟。"),
        DailyFact(emoji: "🍜", text: "“对自己好一点”不必等于花大钱，好好吃顿热饭也算。"),
        DailyFact(emoji: "💳", text: "分期看似每月很少，实际总价更高；记进分期计划里，心里就有数。"),
        DailyFact(emoji: "💱", text: "出国玩提前记下汇率，买伴手礼时换算一下能少花冤枉钱。"),
        DailyFact(emoji: "🤝", text: "AA 时别不好意思算清楚，明明白白的友谊更长久。"),
        DailyFact(emoji: "🪙", text: "零钱也是钱：每天把 5 元零钱放进存钱罐，一年就是 1825 元。"),
        DailyFact(emoji: "🌸", text: "预算不是限制快乐，而是把有限的钱留给真正喜欢的事。"),
        DailyFact(emoji: "🧮", text: "「月初大手大脚、月末吃土」可以用日均可用金额来破解。"),
        DailyFact(emoji: "🐳", text: "小鲸鱼说：认真记账的人，运气都不会太差。")
    ]

    /// 按日期稳定取一条，同一天每次看到的是同一句
    static func dailyFact(dayKey: String) -> DailyFact {
        let digits = dayKey.filter { $0.isNumber }
        let n = Int(digits) ?? 0
        return facts[abs(n) % facts.count]
    }

    static let seasonalEvents: [(month: Int, day: Int, event: SeasonEvent)] = [
        (1, 1, SeasonEvent(id: "newyear", emoji: "🎆", name: "元旦快乐", tagline: "新的一年，从记好第一笔开始！", gradientIndex: 0)),
        (2, 14, SeasonEvent(id: "valentine", emoji: "💌", name: "情人节", tagline: "礼物再甜，也要记得记一笔哦～", gradientIndex: 5)),
        (6, 1, SeasonEvent(id: "children", emoji: "🍭", name: "儿童节", tagline: "保持童心，也要管好零花钱！", gradientIndex: 3)),
        (10, 1, SeasonEvent(id: "national", emoji: "🎈", name: "国庆假期", tagline: "出门玩耍，预算也要带在身上～", gradientIndex: 2)),
        (11, 11, SeasonEvent(id: "double11", emoji: "🛒", name: "双十一", tagline: "理性剁手，小鲸鱼帮你盯着预算！", gradientIndex: 4)),
        (12, 24, SeasonEvent(id: "christmas_eve", emoji: "🎄", name: "平安夜", tagline: "吃个平安果，顺便记一笔～", gradientIndex: 1)),
        (12, 25, SeasonEvent(id: "christmas", emoji: "🎁", name: "圣诞节", tagline: "节日快乐！礼物预算还剩多少？", gradientIndex: 1))
    ]

    static func seasonalEvent(now: Date = Date()) -> SeasonEvent? {
        let c = DateKey.calendar.dateComponents([.month, .day], from: now)
        guard let m = c.month, let d = c.day else { return nil }
        return seasonalEvents.first { $0.month == m && $0.day == d }?.event
    }

    static let monthlySurpriseLines = [
        "小鲸鱼探头：这个月的你，辛苦啦！",
        "叮咚～你的账本又长大了一点点",
        "钱花在哪里，生活就在哪里 ✨",
        "每一笔小账，都是认真生活的证据",
        "下个月也要做个快乐又清醒的小财迷"
    ]

    static func monthlySurprise(ym: String) -> String {
        let n = Int(ym.filter { $0.isNumber }) ?? 0
        return monthlySurpriseLines[abs(n) % monthlySurpriseLines.count]
    }
}

// MARK: - 消费人格测试

struct SpendingPersona: Equatable, Sendable {
    var code: String
    var emoji: String
    var title: String
    var subtitle: String
    var traits: [String]
    var advice: String
    var gradientIndex: Int
    var topCategoryPercent: Int
    var smallAmountPercent: Int
    var sampleCount: Int
}

enum PersonalityEngine {
    static func analyze(txs: [Tx], categories: [LedgerCategory], now: Date = Date()) -> SpendingPersona {
        let expenses = txs.filter { $0.type == .expense }
        let total = expenses.reduce(0) { $0 + $1.amount }
        guard !expenses.isEmpty, total > 0 else {
            return SpendingPersona(code: "mystery", emoji: "🫧", title: "神秘新星", subtitle: "账本还空空的你，人格尚未揭晓",
                                   traits: ["等待第一笔账单", "潜力无限", "小鲸鱼正在偷看"], advice: "先记下 3 笔账，就能解锁你的专属消费人格啦。",
                                   gradientIndex: 0, topCategoryPercent: 0, smallAmountPercent: 0, sampleCount: 0)
        }
        var byCat: [String: Double] = [:]
        for t in expenses { byCat[t.categoryId ?? "none", default: 0] += t.amount }
        let top = byCat.max { $0.value < $1.value }
        let topId = top?.key ?? "none"
        let topPct = Int(((top?.value ?? 0) / total * 100).rounded())
        let topCat = categories.first { $0.id == topId }
        let topName = topCat?.name ?? ""
        let smallCount = expenses.filter { $0.amount <= 20 }.count
        let smallPct = Int((Double(smallCount) / Double(expenses.count) * 100).rounded())
        let avg = total / Double(expenses.count)
        let distinctMonths = Set(expenses.map { String($0.date.prefix(7)) }).count
        var nightOrWeekend = 0
        for t in expenses {
            let date = DateKey.date(from: t.date)
            let wd = DateKey.calendar.component(.weekday, from: date)
            if wd == 1 || wd == 7 { nightOrWeekend += 1 }
        }
        let weekendPct = Int((Double(nightOrWeekend) / Double(expenses.count) * 100).rounded())
        let tagCount = Set(expenses.flatMap { TagEngine.tags(in: $0.note) }).count

        func make(_ code: String, _ emoji: String, _ title: String, _ sub: String, _ traits: [String], _ advice: String, _ g: Int) -> SpendingPersona {
            SpendingPersona(code: code, emoji: emoji, title: title, subtitle: sub, traits: traits, advice: advice,
                            gradientIndex: g, topCategoryPercent: topPct, smallAmountPercent: smallPct, sampleCount: expenses.count)
        }

        if topName.contains("饮品") || topName.contains("奶茶") || topName.contains("咖啡") {
            return make("milktea", "🧋", "奶茶鉴赏家", "快乐水是刚需，但钱包在偷偷流泪",
                        ["最常花钱：\(topName) \(topPct)%", "小额消费占 \(smallPct)%", "周末消费占 \(weekendPct)%"],
                        "试试每周给自己定 2 杯「快乐水预算」，省下的钱喂小鲸鱼。", 5)
        }
        if topName.contains("购物") && topPct >= 30 {
            return make("shopper", "🛍️", "精致剁手党", "喜欢的东西很多，钱包只有一个",
                        ["最常花钱：\(topName) \(topPct)%", "单笔均价 \(Money.symbol(avg))", "周末消费占 \(weekendPct)%"],
                        "大额下单前放购物车 24 小时，给冲动一点冷静期。", 4)
        }
        if topName.contains("学习") || topName.contains("教育") {
            return make("learner", "📚", "自律投资家", "把钱花在成长上，是最划算的消费",
                        ["最常花钱：\(topName) \(topPct)%", "已记录 \(distinctMonths) 个月", "标签 \(tagCount) 个"],
                        "给自己设一个「成长基金」目标，把每一笔学习支出都变成看得见的进步。", 1)
        }
        if topName.contains("娱乐") || topName.contains("游戏") {
            return make("player", "🎮", "快乐玩家", "人生苦短，及时行乐也要有度",
                        ["最常花钱：\(topName) \(topPct)%", "单笔均价 \(Money.symbol(avg))", "小额消费占 \(smallPct)%"],
                        "给娱乐设一个分类预算，在预算内尽情快乐，超了就让小鲸鱼提醒你。", 0)
        }
        if topName.contains("餐饮") || topName.contains("美食") || topName.contains("零食") {
            if smallPct >= 50 {
                return make("snacker", "🍜", "小吃货", "奶茶、炸鸡、烤肠……快乐都很便宜",
                            ["最常花钱：\(topName) \(topPct)%", "小额消费占 \(smallPct)%", "周末消费占 \(weekendPct)%"],
                            "每周挑一天自己做饭或吃食堂，省下的钱存进目标。", 2)
            }
            return make("foodie", "🍽️", "干饭艺术家", "认真吃饭的人，运气都不会太差",
                        ["最常花钱：\(topName) \(topPct)%", "单笔均价 \(Money.symbol(avg))", "已记录 \(distinctMonths) 个月"],
                        "把聚餐和外卖分开设预算，既吃得好又不心疼。", 2)
        }
        if topName.contains("交通") || topName.contains("出行") {
            return make("mover", "🚌", "城市漫游者", "不是在出发，就是在出发的路上",
                        ["最常花钱：\(topName) \(topPct)%", "已记录 \(distinctMonths) 个月", "标签 \(tagCount) 个"],
                        "办一张通勤月卡，把每天的小额交通费压到最低。", 3)
        }
        if topName.contains("居住") || topName.contains("生活") || topName.contains("日用") {
            return make("homie", "🏠", "居家生活家", "把日子过得井井有条的隐藏高手",
                        ["最常花钱：\(topName) \(topPct)%", "单笔均价 \(Money.symbol(avg))", "周末消费占 \(weekendPct)%"],
                        "囤日用品前先看一眼库存，别被「打折」冲昏头。", 1)
        }
        if avg >= 100 {
            return make("bigspender", "💎", "大气派", "出手阔绰，单笔都是大数目",
                        ["单笔均价 \(Money.symbol(avg))", "最常花钱：\(topName.isEmpty ? "综合" : topName) \(topPct)%", "已记录 \(distinctMonths) 个月"],
                        "大额支出前记账并写明用途，会更容易看清真正必要的开销。", 4)
        }
        return make("balanced", "⚖️", "均衡小管家", "不偏科、不冲动，稳稳的幸福",
                    ["最常花钱：\(topName.isEmpty ? "综合" : topName) \(topPct)%", "小额消费占 \(smallPct)%", "已记录 \(distinctMonths) 个月"],
                    "保持现在的节奏，再给小鲸鱼定一个存钱目标吧。", 0)
    }
}
