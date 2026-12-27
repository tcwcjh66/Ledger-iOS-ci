import Foundation

// MARK: - 数据洞察增强：支出预测、年度账单统计（纯 Foundation，可单测）

struct Forecast: Equatable, Sendable {
    var projectedExpense: Double
    var dailyAverage: Double
    var elapsedDays: Int
    var totalDays: Int
    var isProjected: Bool   // false = 该月已结束或还未开始，预测值等于实际值 / 0
}

struct YearStats: Equatable, Sendable {
    var year: Int
    var expense: Double
    var income: Double
    var balance: Double { Money.round2(income - expense) }
    var savingsRate: Double { income > 0 ? max(0, min(1, (income - expense) / income)) : 0 }
    var count: Int
    var expenseCount: Int
    var maxSingle: Tx?
    var topCategory: CategorySlice?
    var slices: [CategorySlice]
    var monthly: [TrendPoint]
    var monthCount: Int      // 有账单的月份数
    var avgMonthExpense: Double { monthCount > 0 ? Money.round2(expense / Double(monthCount)) : 0 }
}

struct TrendPoint: Identifiable, Hashable, Sendable {
    var id: String { ym }
    var ym: String
    var expense: Double
    var income: Double
}

extension LedgerMath {

    /// 本月最终会花多少钱：按已过去天数的日均外推。历史月份返回实际值，未来月份返回 0。
    static func forecast(ym: String, txs: [Tx], now: Date = Date()) -> Forecast {
        let currentYM = DateKey.currentYM(now: now)
        let total = DateKey.daysInMonth(ym)
        let stats = monthStats(ym, txs: txs)
        if ym < currentYM {
            return Forecast(projectedExpense: stats.expense, dailyAverage: total > 0 ? Money.round2(stats.expense / Double(total)) : 0,
                            elapsedDays: total, totalDays: total, isProjected: false)
        }
        if ym > currentYM {
            return Forecast(projectedExpense: 0, dailyAverage: 0, elapsedDays: 0, totalDays: total, isProjected: false)
        }
        let elapsed = max(1, DateKey.daysElapsed(in: ym, now: now))
        let avg = stats.expense / Double(elapsed)
        return Forecast(projectedExpense: Money.round2(avg * Double(total)), dailyAverage: Money.round2(avg),
                        elapsedDays: elapsed, totalDays: total, isProjected: true)
    }

    /// 给统计页用的“预计本月支出”洞察
    static func forecastInsight(ym: String, data: LedgerData, now: Date = Date()) -> Insight {
        let f = forecast(ym: ym, txs: data.transactions, now: now)
        let stats = monthStats(ym, txs: data.transactions)
        if stats.expense <= 0 {
            return Insight(icon: "🔮", text: "记下几笔之后，Ledger 会按你的日均消费预测这个月最终会花多少。")
        }
        if !f.isProjected {
            return Insight(icon: "🔮", text: "这个月共支出 ¥\(Money.plain(stats.expense))，日均 ¥\(Money.plain(f.dailyAverage))。")
        }
        let budget = data.settings.totalBudget
        var tail = ""
        if budget > 0 {
            let diff = Money.round2(budget - f.projectedExpense)
            tail = diff >= 0 ? "，按现在节奏预计比预算省 ¥\(Money.plain(diff))" : "，按现在节奏预计会超预算 ¥\(Money.plain(-diff))"
        }
        return Insight(icon: "🔮", text: "照目前日均 ¥\(Money.plain(f.dailyAverage)) 的节奏，预计本月支出 ¥\(Money.plain(f.projectedExpense))\(tail)。")
    }

    /// 年度账单：12 个月收支 + 分类排行 + 最大单笔
    static func yearStats(year: Int, data: LedgerData) -> YearStats {
        let prefix = String(format: "%04d-", year)
        let txs = data.transactions.filter { $0.date.hasPrefix(String(year)) }
        var expense = 0.0, income = 0.0, count = 0, expenseCount = 0
        var byCat: [String: Double] = [:]
        var maxSingle: Tx?
        var monthExp: [String: Double] = [:]
        var monthInc: [String: Double] = [:]
        for t in txs where t.date.hasPrefix(prefix) {
            count += 1
            let ym = String(t.date.prefix(7))
            switch t.type {
            case .expense:
                expense += t.amount; expenseCount += 1
                byCat[t.categoryId ?? "other", default: 0] += t.amount
                monthExp[ym, default: 0] += t.amount
                if maxSingle == nil || t.amount > (maxSingle?.amount ?? 0) { maxSingle = t }
            case .income:
                income += t.amount
                monthInc[ym, default: 0] += t.amount
            case .transfer:
                break
            }
        }
        expense = Money.round2(expense); income = Money.round2(income)
        let slices = slices(for: byCat.mapValues { Money.round2($0) }, categories: data.categories, total: expense)
        var months: [TrendPoint] = []
        for m in 1...12 {
            let ym = String(format: "%04d-%02d", year, m)
            months.append(TrendPoint(ym: ym, expense: Money.round2(monthExp[ym] ?? 0), income: Money.round2(monthInc[ym] ?? 0)))
        }
        let activeMonths = months.filter { $0.expense > 0 || $0.income > 0 }.count
        return YearStats(year: year, expense: expense, income: income, count: count, expenseCount: expenseCount,
                         maxSingle: maxSingle, topCategory: slices.first, slices: slices, monthly: months, monthCount: activeMonths)
    }

    /// 某一年有账单的年份列表（倒序），用于年度账单切换
    static func availableYears(data: LedgerData) -> [Int] {
        var set = Set<Int>()
        for t in data.transactions {
            if let y = Int(t.date.prefix(4)) { set.insert(y) }
        }
        if set.isEmpty { set.insert(Calendar.current.component(.year, from: Date())) }
        return set.sorted(by: >)
    }
}