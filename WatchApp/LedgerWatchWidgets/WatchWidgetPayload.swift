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