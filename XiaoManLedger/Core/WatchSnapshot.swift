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
}