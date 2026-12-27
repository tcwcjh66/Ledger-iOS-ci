import Foundation

// MARK: - iPhone 端 Apple Watch 轻量快照（与 WatchApp/LedgerWatch/WatchPayload.swift 保持字段一致）
// WatchApp 是独立 target，iPhone 主 App 需要自己的镜像类型来编码 updateApplicationContext 数据。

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
    // v4.0 Watch 独立端 2.0
    var todayExpense: Double? = nil
    /// 近 7 日每日支出（旧 → 新，最后一个是今天）
    var recent7Days: [Double]? = nil
    var travelName: String? = nil
    var travelCurrency: String? = nil
    /// 0...1.5，>1 表示超出旅行预算
    var travelBudgetProgress: Double? = nil
}

extension WatchSnapshot {
    private enum CodingKeys: String, CodingKey {
        case monthTitle, monthExpense, monthIncome, totalBudget, netWorth, topCategoryName, goalSaved, goalTarget,
             updatedAt, isSample, mascotLevel, streakDays, fishCount, todayExpense, recent7Days,
             travelName, travelCurrency, travelBudgetProgress
    }

    /// v7.3 兼容解码：旧版小组件/手表载荷缺少非可选字段时回落默认值，不再整份丢弃。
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