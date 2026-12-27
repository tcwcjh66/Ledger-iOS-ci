import Foundation

// MARK: - v3.8 预算 4.0：月末预测 / 超支风险 / 今日可花 / 储蓄与债务联动（纯 Foundation）

enum OverspendRisk: String, CaseIterable, Sendable {
    case low, medium, high, over

    var titleZH: String {
        switch self { case .low: return "很稳"; case .medium: return "留意"; case .high: return "偏高"; case .over: return "已超支" }
    }
    var titleEN: String {
        switch self { case .low: return "On Track"; case .medium: return "Watch"; case .high: return "High Risk"; case .over: return "Over Budget" }
    }
    var emoji: String {
        switch self { case .low: return "🟢"; case .medium: return "🟡"; case .high: return "🟠"; case .over: return "🔴" }
    }
    func title(_ lang: String) -> String { lang == AppLanguage.en.rawValue ? titleEN : titleZH }
    var sortOrder: Int { switch self { case .low: return 0; case .medium: return 1; case .high: return 2; case .over: return 3 } }
}

struct BudgetForecast: Equatable, Sendable {
    var ym: String = ""
    var daysInMonth: Int = 30
    var dayOfMonth: Int = 1
    var daysLeft: Int = 1
    var monthBudget: Double = 0
    var spent: Double = 0
    var remaining: Double = 0
    var dailyAverage: Double = 0
    var projectedSpend: Double = 0
    var projectedRemaining: Double = 0
    var safeDaily: Double = 0
    var risk: OverspendRisk = .low
    var elapsedRatio: Double = 0
    var spentRatio: Double = 0
    var upcomingFixed: Double = 0
    /// 预算为 0 时只展示已花，不做风险判断
    var hasBudget: Bool { monthBudget > 0 }
}

struct CategoryForecast: Identifiable, Equatable, Sendable {
    var id: String { categoryId }
    var categoryId: String
    var name: String
    var icon: String
    var budget: Double
    var spent: Double
    var projected: Double
    var risk: OverspendRisk
    var remaining: Double { Money.round2(budget - spent) }
}

struct SavingsPace: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var icon: String
    var target: Double
    var saved: Double
    var remaining: Double
    var daysLeft: Int?
    var requiredPerDay: Double?
    var requiredPerMonth: Double?
    var onTrack: Bool
    var progress: Double
}

struct BudgetV4Report: Equatable, Sendable {
    var forecast: BudgetForecast = BudgetForecast()
    var categories: [CategoryForecast] = []
    var savings: [SavingsPace] = []
    var debtMonthlyCommitment: Double = 0
    var debtRemaining: Double = 0
    var tips: [String] = []
}

enum BudgetForecastEngine {

    static func forecast(ym: String, data: LedgerData, budgetPlan: BudgetPlan? = nil, now: Date = Date()) -> BudgetForecast {
        let dim = DateKey.daysInMonth(ym)
        let todayKey = DateKey.todayKey(now: now)
        let currentYM = DateKey.currentYM(now: now)
        let dom: Int
        if ym == currentYM { dom = max(1, min(dim, DateKey.dayOfMonth(todayKey))) }
        else if ym < currentYM { dom = dim }
        else { dom = 0 }

        let txs = data.transactions.filter { $0.ym == ym && $0.type == .expense && $0.goalId == nil }
        let spent = Money.round2(txs.reduce(0) { $0 + $1.amount })
        let budget: Double
        if let plan = budgetPlan, plan.year == DateKey.year(of: ym) {
            if plan.commonMonthly > 0 { budget = Money.round2(plan.commonMonthly) }
            else if data.settings.totalBudget > 0 { budget = Money.round2(data.settings.totalBudget) }
            else if plan.annualTotal > 0 { budget = Money.round2(plan.annualTotal / 12) }
            else { budget = 0 }
        } else {
            budget = Money.round2(max(0, data.settings.totalBudget))
        }

        var f = BudgetForecast()
        f.ym = ym; f.daysInMonth = dim; f.dayOfMonth = dom; f.monthBudget = budget; f.spent = spent
        f.remaining = Money.round2(budget - spent)
        if dom <= 0 {
            f.daysLeft = dim; f.dailyAverage = 0; f.projectedSpend = 0; f.projectedRemaining = budget; f.safeDaily = budget > 0 ? Money.round2(budget / Double(dim)) : 0
            f.risk = .low
            return f
        }
        let left = max(0, dim - dom + 1)
        f.daysLeft = left
        f.elapsedRatio = min(1, Double(dom) / Double(dim))
        f.spentRatio = budget > 0 ? spent / budget : 0
        f.dailyAverage = Money.round2(spent / Double(dom))
        f.projectedSpend = ym < currentYM ? spent : Money.round2(f.dailyAverage * Double(dim))
        f.projectedRemaining = Money.round2(budget - f.projectedSpend)

        // 未来固定周期支出（仅当月剩余日子的启用周期规则）
        if ym == currentYM {
            var fixed = 0.0
            for r in data.recurring where r.enabled && r.type == .expense {
                let day = min(max(r.day, 1), dim)
                if day >= dom { fixed += r.amount }
            }
            f.upcomingFixed = Money.round2(fixed)
        }
        let projectedWithFixed = f.projectedSpend + f.upcomingFixed
        f.projectedSpend = projectedWithFixed
        f.projectedRemaining = Money.round2(budget - projectedWithFixed)
        f.safeDaily = budget > 0 ? Money.round2(max(0, f.remaining - f.upcomingFixed) / Double(max(1, left))) : 0

        if budget <= 0 { f.risk = .low }
        else if spent > budget { f.risk = .over }
        else if projectedWithFixed > budget * 1.08 { f.risk = .high }
        else if projectedWithFixed > budget { f.risk = .medium }
        else { f.risk = .low }
        return f
    }

    static func categoryForecasts(ym: String, data: LedgerData, budgetPlan: BudgetPlan? = nil, now: Date = Date()) -> [CategoryForecast] {
        let dim = DateKey.daysInMonth(ym)
        let currentYM = DateKey.currentYM(now: now)
        let dom: Int = ym == currentYM ? max(1, DateKey.dayOfMonth(DateKey.todayKey(now: now))) : (ym < currentYM ? dim : 0)
        let txs = data.transactions.filter { $0.ym == ym && $0.type == .expense && $0.goalId == nil }
        var out: [CategoryForecast] = []
        for c in data.categories where c.type == .expense {
            let catBudget = budgetPlan?.categoryAnnual[c.id].map { Money.round2($0 / 12) } ?? c.budget
            let spent = Money.round2(txs.filter { $0.categoryId == c.id }.reduce(0) { $0 + $1.amount })
            guard catBudget > 0 || spent > 0 else { continue }
            let projected = dom > 0 ? (ym < currentYM ? spent : Money.round2(spent / Double(dom) * Double(dim))) : 0
            let risk: OverspendRisk
            if catBudget <= 0 { risk = .low }
            else if spent > catBudget { risk = .over }
            else if projected > catBudget * 1.08 { risk = .high }
            else if projected > catBudget { risk = .medium }
            else { risk = .low }
            out.append(CategoryForecast(categoryId: c.id, name: c.name, icon: c.icon, budget: catBudget, spent: spent, projected: projected, risk: risk))
        }
        return out.sorted { ($0.risk.sortOrder, $0.spent) > ($1.risk.sortOrder, $1.spent) }
    }

    static func savingsPaces(goals: [Goal], data: LedgerData, now: Date = Date()) -> [SavingsPace] {
        goals.map { g in
            let saved = Money.round2(LedgerMath.goalSaved(goalId: g.id, txs: data.transactions))
            let remaining = Money.round2(max(0, g.target - saved))
            var daysLeft: Int? = nil
            var perDay: Double? = nil
            var perMonth: Double? = nil
            if let dl = g.deadline, DateKey.isValidKey(dl) {
                let days = DateKey.calendar.dateComponents([.day], from: DateKey.date(from: DateKey.todayKey(now: now)), to: DateKey.date(from: dl)).day ?? 0
                let d = max(0, days)
                daysLeft = d
                if d > 0 { perDay = Money.round2(remaining / Double(d)); perMonth = Money.round2(remaining / Double(d) * 30) }
            }
            let onTrack = remaining <= 0.005 || (daysLeft.map { $0 > 0 } ?? true)
            return SavingsPace(id: g.id, name: g.name, icon: g.icon, target: g.target, saved: saved, remaining: remaining,
                               daysLeft: daysLeft, requiredPerDay: perDay, requiredPerMonth: perMonth, onTrack: onTrack,
                               progress: g.target > 0 ? min(1, max(0, saved / g.target)) : 0)
        }.sorted { $0.progress < $1.progress }
    }

    static func report(ym: String, data: LedgerData, debts: [Debt], debtMeta: [String: DebtMeta], budgetPlan: BudgetPlan? = nil, now: Date = Date()) -> BudgetV4Report {
        var out = BudgetV4Report()
        out.forecast = forecast(ym: ym, data: data, budgetPlan: budgetPlan, now: now)
        out.categories = categoryForecasts(ym: ym, data: data, budgetPlan: budgetPlan, now: now)
        out.savings = savingsPaces(goals: data.goals, data: data, now: now)
        let borrow = debts.filter { $0.direction == .borrow && !$0.settled }
        out.debtRemaining = Money.round2(borrow.reduce(0) { $0 + $1.remaining })
        out.debtMonthlyCommitment = Money.round2(borrow.reduce(0) { sum, d in
            let meta = debtMeta[d.id]
            let minPay = meta?.minimumPayment ?? 0
            return sum + (minPay > 0 ? minPay : min(d.remaining, max(20, d.remaining / 12)))
        })
        var tips: [String] = []
        let f = out.forecast
        if f.hasBudget {
            switch f.risk {
            case .over:
                tips.append("本月已超支 \(Money.symbol(max(0, f.spent - f.monthBudget)))，接下来尽量只花必要开支。")
            case .high:
                let overAmount = Money.symbol(max(0, f.projectedSpend - f.monthBudget))
                tips.append("按现在节奏月底预计花 \(Money.symbol(f.projectedSpend))，超预算 \(overAmount)，建议每天控制在 \(Money.symbol(f.safeDaily)) 内。")
            case .medium:
                tips.append("预测会略超预算，今天起每天控制在 \(Money.symbol(f.safeDaily)) 以内就能力挽狂澜。")
            case .low:
                tips.append("照当前节奏月底预计还剩 \(Money.symbol(max(0, f.projectedRemaining)))，保持住！")
            }
        } else {
            tips.append("还没设置本月预算，设置后可以预测月末并提醒超支。")
        }
        if let top = out.categories.first(where: { $0.risk != .low }) {
            tips.append("「\(top.name)」预计 \(Money.symbol(top.projected))，有超支风险（预算 \(Money.symbol(top.budget))）。")
        }
        if out.debtMonthlyCommitment > 0 {
            tips.append("每月固定还款约 \(Money.symbol(out.debtMonthlyCommitment))，占本月预算 \(f.monthBudget > 0 ? LedgerLocale.formatPercent(out.debtMonthlyCommitment / f.monthBudget, lang: AppLanguage.zh.rawValue, decimals: 0) : "—")。")
        }
        if let tight = out.savings.first(where: { ($0.requiredPerMonth ?? 0) > 0 && $0.remaining > 0 }) {
            tips.append("存钱目标「\(tight.name)」还差 \(Money.symbol(tight.remaining))，按时达成需每月存 \(Money.symbol(tight.requiredPerMonth ?? 0))。")
        }
        out.tips = tips
        return out
    }
}
