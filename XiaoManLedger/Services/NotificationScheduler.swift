import Foundation
import UserNotifications

// MARK: - 本地通知调度：每日记账提醒、存钱目标到期提醒、周期记账当日提醒、预算 90% 提醒

@MainActor
final class NotificationScheduler {
    static let shared = NotificationScheduler()

    private let center = UNUserNotificationCenter.current()
    private let dailyID = "ledger.daily.reminder"
    private let goalPrefix = "ledger.goal."
    private let recurringPrefix = "ledger.recurring."
    private let budgetID = "ledger.budget.alert"
    private let radarPrefix = "ledger.radar."

    private init() {}

    /// 请求通知权限；已授权返回 true
    func requestAuthorizationIfNeeded() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        default:
            return false
        }
    }

    /// 根据当前账本重置全部计划中的本地通知（幂等，可反复调用）
    func sync(store: LedgerStore) async {
        let settings = store.settings
        var needAuth = settings.reminderEnabled
        if !store.goals.isEmpty { needAuth = needAuth || settings.reminderEnabled }
        let granted = needAuth ? await requestAuthorizationIfNeeded() : false

        center.removePendingNotificationRequests(withIdentifiers: [dailyID])
        let pending = await center.pendingNotificationRequests()
        let stale = pending.map(\.identifier).filter { $0.hasPrefix(goalPrefix) || $0.hasPrefix(recurringPrefix) || $0 == budgetID || $0.hasPrefix(radarPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: stale)

        // 1) 每日记账提醒
        if settings.reminderEnabled, granted {
            let content = UNMutableNotificationContent()
            content.title = "今天记一笔了吗？"
            content.body = "花 10 秒记下今天的收支，Ledger 帮你算好这个月还能花多少。"
            content.sound = .default
            var comps = DateComponents()
            comps.hour = min(max(settings.reminderHour, 0), 23)
            comps.minute = 0
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            try? await center.add(UNNotificationRequest(identifier: dailyID, content: content, trigger: trigger))
        }

        guard granted else { return }

        // 2) 存钱目标：截止日前 1 天 10:00 提醒（未达成且截止日未过）
        let now = Date()
        let cal = Calendar.current
        for goal in store.goals {
            guard let deadlineKey = goal.deadline else { continue }
            let saved = store.goalSaved(goal.id)
            guard saved < goal.target else { continue }
            let deadline = DateKey.date(from: deadlineKey)
            guard deadline >= DateKey.date(from: DateKey.key(from: now)) else { continue }
            let fireDay = DateKey.addDays(-1, to: deadline)
            var comps = cal.dateComponents([.year, .month, .day], from: max(fireDay, now))
            comps.hour = 10; comps.minute = 0
            guard let fireDate = cal.date(from: comps), fireDate > now else { continue }
            let content = UNMutableNotificationContent()
            content.title = "存钱目标「\(goal.name)」快到期啦"
            content.body = "还差 \(Money.symbol(goal.target - saved)) 就达成，今天要不要再存一点？"
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: cal.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate), repeats: false)
            try? await center.add(UNNotificationRequest(identifier: goalPrefix + goal.id, content: content, trigger: trigger))
        }

        // 3) 周期记账：下一次扣款当天 09:00 提醒
        for rule in store.recurring where rule.enabled {
            if let next = nextOccurrence(of: rule, now: now) {
                var comps = cal.dateComponents([.year, .month, .day], from: next)
                comps.hour = 9; comps.minute = 0
                guard let fireDate = cal.date(from: comps), fireDate > now else { continue }
                let content = UNMutableNotificationContent()
                content.title = "今天有一笔周期\(rule.type == .income ? "收入" : "支出")"
                let catName = store.category(rule.categoryId)?.name ?? "周期记账"
                content.body = "\(catName) \(Money.symbol(rule.amount))\(rule.note.isEmpty ? "" : " · \(rule.note)") 会在今天自动入账。"
                content.sound = .default
                let trigger = UNCalendarNotificationTrigger(dateMatching: cal.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate), repeats: false)
                try? await center.add(UNNotificationRequest(identifier: recurringPrefix + rule.id, content: content, trigger: trigger))
            }
        }

        // 4) 提醒中心（v3.8）：借还款到期 / 预算风险 / 涨价等，按日期 09:30 本地通知
        let reminderNow = Date()
        for item in store.reminderItems(now: reminderNow).prefix(6) {
            guard let key = item.dateKey, let day = Optional(DateKey.date(from: key)), day >= DateKey.date(from: DateKey.key(from: reminderNow)) else { continue }
            var comps = cal.dateComponents([.year, .month, .day], from: day)
            comps.hour = 9; comps.minute = 30
            guard let fireDate = cal.date(from: comps), fireDate > reminderNow else { continue }
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.detail
            content.sound = .default
            let trigger = UNCalendarNotificationTrigger(dateMatching: cal.dateComponents([.year, .month, .day, .hour, .minute], from: fireDate), repeats: false)
            try? await center.add(UNNotificationRequest(identifier: radarPrefix + item.id, content: content, trigger: trigger))
        }
    }

    /// 当月支出达到预算 90% 时立即提醒一次（每月只提醒一次）
    func alertBudgetIfNeeded(store: LedgerStore) async {
        let now = Date()
        let ym = DateKey.currentYM(now: now)
        let budget = store.settings.totalBudget
        guard budget > 0 else { return }
        let stats = store.monthStats(ym)
        guard stats.expense >= budget * 0.9 else { return }
        guard store.settings.lastBudgetAlertYM != ym else { return }
        guard await requestAuthorizationIfNeeded() else { return }
        let content = UNMutableNotificationContent()
        let left = budget - stats.expense
        content.title = left >= 0 ? "本月预算已用 90%" : "本月预算已超支"
        content.body = left >= 0
            ? "还剩 \(Money.symbol(left))，距离月底还有 \(DateKey.daysLeft(in: ym, now: now)) 天，悠着点花。"
            : "已经超出预算 \(Money.symbol(-left))，打开 Ledger 看看哪里花多了。"
        content.sound = .default
        try? await center.add(UNNotificationRequest(identifier: budgetID, content: content, trigger: nil))
        store.markBudgetAlert(ym)
    }

    private func nextOccurrence(of rule: RecurringRule, now: Date) -> Date? {
        let currentYM = DateKey.currentYM(now: now)
        let futureYM = DateKey.shiftMonth(currentYM, by: 1)
        for ym in [currentYM, futureYM] {
            let dim = DateKey.daysInMonth(ym)
            let day = min(max(rule.day, 1), dim)
            let key = String(format: "%@-%02d", ym, day)
            let date = DateKey.date(from: key)
            if date >= DateKey.date(from: DateKey.todayKey(now: now)) { return date }
        }
        return nil
    }
}
