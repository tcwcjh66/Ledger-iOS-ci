import Foundation

// MARK: - v6.0 主题与动效 2.0：主题季、分享卡片模板、节日彩蛋（纯 Foundation 数据与文案）

struct ThemeSeasonV6: Identifiable, Equatable, Sendable {
    var id: String { themeID }
    var name: String
    var emoji: String
    var tagline: String
    var themeID: String
    var badge: String
}

struct ShareTemplateV6: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var emoji: String
    var subtitle: String
    var tagline: String
    var colorsHex: [UInt32]
}

struct EasterEggV6: Equatable, Sendable {
    var emoji: String
    var title: String
    var message: String
}

enum ThemeMotionV6 {

    static let seasons: [ThemeSeasonV6] = [
        ThemeSeasonV6(name: "冰川透蓝", emoji: "🧊", tagline: "白到冰蓝的液态玻璃，清透但不冷", themeID: "glacier", badge: "v6 新皮肤"),
        ThemeSeasonV6(name: "奶油海盐", emoji: "🫧", tagline: "奶油白 + 浅海盐蓝，软乎乎的清爽", themeID: "cream", badge: "v6 新皮肤"),
        ThemeSeasonV6(name: "落日汽水", emoji: "🌇", tagline: "蜜桃橘到奶油紫的晚霞渐变", themeID: "sodaPop", badge: "v6 新皮肤"),
        ThemeSeasonV6(name: "极光薄荷", emoji: "🌌", tagline: "薄荷青与极光蓝交叠的梦幻感", themeID: "aurora", badge: "v6 新皮肤")
    ]

    static let templates: [ShareTemplateV6] = [
        ShareTemplateV6(id: "glass", title: "冰透玻璃", emoji: "🧊", subtitle: "白蓝渐变 · 干净高级", tagline: "把日子记成喜欢的样子",
                        colorsHex: [0x6FD3FF, 0x45AEFF, 0x8E9BFF]),
        ShareTemplateV6(id: "candy", title: "糖果汽水", emoji: "🫧", subtitle: "蜜桃薄荷 · 活泼有趣", tagline: "每一笔都冒小泡泡",
                        colorsHex: [0xFFC2B0, 0xFF8E7A, 0xFFD45E]),
        ShareTemplateV6(id: "lilac", title: "紫雾极光", emoji: "🔮", subtitle: "丁香紫 · 氛围感", tagline: "钱要花在心动的地方",
                        colorsHex: [0xC9B8FF, 0x927FFF, 0x6FE3FF])
    ]

    static func shareText(data: LedgerData, template: ShareTemplateV6, nickname: String, now: Date = Date()) -> String {
        let ym = DateKey.currentYM(now: now)
        let st = LedgerMath.monthStats(ym, txs: data.transactions)
        let slices = LedgerMath.expenseSlices(st, categories: data.categories)
        let top = slices.first
        let persona = PersonalityEngine.analyze(txs: data.transactions, categories: data.categories, now: now)
        var lines: [String] = []
        lines.append("\(template.emoji) Ledger · \(template.title) 月报卡片")
        lines.append("\(nickname) 的 \(DateKey.year(of: ym)) 年 \(DateKey.month(of: ym)) 月")
        lines.append("支出 \(Money.symbol(st.expense)) · 结余 \(Money.symbol(Money.round2(st.income - st.expense))) · \(st.count) 笔")
        if let top, top.amount > 0 {
            lines.append("最大支出：\(top.name) \(Money.symbol(top.amount))")
        }
        lines.append("消费人格：\(persona.emoji) \(persona.title) · \(persona.subtitle)")
        lines.append("—— \(template.tagline) ——")
        return lines.joined(separator: "\n")
    }

    static func shareTextAllThemesHint() -> String {
        "12 套主题 + 自定义配色，白蓝底板与液态玻璃在所有页面保持一致。"
    }

    static func easterEgg(now: Date = Date()) -> EasterEggV6? {
        let comps = DateKey.calendar.dateComponents([.month, .day], from: now)
        switch (comps.month ?? 0, comps.day ?? 0) {
        case (1, 1):
            return EasterEggV6(emoji: "🎆", title: "元旦彩蛋", message: "新的一年，小鲸鱼祝你每一笔都花得明白。")
        case (2, 14):
            return EasterEggV6(emoji: "💌", title: "情人节彩蛋", message: "给喜欢的人花钱也要记得给自己留一笔心愿基金。")
        case (6, 1):
            return EasterEggV6(emoji: "🎈", title: "儿童节彩蛋", message: "今天允许自己买一颗糖，快乐也值得入账。")
        case (10, 31):
            return EasterEggV6(emoji: "🎃", title: "万圣节彩蛋", message: "不给糖就捣蛋？小鲸鱼已经帮你把糖果预算藏好了。")
        case (12, 25):
            return EasterEggV6(emoji: "🎄", title: "圣诞彩蛋", message: "雪松、热可可和年度账本，一起迎接新的一年。")
        default:
            return nil
        }
    }

    static func accentHexSuggestions(forThemeID id: String) -> [UInt32] {
        switch id {
        case "glacier": return [0x3EA5FF, 0x6FD3FF, 0x5B8CFF, 0x7CD8F0]
        case "cream": return [0x63B7FF, 0x8ED8E8, 0xF5B8A8, 0x7CC9C0]
        case "sodaPop": return [0xFF9A7A, 0xFFB86B, 0xFF8FB0, 0xC4A6FF]
        case "aurora": return [0x4FD6C0, 0x6F9BFF, 0x9BE8D8, 0x8E8CFF]
        default: return [0x3EA5FF, 0x7AD7FF, 0xB69CFF, 0x5FE0C4]
        }
    }
}