import Foundation

// MARK: - 小鲸鱼养成（纯数值规则，UI / 单测共用）

struct MascotAccessory: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var emoji: String
    var name: String
    var requiredLevel: Int
}

struct MascotTitle: Codable, Hashable, Sendable {
    var level: Int
    var title: String
    var emoji: String
}

/// 小鲸鱼可持久化状态（FunStore 存到 UserDefaults）
struct MascotState: Codable, Equatable, Sendable {
    var fish: Int = 12              // 可花的小鱼干
    var totalFish: Int = 12         // 累计获得（决定等级）
    var fedCount: Int = 0           // 累计投喂次数
    var lastFedDay: String = ""     // 最近投喂日期 yyyy-MM-dd
    var streakDays: Int = 0         // 连续记账天数
    var bestStreak: Int = 0
    var lastActiveDay: String = ""  // 最近记账 / 打卡日期
    var pokeCount: Int = 0
    var accessoryId: String = ""    // 当前佩戴的配饰
    var ownedAccessoryIds: [String] = []
}

enum MascotEngine {
    /// 升级所需累计小鱼干：Lv1 0，Lv2 12，Lv3 36，Lv4 72，Lv5 120，Lv6 180，Lv7 252 …
    static func totalFishForLevel(_ level: Int) -> Int {
        let l = max(1, level)
        return 6 * l * (l - 1)
    }

    static func level(forTotalFish total: Int) -> Int {
        var lv = 1
        while lv < 12 && total >= totalFishForLevel(lv + 1) { lv += 1 }
        return lv
    }

    static func levelProgress(totalFish: Int) -> (level: Int, current: Int, needed: Int, fraction: Double) {
        let lv = level(forTotalFish: totalFish)
        let base = totalFishForLevel(lv)
        let next = totalFishForLevel(lv + 1)
        let span = max(1, next - base)
        let cur = max(0, min(span, totalFish - base))
        return (lv, cur, span, Double(cur) / Double(span))
    }

    static let titles: [MascotTitle] = [
        MascotTitle(level: 1, title: "记账小鲸鱼", emoji: "🐳"),
        MascotTitle(level: 2, title: "储蓄小助手", emoji: "🐳"),
        MascotTitle(level: 3, title: "预算守护员", emoji: "🐋"),
        MascotTitle(level: 4, title: "省钱小达人", emoji: "🐋"),
        MascotTitle(level: 5, title: "理财小能手", emoji: "🐋"),
        MascotTitle(level: 6, title: "金库大鲸鱼", emoji: "🐋"),
        MascotTitle(level: 7, title: "传说中的鲸神", emoji: "🐋")
    ]

    static func title(forLevel level: Int) -> MascotTitle {
        titles.last { $0.level <= max(1, level) } ?? titles[0]
    }

    static let accessories: [MascotAccessory] = [
        MascotAccessory(id: "cap", emoji: "🧢", name: "元气鸭舌帽", requiredLevel: 2),
        MascotAccessory(id: "shades", emoji: "🕶️", name: "酷酷墨镜", requiredLevel: 3),
        MascotAccessory(id: "scarf", emoji: "🧣", name: "暖暖围巾", requiredLevel: 4),
        MascotAccessory(id: "crown", emoji: "👑", name: "小金冠", requiredLevel: 5),
        MascotAccessory(id: "medal", emoji: "🏅", name: "理财勋章", requiredLevel: 6),
        MascotAccessory(id: "halo", emoji: "😇", name: "天使光环", requiredLevel: 7)
    ]

    static func accessory(_ id: String) -> MascotAccessory? { accessories.first { $0.id == id } }

    static func unlockedAccessories(level: Int) -> [MascotAccessory] {
        accessories.filter { $0.requiredLevel <= level }
    }

    /// 投喂一次需要的小鱼干
    static let feedCost = 3

    static func canFeed(state: MascotState, today: String) -> Bool {
        state.lastFedDay != today && state.fish >= feedCost
    }

    static func feed(_ state: MascotState, today: String) -> (state: MascotState, leveledUp: Bool, ok: Bool) {
        guard canFeed(state: state, today: today) else { return (state, false, false) }
        var s = state
        let before = level(forTotalFish: s.totalFish)
        s.fish -= feedCost
        s.fedCount += 1
        s.lastFedDay = today
        s.totalFish += 2
        let after = level(forTotalFish: s.totalFish)
        return (s, after > before, true)
    }

    /// 连续打卡：今天已打过不重复；昨天打过 +1，否则从 1 重新开始
    static func checkIn(_ state: MascotState, today: String, yesterday: String) -> MascotState {
        var s = state
        if s.lastActiveDay == today { return s }
        if s.lastActiveDay == yesterday { s.streakDays += 1 } else { s.streakDays = 1 }
        s.lastActiveDay = today
        s.bestStreak = max(s.bestStreak, s.streakDays)
        return s
    }

    /// 新记账奖励：每新增一笔 +1 小鱼干；样本数据首次同步不奖励
    static func awardForRecords(_ state: MascotState, previousCount: Int, currentCount: Int, seeded: Bool) -> (state: MascotState, earned: Int) {
        guard seeded, currentCount > previousCount else { return (state, 0) }
        let earned = min(50, currentCount - previousCount)
        var s = state
        s.fish += earned
        s.totalFish += earned
        return (s, earned)
    }

    static let pokeLines = [
        "噗噜噗噜～今天记一笔了吗？",
        "小鲸鱼饿了，喂我一条小鱼干吧 🐟",
        "少喝一杯奶茶，能买好多小鱼干呢！",
        "记账不是省钱，是把钱花在更开心的地方～",
        "你负责认真生活，我负责帮你数钱 ✨",
        "连续记账的小主人最帅啦！",
        "预算还剩多少？小鲸鱼帮你盯着呢 👀",
        "噗！今天也要元气满满地记账呀",
        "听说存钱罐里会长出小鱼干？",
        "别担心，花出去的都会变成生活的证据 💙"
    ]

    static func pokeLine(_ state: MascotState) -> String {
        pokeLines[abs(state.pokeCount) % pokeLines.count]
    }
}
