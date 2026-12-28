import Foundation

// MARK: - v8.0 工程 6：系统融合 3.0 内核
// 汇总 Spotlight 全库条目、控制中心/小组件/实时活动/Watch/深链状态，供系统页与 SpotlightIndexer 复用。

struct SystemFusionItemV8: Identifiable, Sendable, Equatable {
    var id: String
    var title: String
    var detail: String
    var icon: String
    var active: Bool
}

struct SpotlightEntryV8: Identifiable, Sendable, Equatable {
    var id: String
    var title: String
    var description: String
    var keywords: [String]
    var route: String
}

enum SystemFusionV8 {
    static let deepLinks: [(title: String, url: String)] = [
        ("打开 v8.0 工程中心", "xiaoman://v8"),
        ("问 AI 财务总监", "xiaoman://v8?focus=director"),
        ("复式财务内核", "xiaoman://v8?focus=accounting"),
        ("全渠道自动记账", "xiaoman://v8?focus=pipeline"),
        ("同步 4.0", "xiaoman://v8?focus=sync"),
        ("长期财务规划", "xiaoman://v8?focus=planning"),
        ("系统融合 3.0", "xiaoman://v8?focus=system"),
        ("工程现代化", "xiaoman://v8?focus=engineering")
    ]

    static func items(spotlightCount: Int, liveSupported: Bool, liveEnabled: Bool,
                      watchPaired: Bool, cloudAvailable: Bool) -> [SystemFusionItemV8] {
        [
            SystemFusionItemV8(id: "spotlight", title: "Spotlight 全库搜索",
                               detail: "已索引 \(spotlightCount) 条账单/目标/分类/账户，可在系统搜索直接跳转", icon: "🔎", active: spotlightCount > 0),
            SystemFusionItemV8(id: "siri", title: "Siri 与快捷指令",
                               detail: "保留 10 条 App Shortcuts，并新增 v8 文本入账/问总监 App Intents", icon: "🎙️", active: true),
            SystemFusionItemV8(id: "widget", title: "小组件 + 控制中心",
                               detail: "新增 v8 工程中心控制按钮与财务总监快捷指令，不占用 App Shortcut 配额", icon: "🧩", active: true),
            SystemFusionItemV8(id: "live", title: "实时活动 / 灵动岛",
                               detail: liveSupported ? (liveEnabled ? "设备支持且已开启，预算进度实时展示" : "设备支持，可在设置中开启实时活动") : "当前设备不支持实时活动", icon: "🏝️",
                               active: liveSupported && liveEnabled),
            SystemFusionItemV8(id: "watch", title: "Apple Watch 伴随端",
                               detail: watchPaired ? "已配对 Apple Watch，可查看今日流水与净资产快照" : "未检测到已配对 Watch，安装后自动同步快照", icon: "⌚️", active: watchPaired),
            SystemFusionItemV8(id: "cloud", title: "iCloud / WebDAV 多端通道",
                               detail: cloudAvailable ? "iCloud 容器在线，可与 WebDAV、离线增量包三通道并行" : "iCloud 未登录时可使用 WebDAV 或离线增量包", icon: "☁️", active: cloudAvailable)
        ]
    }

    /// 账单最多 240 条 + 账户/分类/目标，合计控制在 300 条内，避免 Spotlight 索引膨胀。
    static func spotlightEntries(data: LedgerData) -> [SpotlightEntryV8] {
        let txs = data.transactions.sorted { $0.createdAt > $1.createdAt }.prefix(240).map { tx -> SpotlightEntryV8 in
            let category = data.categoryName(tx.categoryId)
            let account = data.accountName(tx.accountId)
            let kind = tx.type.title
            let title = tx.note.isEmpty ? "\(category) · \(Money.symbol(tx.amount))" : tx.note
            return SpotlightEntryV8(
                id: tx.id, title: title,
                description: "\(tx.date) · \(kind) \(category) · \(account) · \(Money.symbol(tx.amount))",
                keywords: ["Ledger", "账单", kind, category, account, Money.symbol(tx.amount), tx.note],
                route: "bills"
            )
        }
        let goals = data.goals.prefix(20).map { goal in
            SpotlightEntryV8(id: "v8:planning:\(goal.id)", title: "存钱目标 · \(goal.name)",
                             description: "目标 \(Money.symbol(goal.target)) · Ledger 长期财务规划",
                             keywords: ["Ledger", "目标", goal.name, "存钱"], route: "planning")
        }
        let accounts = data.accounts.prefix(20).map { acc in
            SpotlightEntryV8(id: "v8:accounting:\(acc.id)", title: "账户 · \(acc.name)",
                             description: "\(acc.type.title) · Ledger 复式账本",
                             keywords: ["Ledger", "账户", acc.name, acc.type.title], route: "accounting")
        }
        let categories = data.categories.prefix(20).map { cat in
            SpotlightEntryV8(id: "v8:accounting:\(cat.id)", title: "分类 · \(cat.name)",
                             description: "\(cat.type == .income ? "收入" : "支出")分类 · Ledger",
                             keywords: ["Ledger", "分类", cat.name], route: "accounting")
        }
        return Array(txs) + goals + accounts + categories
    }
}