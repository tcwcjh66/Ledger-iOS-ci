import Foundation

// MARK: - v7.0 12 个月预测与压力测试 2.0

struct ForecastMonthV7: Identifiable, Equatable, Sendable {
    var ym: String
    var income: Double
    var expense: Double
    var net: Double
    var endingBalance: Double
    var event: String
    var id: String { ym }
}

struct StressScenarioV7: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var emoji: String
    var detail: String
    var months: [ForecastMonthV7]
    var minBalance: Double
    var endBalance: Double
    var worstYM: String
    var healthScore: Int
    var verdict: String
    var isBase: Bool
}

struct FIREProgressV7: Equatable, Sendable {
    var fireNumber: Double
    var currentAssets: Double
    var progress: Double
    var monthlySurplus: Double
    var yearsToFi: Double?
    var title: String
    var detail: String
}

struct HealthItemV7: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var detail: String
    var score: Int
    var maxScore: Int
    var emoji: String
}

struct HealthCheckupV7: Equatable, Sendable {
    var score: Int
    var grade: String
    var items: [HealthItemV7]
    var summary: String
}

struct ForecastReportV7: Equatable, Sendable {
    var months: [ForecastMonthV7]
    var scenarios: [StressScenarioV7]
    var health: HealthCheckupV7
    var fire: FIREProgressV7
    var startingBalance: Double
    var summary: String
}

enum ForecastV7 {

    private static func shiftYM(_ ym: String, by months: Int) -> String {
        let parts = ym.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2, let base = DateKey.calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: 1)) else {
            return ym
        }
        let d = DateKey.calendar.date(byAdding: .month, value: months, to: base) ?? base
        let c = DateKey.calendar.dateComponents([.year, .month], from: d)
        return String(format: "%04d-%02d", c.year ?? parts[0], c.month ?? parts[1])
    }

    static func liquidBalance(data: LedgerData) -> Double {
        Money.round2(data.spendableAccounts.reduce(0) { $0 + LedgerMath.accountBalance($1, in: data.transactions) })
    }

    static func forecast(data: LedgerData, startingBalance: Double? = nil, months count: Int = 12,
                         incomeOverride: Double? = nil, extraExpense: Double = 0,
                         extraExpenseMonth: Int = 0, rateChange: Double = 0,
                         debtsRemaining: Double = 0, now: Date = Date()) -> [ForecastMonthV7] {
        let nowYM = DateKey.currentYM(now: now)
        var monthlyExpenses: [String: Double] = [:]
        var monthlyIncomes: [String: Double] = [:]
        for tx in data.transactions {
            let ym = String(tx.date.prefix(7))
            guard ym < nowYM else { continue }
            if tx.type == .expense { monthlyExpenses[ym, default: 0] += tx.amount }
            if tx.type == .income { monthlyIncomes[ym, default: 0] += tx.amount }
        }
        let expMonths = monthlyExpenses.keys.sorted().suffix(3)
        let incMonths = monthlyIncomes.keys.sorted().suffix(3)
        let current = LedgerMath.monthStats(nowYM, txs: data.transactions)
        let histExpense = expMonths.isEmpty ? 0 : expMonths.reduce(0) { $0 + monthlyExpenses[$1, default: 0] } / Double(expMonths.count)
        let histIncome = incMonths.isEmpty ? 0 : incMonths.reduce(0) { $0 + monthlyIncomes[$1, default: 0] } / Double(incMonths.count)
        let recurringExpense = data.recurring.filter { $0.enabled && $0.type == .expense }.reduce(0) { $0 + $1.amount }
        let recurringIncome = data.recurring.filter { $0.enabled && $0.type == .income }.reduce(0) { $0 + $1.amount }
        // LedgerData 不保存独立分期计划（分期由 LedgerStore 管理），纯数据预测按 0 处理
        let installmentMonthly = 0.0
        let baseExpense = max(histExpense, current.expense, recurringExpense) + max(0, installmentMonthly)
        let baseIncomeNoOverride = incomeOverride ?? max(histIncome, current.income, recurringIncome)
        let monthlyRateCost = max(0, debtsRemaining) * max(0, rateChange) / 12.0

        var balance = startingBalance ?? liquidBalance(data: data)
        var result: [ForecastMonthV7] = []
        for i in 1...max(1, count) {
            let ym = shiftYM(nowYM, by: i)
            var income = baseIncomeNoOverride
            var expense = baseExpense
            var event = "常规月份"
            if extraExpense > 0 && (extraExpenseMonth == 0 ? i == 1 : i == extraExpenseMonth) {
                expense += extraExpense
                event = "大额支出 \(Money.symbol(extraExpense))"
            }
            if monthlyRateCost > 0.005 {
                expense += monthlyRateCost
                if event == "常规月份" { event = "利率 +\(String(format: "%.1f", rateChange * 100))%" }
            }
            if incomeOverride != nil && incomeOverride == 0 {
                event = "收入中断"
            }
            expense = Money.round2(expense)
            income = Money.round2(income)
            let net = Money.round2(income - expense)
            balance = Money.round2(balance + net)
            result.append(ForecastMonthV7(ym: ym, income: income, expense: expense, net: net,
                                          endingBalance: balance, event: event))
        }
        return result
    }

    static func scenario(id: String, title: String, emoji: String, detail: String, isBase: Bool = false,
                         months: [ForecastMonthV7]) -> StressScenarioV7 {
        let worst = months.min(by: { $0.endingBalance < $1.endingBalance })
        let minBalance = worst?.endingBalance ?? 0
        let avgExpense = months.isEmpty ? 0 : months.reduce(0) { $0 + $1.expense } / Double(months.count)
        let deficitMonths = months.filter { $0.net < 0 }.count
        var score = 100
        if minBalance < 0 { score -= min(45, Int((-minBalance / max(1, avgExpense) * 18).rounded()) + 12) }
        score -= deficitMonths * 3
        if let first = months.first, first.net >= 0 { score += 4 }
        score = max(15, min(100, score))
        let verdict: String
        if minBalance < 0 {
            verdict = "现金流会在 \(worst?.ym ?? "未来") 转负，最低 \(Money.symbol(minBalance))，需要预留应急金或削减支出。"
        } else if deficitMonths >= 8 {
            verdict = "12 个月里有 \(deficitMonths) 个月收不抵支，建议先做预算削减。"
        } else if deficitMonths > 0 {
            verdict = "偶尔有结余波动，最低余额 \(Money.symbol(minBalance))，整体可控。"
        } else {
            verdict = "每个月都有正向结余，年末预计 \(Money.symbol(months.last?.endingBalance ?? 0))。"
        }
        return StressScenarioV7(id: id, title: title, emoji: emoji, detail: detail, months: months,
                                minBalance: minBalance, endBalance: months.last?.endingBalance ?? 0,
                                worstYM: worst?.ym ?? "", healthScore: score, verdict: verdict, isBase: isBase)
    }

    static func healthCheckup(data: LedgerData, investmentsValue: Double, debtsRemaining: Double,
                              forecast base: [ForecastMonthV7], now: Date = Date()) -> HealthCheckupV7 {
        let nowYM = DateKey.currentYM(now: now)
        let cur = LedgerMath.monthStats(nowYM, txs: data.transactions)
        let avgExpense = base.isEmpty ? cur.expense : base.reduce(0) { $0 + $1.expense } / Double(base.count)
        let liquid = liquidBalance(data: data)
        let emergencyMonths = avgExpense > 0 ? liquid / avgExpense : 0
        let savingsRate = cur.income > 0 ? (cur.income - cur.expense) / cur.income : (base.first.map { $0.income > 0 ? $0.net / $0.income : 0 } ?? 0)

        let savingsScore: Int
        if savingsRate >= 0.3 { savingsScore = 25 } else if savingsRate >= 0.15 { savingsScore = 20 } else if savingsRate > 0 { savingsScore = 14 } else { savingsScore = 5 }
        let emergencyScore: Int
        if emergencyMonths >= 6 { emergencyScore = 25 } else if emergencyMonths >= 3 { emergencyScore = 19 } else if emergencyMonths >= 1 { emergencyScore = 12 } else { emergencyScore = 4 }
        let assets = max(0, liquid + investmentsValue)
        let debtRatio = assets > 0 ? debtsRemaining / assets : (debtsRemaining > 0 ? 2 : 0)
        let debtScore: Int
        if debtsRemaining <= 0.005 { debtScore = 25 } else if debtRatio < 0.2 { debtScore = 20 } else if debtRatio < 0.5 { debtScore = 13 } else { debtScore = 5 }
        let budget = data.settings.totalBudget
        let budgetScore: Int
        if budget <= 0 { budgetScore = 10 }
        else if cur.expense <= budget * 0.8 { budgetScore = 20 } else if cur.expense <= budget { budgetScore = 15 } else { budgetScore = 5 }
        let minBalance = base.map { $0.endingBalance }.min() ?? liquid
        let bufferScore = minBalance >= 0 ? 5 : 0

        let items = [
            HealthItemV7(id: "saving", title: "储蓄率", detail: String(format: "本月储蓄率约 %.0f%%", max(0, savingsRate * 100)), score: savingsScore, maxScore: 25, emoji: "🌱"),
            HealthItemV7(id: "emergency", title: "应急金", detail: String(format: "可覆盖 %.1f 个月支出", emergencyMonths), score: emergencyScore, maxScore: 25, emoji: "🛟"),
            HealthItemV7(id: "debt", title: "负债压力", detail: debtsRemaining > 0 ? "待还 \(Money.symbol(debtsRemaining))" : "当前无借入负债", score: debtScore, maxScore: 25, emoji: "⚖️"),
            HealthItemV7(id: "budget", title: "预算纪律", detail: budget > 0 ? "本月已用 \(Int((cur.expense / budget * 100).rounded()))%" : "尚未设置月预算", score: budgetScore, maxScore: 20, emoji: "🎯"),
            HealthItemV7(id: "buffer", title: "12 月缓冲", detail: "模拟最低余额 \(Money.symbol(minBalance))", score: bufferScore, maxScore: 5, emoji: "🧯")
        ]
        let total = items.reduce(0) { $0 + $1.score }
        let grade: String
        switch total {
        case 85...100: grade = "A"
        case 70..<85: grade = "B"
        case 55..<70: grade = "C"
        default: grade = "D"
        }
        let weak = items.min(by: { $0.score < $1.score })
        let summary = "财务健康分 \(total)（\(grade)）。最值得补强的是「\(weak?.title ?? "预算")」：\(weak?.detail ?? "")。"
        return HealthCheckupV7(score: total, grade: grade, items: items, summary: summary)
    }

    static func fireProgress(data: LedgerData, investmentsValue: Double, annualExpense: Double, monthlySurplus: Double, now: Date = Date()) -> FIREProgressV7 {
        let fireNumber = Money.round2(max(1, annualExpense) * 25)
        let assets = Money.round2(max(0, liquidBalance(data: data)) + investmentsValue)
        let progress = fireNumber > 0 ? min(1, max(0, assets / fireNumber)) : 0
        var years: Double?
        if assets >= fireNumber {
            years = 0
        } else if monthlySurplus > 0 {
            var value = assets
            var months = 0
            while value < fireNumber && months < 720 {
                value = value * (1 + 0.05 / 12.0) + monthlySurplus
                months += 1
            }
            years = value >= fireNumber ? Double(months) / 12.0 : nil
        }
        let detail: String
        if let y = years {
            detail = y <= 0 ? "已经达到基础 FIRE 目标 🎉" : String(format: "按每月结余 %@、年化 5%% 估算，约 %.1f 年后达标", Money.symbol(monthlySurplus), y)
        } else {
            detail = "当前每月没有正向结余，先让结余转正再谈 FIRE"
        }
        return FIREProgressV7(fireNumber: fireNumber, currentAssets: assets, progress: progress,
                              monthlySurplus: monthlySurplus, yearsToFi: years,
                              title: String(format: "FIRE 进度 %.1f%%", progress * 100), detail: detail)
    }

    static func makeReport(data: LedgerData, investmentsValue: Double = 0, debtsRemaining: Double = 0, now: Date = Date()) -> ForecastReportV7 {
        let base = forecast(data: data, debtsRemaining: debtsRemaining, now: now)
        let noIncome = forecast(data: data, incomeOverride: 0, debtsRemaining: debtsRemaining, now: now)
        let bigExpense = forecast(data: data, extraExpense: 8000, extraExpenseMonth: 3, debtsRemaining: debtsRemaining, now: now)
        let rate = forecast(data: data, rateChange: 0.02, debtsRemaining: debtsRemaining, now: now)
        let scenarios = [
            scenario(id: "base", title: "基准预测", emoji: "🧭", detail: "按最近 3 个月平均收支滚动推算", isBase: true, months: base),
            scenario(id: "jobless", title: "收入中断 12 个月", emoji: "🚨", detail: "假设未来 12 个月没有新增收入，只靠现有余额支付支出", months: noIncome),
            scenario(id: "big", title: "第 3 个月大额支出 8000", emoji: "🧾", detail: "模拟换电脑 / 医疗 / 旅行等一次性大额支出", months: bigExpense),
            scenario(id: "rate", title: "负债利率 +2%", emoji: "📈", detail: "模拟借入负债成本上升后的月度利息压力", months: rate)
        ]
        let annualExpense = base.reduce(0) { $0 + $1.expense }
        let surplus = base.isEmpty ? 0 : base.reduce(0) { $0 + $1.net } / Double(base.count)
        let health = healthCheckup(data: data, investmentsValue: investmentsValue, debtsRemaining: debtsRemaining, forecast: base, now: now)
        let fire = fireProgress(data: data, investmentsValue: investmentsValue, annualExpense: annualExpense, monthlySurplus: surplus, now: now)
        let minBal = base.map { $0.endingBalance }.min() ?? 0
        let summary = "未来 12 个月预计收入 \(Money.symbol(base.reduce(0) { $0 + $1.income }))，支出 \(Money.symbol(annualExpense))，年末余额 \(Money.symbol(base.last?.endingBalance ?? 0))，最低点 \(Money.symbol(minBal))。"
        return ForecastReportV7(months: base, scenarios: scenarios, health: health, fire: fire,
                                startingBalance: liquidBalance(data: data), summary: summary)
    }
}