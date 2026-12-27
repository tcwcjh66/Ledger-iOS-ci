import Foundation

// MARK: - v3.7 订阅 2.0：价格历史、年度订阅账单、下次扣款倒计时、家庭分摊（纯 Foundation）

struct SubscriptionPricePoint: Equatable, Sendable {
    var dateKey: String
    var amount: Double
}

struct SubscriptionHistory: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var categoryId: String
    var points: [SubscriptionPricePoint]

    var firstAmount: Double { points.first?.amount ?? 0 }
    var latestAmount: Double { points.last?.amount ?? 0 }
    var lowest: Double { points.map(\.amount).min() ?? 0 }
    var highest: Double { points.map(\.amount).max() ?? 0 }
    var average: Double {
        guard !points.isEmpty else { return 0 }
        return Money.round2(points.reduce(0) { $0 + $1.amount } / Double(points.count))
    }
    var changeAmount: Double { Money.round2(latestAmount - firstAmount) }
    var changeRatio: Double { firstAmount > 0 ? changeAmount / firstAmount : 0 }
    var isPriceUp: Bool { changeAmount >= 1 && changeRatio >= 0.05 }
    var monthsTracked: Int { Set(points.map { String($0.dateKey.prefix(7)) }).count }
    var summary: String {
        if abs(changeAmount) < 0.005 { return "价格稳定 \(Money.symbol(latestAmount))" }
        let arrow = changeAmount > 0 ? "↑" : "↓"
        return "\(Money.symbol(firstAmount)) → \(Money.symbol(latestAmount)) \(arrow) \(String(format: "%.1f%%", abs(changeRatio) * 100))"
    }
}

struct SubscriptionMonthlyBill: Identifiable, Equatable, Sendable {
    var month: Int
    var paid: Double
    var projected: Double
    var id: Int { month }
    var total: Double { Money.round2(paid + projected) }
}

struct SubscriptionAnnualBill: Equatable, Sendable {
    var year: Int
    var months: [SubscriptionMonthlyBill]
    var paidTotal: Double
    var projectedTotal: Double
    var total: Double { Money.round2(paidTotal + projectedTotal) }
    var peakMonth: Int? { months.max { $0.total < $1.total }?.month }
    var averageMonthly: Double { Money.round2(total / 12) }
}

enum SubscriptionIntelligence {

    /// 从本机历史支出里提取每个订阅候选的价格时间线（至少 2 笔；按日期升序）
    static func histories(txs: [Tx], now: Date = Date()) -> [SubscriptionHistory] {
        var groups: [String: [Tx]] = [:]
        var titleByKey: [String: String] = [:]
        for tx in txs where tx.type == .expense && tx.goalId == nil {
            let key = SubscriptionDetector.normalize(tx.note)
            guard !key.isEmpty else { continue }
            groups[key, default: []].append(tx)
            if titleByKey[key] == nil { titleByKey[key] = tx.note.trimmingCharacters(in: .whitespacesAndNewlines) }
        }
        var out: [SubscriptionHistory] = []
        for (key, raw) in groups where raw.count >= 2 {
            let asc = raw.sorted { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }
            let pts = asc.map { SubscriptionPricePoint(dateKey: $0.date, amount: Money.round2($0.amount)) }
            out.append(SubscriptionHistory(id: "hist-\(key)", title: titleByKey[key] ?? asc.last!.note,
                                           categoryId: asc.last!.categoryId ?? "", points: pts))
        }
        return out.sorted { lhs, rhs in
            if lhs.isPriceUp != rhs.isPriceUp { return lhs.isPriceUp }
            return (lhs.points.last?.dateKey ?? "") > (rhs.points.last?.dateKey ?? "")
        }
    }

    static func history(for title: String, txs: [Tx]) -> SubscriptionHistory? {
        let key = SubscriptionDetector.normalize(title)
        guard !key.isEmpty else { return nil }
        return histories(txs: txs).first { $0.id == "hist-\(key)" }
    }

    static func nextChargeDate(day: Int, now: Date = Date()) -> String {
        let cal = DateKey.calendar
        let today = cal.startOfDay(for: now)
        let ym = DateKey.currentYM(now: now)
        let dim = DateKey.daysInMonth(ym)
        let clamped = max(1, min(day, dim))
        var comps = cal.dateComponents([.year, .month], from: today)
        comps.day = clamped
        comps.hour = 9
        let thisMonth = cal.date(from: comps) ?? today
        let candidate: Date
        if cal.startOfDay(for: thisMonth) >= today {
            candidate = thisMonth
        } else if let nextMonth = cal.date(byAdding: .month, value: 1, to: thisMonth) {
            let nym = DateKey.ym(from: nextMonth)
            var c = cal.dateComponents([.year, .month], from: nextMonth)
            c.day = max(1, min(day, DateKey.daysInMonth(nym)))
            c.hour = 9
            candidate = cal.date(from: c) ?? nextMonth
        } else {
            candidate = thisMonth
        }
        return DateKey.key(from: candidate)
    }

    static func daysUntilNextCharge(day: Int, now: Date = Date()) -> Int {
        let cal = DateKey.calendar
        let today = cal.startOfDay(for: now)
        let next = cal.startOfDay(for: DateKey.date(from: nextChargeDate(day: day, now: now)))
        return max(0, cal.dateComponents([.day], from: today, to: next).day ?? 0)
    }

    /// 某个订阅的未来 12 个月（按最近一次金额）成本
    static func nextTwelveMonthsCost(amount: Double) -> Double {
        Money.round2(max(0, amount) * 12)
    }

    /// 年度订阅账单：已发生（历史流水按名字匹配）+ 未来月份按当前订阅金额预测
    static func annualBill(year: Int, subscriptions: [SubscriptionItem], txs: [Tx], now: Date = Date()) -> SubscriptionAnnualBill {
        let cal = DateKey.calendar
        let currentYear = cal.component(.year, from: now)
        let currentMonth = cal.component(.month, from: now)
        let names = Set(subscriptions.map { SubscriptionDetector.normalize($0.name) }.filter { !$0.isEmpty })
        let monthlySubtotal = Money.round2(subscriptions.reduce(0) { $0 + max(0, $1.amount) })
        var paidByMonth = [Double](repeating: 0, count: 12)
        if !names.isEmpty {
            for tx in txs where tx.type == .expense && tx.goalId == nil {
                guard tx.date.hasPrefix(String(year) + "-") else { continue }
                let key = SubscriptionDetector.normalize(tx.note)
                guard names.contains(key) else { continue }
                let m = Int(tx.date.dropFirst(5).prefix(2)) ?? 0
                if (1...12).contains(m) { paidByMonth[m - 1] += tx.amount }
            }
        }
        var months: [SubscriptionMonthlyBill] = []
        var paidSum = 0.0, projectedSum = 0.0
        for m in 1...12 {
            let paid = Money.round2(paidByMonth[m - 1])
            let projected: Double
            if year < currentYear || (year == currentYear && m < currentMonth) {
                projected = 0
            } else if year == currentYear && m == currentMonth {
                projected = max(0, Money.round2(monthlySubtotal - paid))
            } else {
                projected = monthlySubtotal
            }
            paidSum += paid; projectedSum += projected
            months.append(SubscriptionMonthlyBill(month: m, paid: paid, projected: projected))
        }
        return SubscriptionAnnualBill(year: year, months: months, paidTotal: Money.round2(paidSum), projectedTotal: Money.round2(projectedSum))
    }

    static func split(_ item: SubscriptionItem, people: Int) -> (perPerson: Double, total: Double) {
        let n = max(1, people)
        let total = Money.round2(max(0, item.amount))
        return (Money.round2(total / Double(n)), total)
    }
}
