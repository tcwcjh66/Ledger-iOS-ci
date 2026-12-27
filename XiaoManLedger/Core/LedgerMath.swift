import Foundation

// MARK: - 账本引擎（纯函数，无状态，可在 Linux / iOS 单测）

struct MonthStats: Equatable, Sendable {
    var ym: String
    var income: Double = 0
    var expense: Double = 0
    var balance: Double { Money.round2(income - expense) }
    var incomeCount: Int = 0
    var expenseCount: Int = 0
    var count: Int = 0
    var byCategory: [String: Double] = [:]
    var incomeByCategory: [String: Double] = [:]
    var byDay: [String: Double] = [:]
    var maxExpense: Tx?
}

struct CategorySlice: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var icon: String
    var colorHex: String
    var amount: Double
    var ratio: Double     // 0...1
}

struct Insight: Identifiable, Hashable, Sendable {
    var id = UUID()
    var icon: String
    var text: String
}

struct NetWorth: Equatable, Sendable {
    var asset: Double
    var debt: Double
    var net: Double
}

struct GoalsSummary: Equatable, Sendable {
    var saved: Double
    var target: Double
    var doneCount: Int
    var count: Int
    var progress: Double { target > 0 ? min(1, saved / target) : 0 }
}

enum LedgerMath {

    // MARK: 账户 / 资产

    static func accountBalance(_ account: LedgerAccount, in txs: [Tx]) -> Double {
        var b = account.initial
        let id = account.id
        for t in txs {
            switch t.type {
            case .expense:
                if t.accountId == id { b -= t.amount }
            case .income:
                if t.accountId == id { b += t.amount }
            case .transfer:
                if t.accountId == id { b -= t.amount }
                if t.toAccountId == id { b += t.amount }
            }
        }
        return Money.round2(b)
    }

    static func netWorth(accounts: [LedgerAccount], txs: [Tx]) -> NetWorth {
        var asset = 0.0, debt = 0.0
        for a in accounts {
            let b = accountBalance(a, in: txs)
            if b >= 0 { asset += b } else { debt += -b }
        }
        asset = Money.round2(asset); debt = Money.round2(debt)
        return NetWorth(asset: asset, debt: debt, net: Money.round2(asset - debt))
    }

    // MARK: 存钱目标

    /// 已存金额 = 带该 goalId 的转账里流进存钱罐的金额 − 流回资金账户的金额
    static func goalSaved(goalId: String, txs: [Tx]) -> Double {
        var total = 0.0
        for t in txs where t.goalId == goalId && t.type == .transfer {
            if t.toAccountId == Vault.id { total += t.amount }
            else if t.accountId == Vault.id { total -= t.amount }
        }
        return Money.round2(total)
    }

    static func goalsSummary(goals: [Goal], txs: [Tx]) -> GoalsSummary {
        var saved = 0.0, target = 0.0, done = 0
        for g in goals {
            let s = goalSaved(goalId: g.id, txs: txs)
            saved += s; target += g.target
            if s >= g.target { done += 1 }
        }
        return GoalsSummary(saved: Money.round2(saved), target: Money.round2(target), doneCount: done, count: goals.count)
    }

    // MARK: 月度统计

    static func monthStats(_ ym: String, txs: [Tx]) -> MonthStats {
        var st = MonthStats(ym: ym)
        for t in txs where t.ym == ym {
            st.count += 1
            switch t.type {
            case .expense:
                st.expense += t.amount; st.expenseCount += 1
                let key = t.categoryId ?? "other"
                st.byCategory[key, default: 0] += t.amount
                st.byDay[t.date, default: 0] += t.amount
                if st.maxExpense == nil || t.amount > (st.maxExpense?.amount ?? 0) { st.maxExpense = t }
            case .income:
                st.income += t.amount; st.incomeCount += 1
                st.incomeByCategory[t.categoryId ?? "other_in", default: 0] += t.amount
            case .transfer:
                break
            }
        }
        st.income = Money.round2(st.income)
        st.expense = Money.round2(st.expense)
        return st
    }

    static func slices(for amounts: [String: Double], categories: [LedgerCategory], total: Double) -> [CategorySlice] {
        let list: [CategorySlice] = amounts.map { key, value in
            let c = categories.first { $0.id == key }
            return CategorySlice(
                id: key,
                name: c?.name ?? (key == "other_in" ? "其他" : "未分类"),
                icon: c?.icon ?? "✨",
                colorHex: c?.colorHex ?? "#8E8E93",
                amount: Money.round2(value),
                ratio: total > 0 ? value / total : 0
            )
        }
        return list.sorted { $0.amount > $1.amount }
    }

    static func expenseSlices(_ stats: MonthStats, categories: [LedgerCategory]) -> [CategorySlice] {
        slices(for: stats.byCategory, categories: categories, total: stats.expense)
    }

    static func incomeSlices(_ stats: MonthStats, categories: [LedgerCategory]) -> [CategorySlice] {
        slices(for: stats.incomeByCategory, categories: categories, total: stats.income)
    }

    /// 近 N 个月（含当月）支出趋势，按时间正序
    static func monthlyTrend(endYM: String, months: Int = 6, txs: [Tx]) -> [(ym: String, expense: Double, income: Double)] {
        (0..<months).reversed().map { offset in
            let ym = DateKey.shiftMonth(endYM, by: -offset)
            let st = monthStats(ym, txs: txs)
            return (ym, st.expense, st.income)
        }
    }

    // MARK: 连续记账

    static func streak(txs: [Tx], now: Date = Date()) -> Int {
        let days = Set(txs.map(\.date))
        var d = now
        if !days.contains(DateKey.key(from: d)) { d = DateKey.addDays(-1, to: d) }
        var n = 0
        while days.contains(DateKey.key(from: d)) {
            n += 1
            d = DateKey.addDays(-1, to: d)
        }
        return n
    }

    // MARK: 洞察

    static func insights(ym: String, data: LedgerData, now: Date = Date()) -> [Insight] {
        let st = monthStats(ym, txs: data.transactions)
        guard st.count > 0 else {
            return [Insight(icon: "🌱", text: "这个月还没有账单，点「记一笔」或说一句话，记下第一笔吧。")]
        }
        var arr: [Insight] = []
        let curYM = DateKey.currentYM(now: now)

        // 1. 环比
        let prev = monthStats(DateKey.shiftMonth(ym, by: -1), txs: data.transactions)
        if prev.expense > 0 {
            let diff = st.expense - prev.expense
            let pct = abs(diff) / prev.expense * 100
            if pct >= 1 {
                let dir = diff > 0 ? "多" : "少"
                let arrow = diff > 0 ? "↑" : "↓"
                arr.append(Insight(icon: diff > 0 ? "📈" : "📉",
                                   text: "本月支出比上月\(dir)了 \(Money.symbol(abs(diff)))（\(arrow)\(String(format: "%.0f", pct))%）"))
            }
        }

        // 2. 最大分类
        let slices = expenseSlices(st, categories: data.categories)
        if let top = slices.first, st.expense > 0 {
            arr.append(Insight(icon: "🏆",
                               text: "最大开销是\(top.name)，共 \(Money.symbol(top.amount))，占总支出 \(String(format: "%.0f", top.ratio * 100))%"))
        }

        // 3. 预算
        let tb = data.settings.totalBudget
        if tb > 0 {
            let left = tb - st.expense
            let pct = st.expense / tb * 100
            if left >= 0 {
                let dl = ym == curYM ? DateKey.daysLeft(in: ym, now: now) : 0
                var text = "预算已用 \(String(format: "%.0f", min(999, pct)))%，还剩 \(Money.symbol(left))"
                if dl > 0 { text += "，接下来 \(dl) 天日均可用 \(Money.symbol(left / Double(dl)))" }
                arr.append(Insight(icon: "🎯", text: text))
            } else {
                arr.append(Insight(icon: "⚠️", text: "本月已超预算 \(Money.symbol(-left))，后面几天稍微收着点花"))
            }
        }

        // 4. 最大一笔
        if let tx = st.maxExpense {
            let cat = data.categoryName(tx.categoryId)
            let note = tx.note.isEmpty ? "" : "（\(tx.note)）"
            arr.append(Insight(icon: "💥",
                               text: "最大的一笔：\(DateKey.dayLabel(tx.date))「\(cat)」\(Money.symbol(tx.amount))\(note)"))
        }

        // 5. 零消费天数
        let totalDays = ym == curYM ? DateKey.daysElapsed(in: ym, now: now) : (ym < curYM ? DateKey.daysInMonth(ym) : 0)
        let spendDays = st.byDay.count
        if totalDays - spendDays >= 3 {
            arr.append(Insight(icon: "🍃", text: "本月有 \(totalDays - spendDays) 天零消费，省钱小能手"))
        }

        // 6. 结余 & 储蓄率
        if st.income > 0 {
            let rate = st.balance / st.income * 100
            arr.append(Insight(icon: "🐷", text: "本月结余 \(Money.symbol(st.balance))，储蓄率 \(String(format: "%.0f", rate))%"))
        }
        return arr
    }

    static func homeInsight(ym: String, data: LedgerData, now: Date = Date()) -> Insight {
        let st = monthStats(ym, txs: data.transactions)
        let arr = insights(ym: ym, data: data, now: now)
        let slices = expenseSlices(st, categories: data.categories)
        if slices.first != nil, st.expense > 0, arr.count > 1 { return arr[1] }
        return arr.first ?? Insight(icon: "✨", text: "记下每一笔，Ledger 会在这里给你月度洞察。")
    }

    static func budgetRemaining(totalBudget: Double, expense: Double) -> Double {
        totalBudget > 0 ? Money.round2(totalBudget - expense) : 0
    }
}

// MARK: - 周期记账

enum RecurringEngine {
    /// 把已启用规则在 [sinceYM, 当前账期] 内应生成但尚不存在的流水补出来（按 recurringId + 日期去重，幂等）
    static func materialize(rules: [RecurringRule], txs: [Tx], sinceYM: String, todayKey: String, currentYM: String) -> [Tx] {
        guard !rules.isEmpty else { return [] }
        let guardYM = sinceYM.isEmpty ? currentYM : sinceYM
        var added: [Tx] = []
        for r in rules where r.enabled {
            let start = (r.sinceYM.isEmpty || r.sinceYM > guardYM) ? guardYM : r.sinceYM
            var cur = start
            var guardCount = 0
            while cur <= currentYM && guardCount < 240 {
                guardCount += 1
                let day = min(max(1, r.day), DateKey.daysInMonth(cur))
                let date = cur + "-" + String(format: "%02d", day)
                if date <= todayKey {
                    let exists = txs.contains { $0.recurringId == r.id && $0.date == date }
                        || added.contains { $0.recurringId == r.id && $0.date == date }
                    if !exists {
                        added.append(Tx(
                            id: "t_" + UUID().uuidString.prefix(8),
                            type: r.type,
                            amount: Money.round2(r.amount),
                            categoryId: r.categoryId,
                            accountId: r.accountId,
                            toAccountId: nil,
                            date: date,
                            note: r.note,
                            goalId: nil,
                            recurringId: r.id,
                            createdAt: DateKey.dateAt(dayKey: date, hour: 8, minute: 30)
                        ))
                    }
                }
                cur = DateKey.shiftMonth(cur, by: 1)
            }
        }
        return added
    }
}