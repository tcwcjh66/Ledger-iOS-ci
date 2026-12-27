import Foundation

// MARK: - v6.0 预算 5.0 + 现金流日历：零基预算、周预算、信封滚存视图与 90 天账单日历（纯 Foundation）

struct ZeroBasedLineV6: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var icon: String
    var budget: Double
    var spent: Double
    var remaining: Double { Money.round2(budget - spent) }
    var progress: Double { budget > 0 ? spent / budget : (spent > 0 ? 1 : 0) }
    var isOver: Bool { remaining < -0.005 }
}

struct ZeroBasedPlanV6: Equatable, Sendable {
    var income: Double
    var allocated: Double
    var unallocated: Double
    var lines: [ZeroBasedLineV6]
    var suggestion: String
    var isBalanced: Bool { abs(unallocated) < 0.01 && allocated > 0 }
    var totalSpent: Double { Money.round2(lines.reduce(0) { $0 + $1.spent }) }
}

struct WeeklyBudgetV6: Equatable, Sendable {
    var weeklyBudget: Double
    var spent: Double
    var remaining: Double
    var daysLeft: Int
    var perDay: Double
    var weekStartKey: String
    var weekEndKey: String
    var isOver: Bool { remaining < -0.005 }
}

struct CashflowDayV6: Identifiable, Equatable, Sendable {
    var date: String
    var events: [CashflowEvent]
    var expense: Double
    var income: Double
    var net: Double
    var id: String { date }
    var hasEvents: Bool { !events.isEmpty }
}

struct CashflowCalendarV6: Equatable, Sendable {
    var days: [CashflowDayV6]
    var next30Expense: Double
    var next60Expense: Double
    var next90Expense: Double
    var next30Income: Double
    var busiestDay: CashflowDayV6?
    var upcomingCount: Int
}

enum BudgetV6Engine {

    static func zeroBased(income: Double, categories: [LedgerCategory], txs: [Tx], ym: String) -> ZeroBasedPlanV6 {
        var spentByCat: [String: Double] = [:]
        for t in txs where t.type == .expense && t.ym == ym {
            spentByCat[t.categoryId ?? "other", default: 0] += t.amount
        }
        let lines = categories.filter { $0.type == .expense && $0.budget > 0 }.map { cat in
            ZeroBasedLineV6(id: cat.id, name: cat.name, icon: cat.icon,
                            budget: Money.round2(cat.budget),
                            spent: Money.round2(spentByCat[cat.id] ?? 0))
        }
        let baseIncome = Money.round2(max(0, income))
        let allocated = Money.round2(lines.reduce(0) { $0 + $1.budget })
        let unallocated = Money.round2(baseIncome - allocated)
        let suggestion: String
        if lines.isEmpty {
            suggestion = "还没有给任何分类设预算：先给餐饮、交通、购物各分一笔，零基预算就开始了。"
        } else if unallocated > 0.005 {
            let target = lines.max { $0.spent / max(0.01, $0.budget) < $1.spent / max(0.01, $1.budget) } ?? lines[0]
            suggestion = "还有 \(Money.symbol(unallocated)) 没分配：可补给压力最大的「\(target.name)」，或直接转入储蓄 / 应急金，做到每一元都有去处。"
        } else if unallocated < -0.005 {
            suggestion = "分类预算比收入多出 \(Money.symbol(-unallocated))：建议从结余最多的分类各收一点，让预算回到平衡。"
        } else {
            suggestion = "每一元都分配好了，零基预算平衡 ✅ 本月按信封额度放心花。"
        }
        return ZeroBasedPlanV6(income: baseIncome, allocated: allocated, unallocated: unallocated, lines: lines, suggestion: suggestion)
    }

    static func weekly(weeklyBudget: Double, txs: [Tx], now: Date = Date()) -> WeeklyBudgetV6 {
        var cal = DateKey.calendar
        cal.firstWeekday = 2
        let bucket = Money.round2(max(0, weeklyBudget))
        let interval = cal.dateInterval(of: .weekOfYear, for: now)
        let start = interval?.start ?? cal.startOfDay(for: now)
        let safeEnd = interval.map { $0.end.addingTimeInterval(-1) } ?? now
        let startKey = DateKey.key(from: start)
        let endKey = DateKey.key(from: safeEnd)
        let spent = Money.round2(txs.filter { $0.type == .expense && $0.goalId == nil && $0.date >= startKey && $0.date <= endKey }.reduce(0) { $0 + $1.amount })
        let remaining = Money.round2(bucket - spent)
        let today = cal.startOfDay(for: now)
        let elapsed = cal.dateComponents([.day], from: cal.startOfDay(for: start), to: today).day ?? 0
        let daysLeft = max(1, 7 - max(0, elapsed))
        let perDay = remaining > 0 ? Money.round2(remaining / Double(daysLeft)) : 0
        return WeeklyBudgetV6(weeklyBudget: bucket, spent: spent, remaining: remaining, daysLeft: daysLeft,
                              perDay: perDay, weekStartKey: startKey, weekEndKey: endKey)
    }

    static func calendar(events: [CashflowEvent], now: Date = Date(), days: Int = 90) -> CashflowCalendarV6 {
        let span = max(1, min(180, days))
        let todayKey = DateKey.key(from: now)
        let end30 = DateKey.key(from: DateKey.addDays(30, to: now))
        let end60 = DateKey.key(from: DateKey.addDays(60, to: now))
        let end90 = DateKey.key(from: DateKey.addDays(span - 1, to: now))
        var byDate: [String: [CashflowEvent]] = [:]
        for e in events { byDate[e.date, default: []].append(e) }
        var out: [CashflowDayV6] = []
        for offset in 0..<span {
            let key = DateKey.key(from: DateKey.addDays(offset, to: now))
            let list = (byDate[key] ?? []).sorted { $0.id < $1.id }
            let expense = Money.round2(list.filter { !$0.isIncome }.reduce(0) { $0 + $1.amount })
            let income = Money.round2(list.filter { $0.isIncome }.reduce(0) { $0 + $1.amount })
            out.append(CashflowDayV6(date: key, events: list, expense: expense, income: income, net: Money.round2(income - expense)))
        }
        let in30 = events.filter { $0.date >= todayKey && $0.date <= end30 }
        let in60 = events.filter { $0.date >= todayKey && $0.date <= end60 }
        let in90 = events.filter { $0.date >= todayKey && $0.date <= end90 }
        let busiest = out.max { ($0.expense, $1.date) < ($1.expense, $0.date) }
        return CashflowCalendarV6(
            days: out,
            next30Expense: Money.round2(in30.filter { !$0.isIncome }.reduce(0) { $0 + $1.amount }),
            next60Expense: Money.round2(in60.filter { !$0.isIncome }.reduce(0) { $0 + $1.amount }),
            next90Expense: Money.round2(in90.filter { !$0.isIncome }.reduce(0) { $0 + $1.amount }),
            next30Income: Money.round2(in30.filter { $0.isIncome }.reduce(0) { $0 + $1.amount }),
            busiestDay: (busiest?.expense ?? 0) > 0.005 ? busiest : nil,
            upcomingCount: in90.filter { !$0.isIncome }.count
        )
    }

    static func safeToSpend(budget: Double, data: LedgerData, upcoming: Double, now: Date = Date()) -> SafeToSpend {
        let ym = DateKey.currentYM(now: now)
        let spent = LedgerMath.monthStats(ym, txs: data.transactions).expense
        return CashflowEngine.safeToSpend(budget: budget, spent: spent, upcoming: upcoming, now: now)
    }

    static func sheetSummary(plan: ZeroBasedPlanV6, weekly: WeeklyBudgetV6, calendar: CashflowCalendarV6) -> String {
        var lines: [String] = []
        lines.append("零基预算：收入 \(Money.symbol(plan.income)) · 已分配 \(Money.symbol(plan.allocated)) · 未分配 \(Money.symbol(plan.unallocated))")
        lines.append("本周预算 \(Money.symbol(weekly.weeklyBudget))，已花 \(Money.symbol(weekly.spent))，还剩 \(Money.symbol(weekly.remaining))，日均 \(Money.symbol(weekly.perDay))")
        lines.append("未来 30 天固定账单 \(Money.symbol(calendar.next30Expense)) · 60 天 \(Money.symbol(calendar.next60Expense)) · 90 天 \(Money.symbol(calendar.next90Expense))")
        return lines.joined(separator: "\n")
    }
}