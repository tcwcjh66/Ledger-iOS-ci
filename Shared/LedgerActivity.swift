import Foundation
#if canImport(ActivityKit)
import ActivityKit

// MARK: - 灵动岛 / 锁屏实时预算（ActivityKit，App 与小组件扩展共用）

public struct LedgerActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        public var monthTitle: String
        public var monthExpense: Double
        public var totalBudget: Double
        public var remaining: Double
        public var dailyAvailable: Double
        public var updatedAt: Date
        // v3.3 小鲸鱼养成状态（随实时活动一起展示）
        public var streakDays: Int
        public var mascotFish: Int
        public var mascotLevel: Int
        public var mascotTitle: String
        public var mascotAccessory: String
        public var fedToday: Bool

        public init(monthTitle: String, monthExpense: Double, totalBudget: Double, remaining: Double, dailyAvailable: Double, updatedAt: Date,
                    streakDays: Int = 0, mascotFish: Int = 0, mascotLevel: Int = 1, mascotTitle: String = "记账小鲸鱼",
                    mascotAccessory: String = "", fedToday: Bool = false) {
            self.monthTitle = monthTitle
            self.monthExpense = monthExpense
            self.totalBudget = totalBudget
            self.remaining = remaining
            self.dailyAvailable = dailyAvailable
            self.updatedAt = updatedAt
            self.streakDays = streakDays
            self.mascotFish = mascotFish
            self.mascotLevel = mascotLevel
            self.mascotTitle = mascotTitle
            self.mascotAccessory = mascotAccessory
            self.fedToday = fedToday
        }
    }

    public var startedAt: Date

    public init(startedAt: Date = Date()) {
        self.startedAt = startedAt
    }
}
#endif
