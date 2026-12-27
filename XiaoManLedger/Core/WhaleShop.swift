import Foundation

// MARK: - v3.6 小鲸鱼鱼干商店 / 换装（纯 Foundation，FunStore 持久化使用 MascotState.ownedAccessoryIds）

struct WhaleShopItem: Identifiable, Equatable, Sendable {
    var id: String { accessory.id }
    var accessory: MascotAccessory
    var price: Int
    var blurb: String
}

enum WhaleShopEngine {

    /// 商店限定配饰：requiredLevel = 99，只能花小鱼干购买（不靠等级白嫖）
    static let shopAccessories: [MascotAccessory] = [
        MascotAccessory(id: "wizard", emoji: "🎩", name: "魔法礼帽", requiredLevel: 99),
        MascotAccessory(id: "headphone", emoji: "🎧", name: "降噪耳机", requiredLevel: 99),
        MascotAccessory(id: "bowtie", emoji: "🎀", name: "草莓蝴蝶结", requiredLevel: 99),
        MascotAccessory(id: "flower", emoji: "🌻", name: "向日葵发卡", requiredLevel: 99),
        MascotAccessory(id: "rocket", emoji: "🚀", name: "冲浪小火箭", requiredLevel: 99),
        MascotAccessory(id: "diamond", emoji: "💎", name: "鲸鱼钻石皇冠", requiredLevel: 99)
    ]

    static let items: [WhaleShopItem] = [
        WhaleShopItem(accessory: shopAccessories[0], price: 18, blurb: "记账小魔法师，一挥魔杖预算就平衡了"),
        WhaleShopItem(accessory: shopAccessories[1], price: 22, blurb: "戴上以后，自动屏蔽「再买一件」的冲动"),
        WhaleShopItem(accessory: shopAccessories[2], price: 26, blurb: "可可爱爱去记账，奶茶也会少点一杯"),
        WhaleShopItem(accessory: shopAccessories[3], price: 30, blurb: "向阳生长，小金库每天多一点阳光"),
        WhaleShopItem(accessory: shopAccessories[4], price: 38, blurb: "攒钱速度像火箭一样冲上云霄"),
        WhaleShopItem(accessory: shopAccessories[5], price: 52, blurb: "最高级的鲸鱼王冠，送给坚持记账的你")
    ]

    static func item(_ id: String) -> WhaleShopItem? { items.first { $0.accessory.id == id } }

    static func allAccessories() -> [MascotAccessory] {
        MascotEngine.accessories + shopAccessories
    }

    static func accessory(_ id: String) -> MascotAccessory? {
        MascotEngine.accessory(id) ?? shopAccessories.first { $0.id == id }
    }

    static func isOwned(_ id: String, state: MascotState) -> Bool {
        state.ownedAccessoryIds.contains(id)
    }

    static func canBuy(_ item: WhaleShopItem, state: MascotState) -> Bool {
        !isOwned(item.id, state: state) && state.fish >= item.price
    }

    /// 购买：扣小鱼干、写入 ownedAccessoryIds，不会降低累计 totalFish（等级不变）
    static func buy(state: MascotState, itemId: String) -> (state: MascotState, ok: Bool, message: String) {
        guard let item = item(itemId) else { return (state, false, "商店里没有这件配饰") }
        if isOwned(item.id, state: state) { return (state, false, "已经拥有「\(item.accessory.name)」啦") }
        guard state.fish >= item.price else {
            return (state, false, "小鱼干还差 \(item.price - state.fish) 条，去记一笔攒起来吧 🐟")
        }
        var s = state
        s.fish -= item.price
        s.ownedAccessoryIds.append(item.id)
        return (s, true, "买到了「\(item.accessory.name)」！已放进衣帽间")
    }
}
