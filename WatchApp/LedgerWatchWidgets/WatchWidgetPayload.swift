import Foundation

// MARK: - Ledger Watch 小组件专用轻量快照解码
//
// Widget Extension 不链接 WatchConnectivity，只读取 Watch App 写入的同一份 JSON 快照。
// 字段与 WatchApp/LedgerWatch/WatchPayload.swift 中的 WatchSnapshot 保持完全一致；
// 优先读取 App Group（若签名环境支持），否则回退到标准 UserDefaults。

struct WatchSnapshot: Codable, Equatable {
    var monthTitle: String = "12月"
    var monthExpense: Double = 0
    var monthIncome: Double = 0
    var totalBudget: Double = 0
    var netWorth: Double = 0
    var topCategoryName: String = ""
    var goalSaved: Double = 0
    var goalTarget: Double = 0
    var updatedAt: Date = Date()
    var isSample: Bool = true
    var mascotLevel: Int? = nil
    var streakDays: Int? = nil
    var fishCount: Int? = nil
    var todayExpense: Double? = nil
    var recent7Days: [Double]? = nil
    var travelName: String? = nil
    var travelCurrency: String? = nil
    var travelBudgetProgress: Double? = nil

    var budgetProgress: Double { totalBudget > 0 ? min(1.5, max(0, monthExpense / totalBudget)) : 0 }
    var budgetRemaining: Double { totalBudget - monthExpense }
    var dailyAvailable: Double {
        let cal = Calendar.current
        let dim = cal.range(of: .day, in: .month, for: updatedAt)?.count ?? 30
        let day = cal.component(.day, from: updatedAt)
        return budgetRemaining > 0 ? budgetRemaining / Double(max(1, dim - day + 1)) : 0
    }

    static let placeholder = WatchSnapshot(monthTitle: "12月", monthExpense: 1827.89, monthIncome: 2000, totalBudget: 2200,
                                           netWorth: 4274.29, topCategoryName: "餐饮", goalSaved: 0, goalTarget: 0,
                                           updatedAt: Date(), isSample: true)
}

extension WatchSnapshot {
    private enum CodingKeys: String, CodingKey {
        case monthTitle, monthExpense, monthIncome, totalBudget, netWorth, topCategoryName, goalSaved, goalTarget,
             updatedAt, isSample, mascotLevel, streakDays, fishCount, todayExpense, recent7Days,
             travelName, travelCurrency, travelBudgetProgress
    }

    /// 与主 App / Watch App 同步：旧版载荷缺字段时回落默认值，保证表盘小组件不因升级丢数据。
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        monthTitle = try c.decodeIfPresent(String.self, forKey: .monthTitle) ?? "12月"
        monthExpense = try c.decodeIfPresent(Double.self, forKey: .monthExpense) ?? 0
        monthIncome = try c.decodeIfPresent(Double.self, forKey: .monthIncome) ?? 0
        totalBudget = try c.decodeIfPresent(Double.self, forKey: .totalBudget) ?? 0
        netWorth = try c.decodeIfPresent(Double.self, forKey: .netWorth) ?? 0
        topCategoryName = try c.decodeIfPresent(String.self, forKey: .topCategoryName) ?? ""
        goalSaved = try c.decodeIfPresent(Double.self, forKey: .goalSaved) ?? 0
        goalTarget = try c.decodeIfPresent(Double.self, forKey: .goalTarget) ?? 0
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date(timeIntervalSince1970: 0)
        isSample = try c.decodeIfPresent(Bool.self, forKey: .isSample) ?? true
        mascotLevel = try c.decodeIfPresent(Int.self, forKey: .mascotLevel)
        streakDays = try c.decodeIfPresent(Int.self, forKey: .streakDays)
        fishCount = try c.decodeIfPresent(Int.self, forKey: .fishCount)
        todayExpense = try c.decodeIfPresent(Double.self, forKey: .todayExpense)
        recent7Days = try c.decodeIfPresent([Double].self, forKey: .recent7Days)
        travelName = try c.decodeIfPresent(String.self, forKey: .travelName)
        travelCurrency = try c.decodeIfPresent(String.self, forKey: .travelCurrency)
        travelBudgetProgress = try c.decodeIfPresent(Double.self, forKey: .travelBudgetProgress)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(monthTitle, forKey: .monthTitle); try c.encode(monthExpense, forKey: .monthExpense)
        try c.encode(monthIncome, forKey: .monthIncome); try c.encode(totalBudget, forKey: .totalBudget)
        try c.encode(netWorth, forKey: .netWorth); try c.encode(topCategoryName, forKey: .topCategoryName)
        try c.encode(goalSaved, forKey: .goalSaved); try c.encode(goalTarget, forKey: .goalTarget)
        try c.encode(updatedAt, forKey: .updatedAt); try c.encode(isSample, forKey: .isSample)
        try c.encodeIfPresent(mascotLevel, forKey: .mascotLevel); try c.encodeIfPresent(streakDays, forKey: .streakDays)
        try c.encodeIfPresent(fishCount, forKey: .fishCount); try c.encodeIfPresent(todayExpense, forKey: .todayExpense)
        try c.encodeIfPresent(recent7Days, forKey: .recent7Days); try c.encodeIfPresent(travelName, forKey: .travelName)
        try c.encodeIfPresent(travelCurrency, forKey: .travelCurrency); try c.encodeIfPresent(travelBudgetProgress, forKey: .travelBudgetProgress)
    }
}

enum WatchStore {
    private static let snapshotKey = "ledger.watch.snapshot"
    static let appGroupSuite = "group.com.xiaoman.ledger"

    static func loadSnapshot() -> WatchSnapshot? {
        let raw = UserDefaults(suiteName: appGroupSuite)?.data(forKey: snapshotKey)
            ?? UserDefaults.standard.data(forKey: snapshotKey)
        guard let raw else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(WatchSnapshot.self, from: raw)
    }
}