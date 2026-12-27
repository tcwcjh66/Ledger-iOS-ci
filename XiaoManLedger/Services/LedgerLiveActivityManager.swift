import Foundation
#if canImport(ActivityKit) && canImport(WidgetKit)
import ActivityKit
import WidgetKit

// MARK: - 灵动岛 / 锁屏「本月预算」实时活动

@MainActor
enum LedgerLiveActivityManager {

    static var isSupported: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    static func sync(enabled: Bool, snapshot: LedgerSnapshot, now: Date = Date()) {
        guard isSupported else { return }
        if enabled {
            startOrUpdate(snapshot: snapshot, now: now)
        } else {
            endAll()
        }
    }

    static func startOrUpdate(snapshot: LedgerSnapshot, now: Date = Date()) {
        let state = makeState(snapshot: snapshot, now: now)
        let content = ActivityContent(state: state, staleDate: now.addingTimeInterval(1800))
        if let existing = Activity<LedgerActivityAttributes>.activities.first {
            Task { await existing.update(content) }
        } else {
            let attributes = LedgerActivityAttributes(startedAt: now)
            _ = try? Activity<LedgerActivityAttributes>.request(attributes: attributes, content: content, pushType: nil)
        }
    }

    static func endAll() {
        for activity in Activity<LedgerActivityAttributes>.activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    private static func makeState(snapshot: LedgerSnapshot, now: Date) -> LedgerActivityAttributes.ContentState {
        let ym = DateKey.currentYM(now: now)
        let daysLeft = max(1, DateKey.daysLeft(in: ym, now: now))
        let budget = snapshot.totalBudget
        let remaining = budget - snapshot.monthExpense
        let daily = budget > 0 ? max(0, remaining) / Double(daysLeft) : 0
        return LedgerActivityAttributes.ContentState(
            monthTitle: snapshot.monthTitle,
            monthExpense: snapshot.monthExpense,
            totalBudget: budget,
            remaining: remaining,
            dailyAvailable: daily,
            updatedAt: now,
            streakDays: snapshot.streakDays ?? 0,
            mascotFish: snapshot.mascotFish ?? 0,
            mascotLevel: snapshot.mascotLevel ?? 1,
            mascotTitle: snapshot.mascotTitle ?? "记账小鲸鱼",
            mascotAccessory: snapshot.mascotAccessory ?? "",
            fedToday: snapshot.fedToday ?? false
        )
    }
}
#endif
