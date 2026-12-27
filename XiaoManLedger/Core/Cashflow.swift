import Foundation

// MARK: - v3.4 现金流日历与「今天可以放心花多少」（纯 Foundation，可 Linux 冒烟）

enum CashflowKind: String, Codable, Sendable {
    case recurring, installment

    var title: String { self == .recurring ? "周期账单" : "分期还款" }
    var emoji: String { self == .recurring ? "🔁" : "💳" }
}

struct CashflowEvent: Identifiable, Hashable, Sendable {
    var id: String
    var date: String          // yyyy-MM-dd
    var title: String
    var amount: Double
    var icon: String
    var kind: CashflowKind
    var isIncome: Bool = false

    var ym: String { String(date.prefix(7)) }
}

struct SafeToSpend: Equatable, Sendable {
    var monthlyBudget: Double
    var spent: Double
    var upcoming: Double
    var available: Double
    var daysLeft: Int
    var perDay: Double

    var isOver: Bool { available < 0 }
}

enum CashflowEngine {

    /// 某个「每月几号」在从 now 开始的未来 days 天（含今天）内的所有落点
    static func occurrences(day: Int, from now: Date, days: Int = 30) -> [String] {
        let target = max(1, day)
        var out: [String] = []
        let span = max(0, days)
        for offset in 0...span {
            let d = DateKey.addDays(offset, to: now)
            let key = DateKey.key(from: d)
            let dim = DateKey.daysInMonth(DateKey.ym(fromDayKey: key))
            if DateKey.dayOfMonth(key) == min(target, dim) { out.append(key) }
        }
        return out
    }

    /// 未来 days 天（含今天）需要支付的周期账单与未还分期
    static func events(recurring: [RecurringRule], installments: [InstallmentPlan], now: Date = Date(), days: Int = 30) -> [CashflowEvent] {
        var out: [CashflowEvent] = []
        let today = DateKey.todayKey(now: now)
        for rule in recurring where rule.enabled {
            for date in occurrences(day: rule.day, from: now, days: days) {
                let title = rule.note.trimmingCharacters(in: .whitespacesAndNewlines)
                out.append(CashflowEvent(id: "rec-\(rule.id)-\(date)", date: date,
                                         title: title.isEmpty ? (rule.type == .income ? "周期收入" : "周期支出") : title,
                                         amount: rule.amount,
                                         icon: rule.type == .income ? "💰" : "🔁", kind: .recurring,
                                         isIncome: rule.type == .income))
            }
        }
        let currentYM = DateKey.currentYM(now: now)
        let upperYM = DateKey.ym(from: DateKey.addDays(days, to: now))
        for plan in installments where !plan.isFinished {
            let dueYM = DateKey.shiftMonth(plan.startYM, by: plan.paidMonths)
            if dueYM < currentYM { continue }
            if dueYM > upperYM { continue }
            let dim = DateKey.daysInMonth(dueYM)
            let day = min(10, dim)
            let date = "\(dueYM)-\(String(format: "%02d", day))"
            if date < today || date > DateKey.key(from: DateKey.addDays(days, to: now)) { continue }
            out.append(CashflowEvent(id: "inst-\(plan.id)-\(dueYM)", date: date,
                                     title: "\(plan.name) · 第 \(plan.paidMonths + 1)/\(plan.months) 期",
                                     amount: plan.monthly, icon: plan.icon.isEmpty ? "💳" : plan.icon,
                                     kind: .installment, isIncome: false))
        }
        return out.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
    }

    static func upcomingTotal(_ events: [CashflowEvent], ym: String) -> Double {
        Money.round2(events.filter { $0.ym == ym && !$0.isIncome }.reduce(0) { $0 + $1.amount })
    }

    static func upcomingTotal(_ events: [CashflowEvent]) -> Double {
        Money.round2(events.filter { !$0.isIncome }.reduce(0) { $0 + $1.amount })
    }

    /// 今天起还能放心花多少：预算 − 本月已花 − 本月剩余计划支出，再摊到剩余天数
    static func safeToSpend(budget: Double, spent: Double, upcoming: Double, now: Date = Date()) -> SafeToSpend {
        let daysLeft = max(1, DateKey.daysLeft(in: DateKey.currentYM(now: now), now: now))
        let available = Money.round2(budget - spent - upcoming)
        let perDay = available > 0 ? Money.round2(available / Double(daysLeft)) : 0
        return SafeToSpend(monthlyBudget: Money.round2(budget), spent: Money.round2(spent),
                           upcoming: Money.round2(upcoming), available: available,
                           daysLeft: daysLeft, perDay: perDay)
    }

    /// 按天分组的日历行（用于未来 30 天流水/账单日历）
    static func groupedByDate(_ events: [CashflowEvent]) -> [(date: String, events: [CashflowEvent])] {
        var order: [String] = []
        var map: [String: [CashflowEvent]] = [:]
        for e in events {
            if map[e.date] == nil { order.append(e.date) }
            map[e.date, default: []].append(e)
        }
        return order.map { ($0, map[$0] ?? []) }
    }
}