import Foundation

// MARK: - App 与小组件共享契约（同时编译进主 App 与 Widget Extension 两个 target）
//
// 主 App 每次保存数据后把一份轻量快照写到 App Group 容器，小组件只读快照、不碰数据库。
// 免费 Apple ID 签名不支持 App Groups 能力：此时容器不可用，小组件自动回退到占位快照，不会崩溃。

public enum LedgerShared {
    public static let appGroupID = "group.com.xiaoman.ledger"
    public static let snapshotFileName = "ledger-snapshot.json"
    public static let widgetKind = "XiaoManLedgerWidget"
    public static let deepLinkScheme = "xiaoman"
}

public struct LedgerSnapshot: Codable, Equatable, Sendable {
    public var monthTitle: String
    public var monthExpense: Double
    public var monthIncome: Double
    public var monthCount: Int
    public var totalBudget: Double
    public var netWorth: Double
    public var goalSaved: Double
    public var goalTarget: Double
    public var goalCount: Int
    public var goalDoneCount: Int
    public var topCategoryName: String
    public var topCategoryIcon: String
    public var topCategoryAmount: Double
    public var isSample: Bool
    public var updatedAt: Date
    // v3.2 趣味小组件字段（可选，兼容旧快照）
    public var streakDays: Int? = nil
    public var mascotFish: Int? = nil
    public var mascotLevel: Int? = nil
    public var mascotTitle: String? = nil
    public var mascotAccessory: String? = nil
    public var mascotMotto: String? = nil
    public var fedToday: Bool? = nil
    public var themeID: String? = nil

    public init(monthTitle: String, monthExpense: Double, monthIncome: Double, monthCount: Int, totalBudget: Double,
                netWorth: Double, goalSaved: Double, goalTarget: Double, goalCount: Int, goalDoneCount: Int,
                topCategoryName: String, topCategoryIcon: String, topCategoryAmount: Double, isSample: Bool, updatedAt: Date,
                streakDays: Int? = nil, mascotFish: Int? = nil, mascotLevel: Int? = nil, mascotTitle: String? = nil,
                mascotAccessory: String? = nil, mascotMotto: String? = nil, fedToday: Bool? = nil, themeID: String? = nil) {
        self.monthTitle = monthTitle
        self.monthExpense = monthExpense
        self.monthIncome = monthIncome
        self.monthCount = monthCount
        self.totalBudget = totalBudget
        self.netWorth = netWorth
        self.goalSaved = goalSaved
        self.goalTarget = goalTarget
        self.goalCount = goalCount
        self.goalDoneCount = goalDoneCount
        self.topCategoryName = topCategoryName
        self.topCategoryIcon = topCategoryIcon
        self.topCategoryAmount = topCategoryAmount
        self.isSample = isSample
        self.updatedAt = updatedAt
        self.streakDays = streakDays
        self.mascotFish = mascotFish
        self.mascotLevel = mascotLevel
        self.mascotTitle = mascotTitle
        self.mascotAccessory = mascotAccessory
        self.mascotMotto = mascotMotto
        self.fedToday = fedToday
        self.themeID = themeID
    }

    public var budgetProgress: Double {
        guard totalBudget > 0 else { return 0 }
        return min(1.5, monthExpense / totalBudget)
    }

    public var budgetRemaining: Double {
        totalBudget > 0 ? totalBudget - monthExpense : 0
    }

    public static let placeholder = LedgerSnapshot(
        monthTitle: "12月", monthExpense: 1827.89, monthIncome: 2200, monthCount: 92, totalBudget: 2000,
        netWorth: 4274.29, goalSaved: 180, goalTarget: 500, goalCount: 1, goalDoneCount: 0,
        topCategoryName: "餐饮", topCategoryIcon: "🍜", topCategoryAmount: 851.5, isSample: true, updatedAt: Date()
    )
}

public enum SnapshotStore {
    public static func containerURL() -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: LedgerShared.appGroupID)
    }

    public static func fileURL() -> URL? {
        containerURL()?.appendingPathComponent(LedgerShared.snapshotFileName)
    }

    public static func load() -> LedgerSnapshot? {
        guard let url = fileURL(), let raw = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(LedgerSnapshot.self, from: raw)
    }

    @discardableResult
    public static func save(_ snapshot: LedgerSnapshot) -> Bool {
        guard let url = fileURL() else { return false }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let raw = try? encoder.encode(snapshot) else { return false }
        do {
            try raw.write(to: url, options: [.atomic])
            return true
        } catch {
            return false
        }
    }
}
// MARK: - 小组件 / 控制中心 → App 的「记一笔」桥

/// 小组件交互按钮无法直接写 SwiftData，于是把“请求”写进共享 UserDefaults 再唤起 App：
/// App 激活时读取并弹出记一笔面板（有 App Group 时跨进程生效；免费签名下退化为普通打开 App）。
public enum QuickAddBridge {
    public static let pendingKey = "ledger.pendingQuickAddAmount"

    private static var defaults: UserDefaults {
        UserDefaults(suiteName: LedgerShared.appGroupID) ?? .standard
    }

    /// amount 为 nil 表示只要求打开记一笔面板
    public static func request(amount: Double?) {
        defaults.set(amount ?? -1.0, forKey: pendingKey)
    }

    /// 返回 nil = 没有待处理的请求；"" = 有待处理请求但没带金额；"12.5" = 带预设金额
    public static func consumeAmountText() -> String? {
        guard defaults.object(forKey: pendingKey) != nil else { return nil }
        let value = defaults.double(forKey: pendingKey)
        defaults.removeObject(forKey: pendingKey)
        guard value > 0 else { return "" }
        var text = String(format: "%.2f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text
    }
}
