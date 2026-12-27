import Foundation

// MARK: - v3.6 预算 3.0：年度 / 季度 / 家庭共同月预算 + 分类年度上限（纯 Foundation）

struct BudgetPlan: Codable, Equatable, Sendable {
    var year: Int
    var annualTotal: Double = 0
    /// key = "2026-Q1" ... "2026-Q4"
    var quarterly: [String: Double] = [:]
    /// key = categoryId
    var categoryAnnual: [String: Double] = [:]
    /// 家庭共同月预算（0 表示沿用月度总预算）
    var commonMonthly: Double = 0
    var updatedAt: Date = Date()

    init(year: Int = 2026, annualTotal: Double = 0, quarterly: [String: Double] = [:],
         categoryAnnual: [String: Double] = [:], commonMonthly: Double = 0, updatedAt: Date = Date()) {
        self.year = year
        self.annualTotal = annualTotal
        self.quarterly = quarterly
        self.categoryAnnual = categoryAnnual
        self.commonMonthly = commonMonthly
        self.updatedAt = updatedAt
    }
}

struct BudgetPeriodProgress: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var periodLabel: String
    var budget: Double
    var spent: Double
    var remaining: Double
    var ratio: Double
    var projected: Double
    var isOver: Bool { spent > budget && budget > 0 }
}

struct BudgetCategoryProgress: Identifiable, Equatable, Sendable {
    var id: String { categoryId }
    var categoryId: String
    var name: String
    var icon: String
    var budget: Double
    var spent: Double
    var remaining: Double { Money.round2(budget - spent) }
    var ratio: Double { budget > 0 ? spent / budget : 0 }
    var isOver: Bool { budget > 0 && spent > budget }
}

enum BudgetPlanEngine {

    static func defaultPlan(year: Int, data: LedgerData) -> BudgetPlan {
        var p = BudgetPlan(year: year)
        p.annualTotal = Money.round2(max(0, data.settings.totalBudget) * 12)
        return p
    }

    static func normalize(_ plan: BudgetPlan) -> BudgetPlan {
        var p = plan
        p.annualTotal = Money.round2(max(0, p.annualTotal))
        p.commonMonthly = Money.round2(max(0, p.commonMonthly))
        p.quarterly = p.quarterly.reduce(into: [String: Double]()) { acc, pair in
            let key = pair.key.uppercased()
            if key.contains("-Q") { acc[key] = Money.round2(max(0, pair.value)) }
        }
        p.categoryAnnual = p.categoryAnnual.reduce(into: [String: Double]()) { acc, pair in
            if pair.value > 0 { acc[pair.key] = Money.round2(pair.value) }
        }
        return p
    }

    static func quarterKey(ym: String) -> String {
        let y = DateKey.year(of: ym)
        let q = max(1, min(4, (DateKey.month(of: ym) + 2) / 3))
        return "\(y)-Q\(q)"
    }

    static func quarterMonths(_ key: String) -> [String] {
        let parts = key.uppercased().split(separator: "-Q")
        guard parts.count == 2, let y = Int(parts[0]), let q = Int(parts[1]), (1...4).contains(q) else { return [] }
        let start = (q - 1) * 3 + 1
        return (0..<3).map { String(format: "%04d-%02d", y, start + $0) }
    }

    private static func spend(txs: [Tx], filter: (Tx) -> Bool) -> (sum: Double, count: Int) {
        var sum = 0.0, count = 0
        for t in txs where t.type == .expense && filter(t) {
            sum += t.amount; count += 1
        }
        return (Money.round2(sum), count)
    }

    static func yearProgress(plan: BudgetPlan, data: LedgerData, now: Date = Date()) -> BudgetPeriodProgress {
        let year = plan.year
        let spent = spend(txs: data.transactions) { $0.ym.hasPrefix(String(year)) }.sum
        let budget = plan.annualTotal
        let currentYear = DateKey.year(of: DateKey.currentYM(now: now))
        let cal = DateKey.calendar
        let start = cal.date(from: DateComponents(year: year, month: 1, day: 1)) ?? now
        let end = cal.date(from: DateComponents(year: year + 1, month: 1, day: 1)) ?? now
        let totalDays = max(1, cal.dateComponents([.day], from: start, to: end).day ?? 365)
        let elapsed = year == currentYear ? max(1, min(totalDays, cal.dateComponents([.day], from: start, to: now).day ?? 1)) : (year < currentYear ? totalDays : 1)
        let projected = year <= currentYear ? Money.round2(spent * Double(totalDays) / Double(elapsed)) : spent
        return BudgetPeriodProgress(id: "year-\(year)", title: "\(year) 年度预算", periodLabel: "\(year) 年", budget: budget,
                                    spent: spent, remaining: Money.round2(budget - spent), ratio: budget > 0 ? spent / budget : 0,
                                    projected: projected)
    }

    static func quarterProgress(plan: BudgetPlan, data: LedgerData, now: Date = Date()) -> BudgetPeriodProgress {
        let qKey = quarterKey(ym: DateKey.currentYM(now: now))
        let months = quarterMonths(qKey)
        let spent = spend(txs: data.transactions) { months.contains($0.ym) }.sum
        let budget = plan.quarterly[qKey] ?? (plan.annualTotal > 0 ? Money.round2(plan.annualTotal / 4) : 0)
        let cal = DateKey.calendar
        let q = Int(qKey.suffix(1)) ?? 1
        let startMonth = (q - 1) * 3 + 1
        let start = cal.date(from: DateComponents(year: plan.year, month: startMonth, day: 1)) ?? now
        let end = cal.date(byAdding: .month, value: 3, to: start) ?? now
        let totalDays = max(1, cal.dateComponents([.day], from: start, to: end).day ?? 90)
        let elapsed = min(totalDays, max(1, cal.dateComponents([.day], from: start, to: now).day ?? 1))
        let projected = now >= start && now <= end ? Money.round2(spent * Double(totalDays) / Double(elapsed)) : spent
        return BudgetPeriodProgress(id: "quarter-\(qKey)", title: "本季度预算", periodLabel: qKey, budget: budget,
                                    spent: spent, remaining: Money.round2(budget - spent), ratio: budget > 0 ? spent / budget : 0,
                                    projected: projected)
    }

    /// 月预算：优先家庭共同月预算，否则沿用「月度总预算」
    static func monthProgress(plan: BudgetPlan, data: LedgerData, now: Date = Date()) -> BudgetPeriodProgress {
        let ym = DateKey.currentYM(now: now)
        let spent = spend(txs: data.transactions) { $0.ym == ym }.sum
        let budget = plan.commonMonthly > 0 ? plan.commonMonthly : data.settings.totalBudget
        let days = DateKey.daysInMonth(ym)
        let elapsed = max(1, DateKey.daysElapsed(in: ym, now: now))
        let isCurrent = ym == DateKey.currentYM(now: now)
        let projected = isCurrent && elapsed < days ? Money.round2(spent * Double(days) / Double(elapsed)) : spent
        return BudgetPeriodProgress(id: "month-\(ym)", title: plan.commonMonthly > 0 ? "家庭共同月预算" : "本月总预算",
                                    periodLabel: DateKey.monthTitle(ym), budget: Money.round2(budget), spent: spent,
                                    remaining: Money.round2(budget - spent), ratio: budget > 0 ? spent / budget : 0, projected: projected)
    }

    static func categoryProgress(plan: BudgetPlan, data: LedgerData, now: Date = Date()) -> [BudgetCategoryProgress] {
        let yearPrefix = String(plan.year)
        var spentByCat: [String: Double] = [:]
        for t in data.transactions where t.type == .expense && t.ym.hasPrefix(yearPrefix) {
            spentByCat[t.categoryId ?? "other", default: 0] += t.amount
        }
        var out: [BudgetCategoryProgress] = []
        for (cid, budget) in plan.categoryAnnual where budget > 0 {
            let cat = data.category(cid)
            out.append(BudgetCategoryProgress(categoryId: cid, name: cat?.name ?? "未分类", icon: cat?.icon ?? "✨",
                                              budget: budget, spent: Money.round2(spentByCat[cid] ?? 0)))
        }
        return out.sorted { $0.ratio > $1.ratio }
    }

    /// 按过去最多 12 个月的实际支出推荐年度预算（向上取整到 100 元）
    static func suggestedAnnual(data: LedgerData, now: Date = Date()) -> Double {
        let endYM = DateKey.currentYM(now: now)
        var sum = 0.0, months = 0
        for offset in 1...12 {
            let m = DateKey.shiftMonth(endYM, by: -offset)
            let st = LedgerMath.monthStats(m, txs: data.transactions)
            if st.expense > 0 { sum += st.expense; months += 1 }
        }
        guard months > 0 else { return 0 }
        let annual = sum / Double(months) * 12
        return ceil(annual / 100.0) * 100.0
    }

    /// 按已过时间计算年度剩余可用 / 日均可用
    static func yearlyDailyAllowance(plan: BudgetPlan, data: LedgerData, now: Date = Date()) -> Double {
        let p = yearProgress(plan: plan, data: data, now: now)
        guard p.budget > 0, p.remaining > 0 else { return 0 }
        let cal = DateKey.calendar
        let start = cal.date(from: DateComponents(year: plan.year, month: 12, day: 31)) ?? now
        let end = cal.date(from: DateComponents(year: plan.year + 1, month: 1, day: 1)) ?? now
        let daysLeft = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: end).day ?? 1
        _ = start
        return Money.round2(p.remaining / Double(max(1, daysLeft)))
    }
}

enum BudgetPlanFileCodec {
    static func encode(_ plan: BudgetPlan) -> Data {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? enc.encode(plan)) ?? Data()
    }

    static func decode(_ raw: Data) -> BudgetPlan? {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(BudgetPlan.self, from: raw)
    }
}
