import Foundation

// MARK: - 周报 / 环比对比 / 异常消费提醒 / 分类预算建议

struct WeekStats: Equatable, Sendable {
    var startKey: String      // 本周一
    var endKey: String        // 本周日
    var expense: Double
    var income: Double
    var count: Int
    var dailyExpense: [Double]    // 周一到周日 7 天
    var prevWeekExpense: Double
    var deltaRatio: Double        // 相对上周变化率，正=多花
    var topCategoryName: String
    var topCategoryAmount: Double
}

struct MonthCompare: Equatable, Sendable {
    var ym: String
    var prevYM: String
    var expense: Double
    var prevExpense: Double
    var income: Double
    var prevIncome: Double
    var expenseDelta: Double      // (本月-上月)/上月；上月为 0 时返回 0
    var incomeDelta: Double
    var count: Int
    var prevCount: Int
}

struct BudgetSuggestion: Identifiable, Equatable, Sendable {
    var id: String { categoryId }
    var categoryId: String
    var name: String
    var icon: String
    var suggested: Double
    var average: Double
    var lastMonth: Double
    var reason: String
}

enum DigestEngine {

    /// 本周（周一 → 周日）统计 + 与上周对比
    static func weekStats(now: Date = Date(), txs: [Tx]) -> WeekStats {
        let cal = DateKey.calendar
        let today = cal.startOfDay(for: now)
        let weekday = (cal.component(.weekday, from: today) + 5) % 7   // 周一=0 ... 周日=6
        let monday = cal.date(byAdding: .day, value: -weekday, to: today) ?? today
        let sunday = cal.date(byAdding: .day, value: 6, to: monday) ?? monday
        let startKey = DateKey.key(from: monday), endKey = DateKey.key(from: sunday)
        let prevStart = cal.date(byAdding: .day, value: -7, to: monday) ?? monday
        let prevEnd = cal.date(byAdding: .day, value: -1, to: monday) ?? monday
        let prevStartKey = DateKey.key(from: prevStart), prevEndKey = DateKey.key(from: prevEnd)

        var expense = 0.0, income = 0.0, prevExp = 0.0
        var count = 0
        var daily = [Double](repeating: 0, count: 7)
        var byCat: [String: Double] = [:]
        for t in txs {
            if t.date >= prevStartKey && t.date <= prevEndKey, t.type == .expense { prevExp += t.amount }
            guard t.date >= startKey && t.date <= endKey else { continue }
            count += 1
            switch t.type {
            case .expense:
                expense += t.amount
                byCat[t.categoryId ?? "other", default: 0] += t.amount
                if let d = cal.date(from: DateComponents(year: Int(t.date.prefix(4)), month: Int(t.date.dropFirst(5).prefix(2)), day: Int(t.date.suffix(2)))) {
                    let idx = (cal.component(.weekday, from: d) + 5) % 7
                    if idx >= 0 && idx < 7 { daily[idx] = Money.round2(daily[idx] + t.amount) }
                }
            case .income: income += t.amount
            case .transfer: break
            }
        }
        expense = Money.round2(expense); income = Money.round2(income); prevExp = Money.round2(prevExp)
        let top = byCat.max { $0.value < $1.value }
        return WeekStats(startKey: startKey, endKey: endKey, expense: expense, income: income, count: count,
                         dailyExpense: daily, prevWeekExpense: prevExp,
                         deltaRatio: prevExp > 0 ? Money.round2((expense - prevExp) / prevExp) : 0,
                         topCategoryName: top?.key ?? "", topCategoryAmount: Money.round2(top?.value ?? 0))
    }

    /// 月度环比（本月 vs 上月）
    static func monthCompare(ym: String, txs: [Tx]) -> MonthCompare {
        let prevYM = DateKey.shiftMonth(ym, by: -1)
        let cur = LedgerMath.monthStats(ym, txs: txs)
        let prev = LedgerMath.monthStats(prevYM, txs: txs)
        let ed = prev.expense > 0 ? Money.round2((cur.expense - prev.expense) / prev.expense) : 0
        let id = prev.income > 0 ? Money.round2((cur.income - prev.income) / prev.income) : 0
        return MonthCompare(ym: ym, prevYM: prevYM, expense: cur.expense, prevExpense: prev.expense,
                            income: cur.income, prevIncome: prev.income, expenseDelta: ed, incomeDelta: id,
                            count: cur.count, prevCount: prev.count)
    }

    /// 异常消费检测：本月分类支出超过「过去 3 个月该分类月均」的 1.5 倍且差额 ≥ ¥50 时提醒（最多 2 条）
    static func anomalies(ym: String, data: LedgerData, now: Date = Date()) -> [Insight] {
        let curStats = LedgerMath.monthStats(ym, txs: data.transactions)
        if curStats.expense <= 0 { return [] }
        var curByCat: [String: Double] = [:]
        for t in data.transactions where t.type == .expense && t.ym == ym { curByCat[t.categoryId ?? "other", default: 0] += t.amount }
        var hist: [String: Double] = [:]
        var histMonths = 0
        for offset in 1...3 {
            let m = DateKey.shiftMonth(ym, by: -offset)
            let st = LedgerMath.monthStats(m, txs: data.transactions)
            guard st.expense > 0 else { continue }
            histMonths += 1
            for t in data.transactions where t.type == .expense && t.ym == m { hist[t.categoryId ?? "other", default: 0] += t.amount }
        }
        guard histMonths > 0 else { return [] }
        // 当月未结束则按已过天数折算整月，避免月初误报
        let currentYM = DateKey.currentYM(now: now)
        let elapsed = DateKey.daysElapsed(in: ym, now: now)
        let totalDays = DateKey.daysInMonth(ym)
        let factor: Double = (ym == currentYM && elapsed < totalDays && elapsed > 0) ? Double(totalDays) / Double(elapsed) : 1.0

        var hits: [(name: String, icon: String, projected: Double, avg: Double, extra: Double)] = []
        for (cid, amount) in curByCat {
            let avg = (hist[cid] ?? 0) / Double(histMonths)
            guard avg > 20 else { continue }
            let projected = amount * factor
            guard projected > avg * 1.5, projected - avg >= 50 else { continue }
            let cat = data.category(cid)
            hits.append((cat?.name ?? "其他", cat?.icon ?? "✨", Money.round2(projected), Money.round2(avg), Money.round2(projected - avg)))
        }
        return hits.sorted { $0.extra > $1.extra }.prefix(2).map { h in
            Insight(icon: "🚨", text: "「\(h.name)」这个月花得有点猛：按目前节奏整月约 ¥\(Money.plain(h.projected))，过去 3 个月平均才 ¥\(Money.plain(h.avg))，多出约 ¥\(Money.plain(h.extra))，要不要刹一下车？")
        }
    }

    /// 分类预算建议：取过去 3 个月分类月均，向上取整到 10 元，作为下月建议预算
    static func budgetSuggestions(data: LedgerData, now: Date = Date(), limit: Int = 4) -> [BudgetSuggestion] {
        let curYM = DateKey.currentYM(now: now)
        var months: [String] = []
        for offset in 1...3 {
            let m = DateKey.shiftMonth(curYM, by: -offset)
            if LedgerMath.monthStats(m, txs: data.transactions).expense > 0 { months.append(m) }
        }
        guard !months.isEmpty else { return [] }
        var totals: [String: Double] = [:]
        var last: [String: Double] = [:]
        let lastYM = months[0]
        for t in data.transactions where t.type == .expense && months.contains(t.ym) {
            let cid = t.categoryId ?? "other"
            totals[cid, default: 0] += t.amount
            if t.ym == lastYM { last[cid, default: 0] += t.amount }
        }
        var out: [BudgetSuggestion] = []
        for (cid, sum) in totals {
            let avg = Money.round2(sum / Double(months.count))
            guard avg >= 30 else { continue }
            let suggested = ceil(avg / 10.0) * 10.0
            let cat = data.category(cid)
            let reason: String
            if let existing = cat?.budget, existing > 0 {
                if existing < avg * 0.9 { reason = "近 3 月平均 ¥\(Money.plain(avg))，当前预算偏紧，建议提到 ¥\(Money.plain(suggested))" }
                else if existing > avg * 1.3 { reason = "近 3 月平均 ¥\(Money.plain(avg))，当前预算偏松，可收紧到 ¥\(Money.plain(suggested))" }
                else { reason = "近 3 月平均 ¥\(Money.plain(avg))，当前预算刚好，可以保持" }
            } else {
                reason = "近 3 月月均 ¥\(Money.plain(avg))，建议设为 ¥\(Money.plain(suggested)) 试试"
            }
            out.append(BudgetSuggestion(categoryId: cid, name: cat?.name ?? "其他", icon: cat?.icon ?? "✨",
                                        suggested: suggested, average: avg, lastMonth: Money.round2(last[cid] ?? 0), reason: reason))
        }
        return out.sorted { $0.average > $1.average }.prefix(limit).map { $0 }
    }

    /// 周报洞察（给首页 / 周报卡用）
    static func weekInsight(now: Date = Date(), txs: [Tx]) -> Insight {
        let w = weekStats(now: now, txs: txs)
        if w.expense <= 0 { return Insight(icon: "🗓️", text: "本周还没花钱记录，记一笔就能解锁周报啦。") }
        let trend: String
        if w.prevWeekExpense > 0 {
            let pct = Int((abs(w.deltaRatio) * 100).rounded())
            trend = w.deltaRatio > 0.02 ? "比上周多花 \(pct)%" : (w.deltaRatio < -0.02 ? "比上周省了 \(pct)%" : "和上周差不多")
        } else { trend = "上周还没有记录" }
        return Insight(icon: "🗓️", text: "本周已花 ¥\(Money.plain(w.expense))，\(trend)。")
    }
}
