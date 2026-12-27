import Foundation

// MARK: - v3.8 报告 3.0：商户维度、同比 / 环比、年度亮点、分享长图文案（纯 Foundation）

struct MerchantStat: Identifiable, Equatable, Sendable {
    var id: String { name }
    var name: String
    var total: Double
    var count: Int
    var average: Double
    var share: Double
    var topCategoryName: String
    var lastDateKey: String
}

struct MonthComparisonV3: Equatable, Sendable {
    var ym: String = ""
    var previousYM: String = ""
    var currentExpense: Double = 0
    var previousExpense: Double = 0
    var expenseDelta: Double = 0
    var expensePercent: Double? = nil
    var currentIncome: Double = 0
    var previousIncome: Double = 0
    var incomeDelta: Double = 0
    var incomePercent: Double? = nil
    var currentCount: Int = 0
    var previousCount: Int = 0
    var topCategoryName: String = ""
    var topCategoryDelta: Double = 0
    var isSpendingMore: Bool { expenseDelta > 0 }
}

struct YearOverYearV3: Equatable, Sendable {
    var ym: String = ""
    var lastYearYM: String = ""
    var currentExpense: Double = 0
    var lastYearExpense: Double = 0
    var delta: Double = 0
    var percent: Double? = nil
    var currentIncome: Double = 0
    var lastYearIncome: Double = 0
}

struct AnnualHighlights: Equatable, Sendable {
    var year: Int = 0
    var totalExpense: Double = 0
    var totalIncome: Double = 0
    var savings: Double = 0
    var savingsRate: Double = 0
    var transactionCount: Int = 0
    var topCategoryName: String = ""
    var topCategoryAmount: Double = 0
    var topMerchantName: String = ""
    var topMerchantAmount: Double = 0
    var topMerchantCount: Int = 0
    var busiestMonth: String = ""
    var busiestMonthExpense: Double = 0
    var noSpendDays: Int = 0
    var monthlyAverage: Double = 0
    var categoriesUsed: Int = 0
}

enum ReportV3Engine {

    static func merchantKey(_ note: String) -> String {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let norm = BillRadarEngine.normalize(trimmed)
        return norm.isEmpty ? "未命名商户" : norm
    }

    static func displayMerchant(_ note: String) -> String {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "未命名消费" }
        // 去掉金额 / 订单号尾部：取前 12 个字符
        return String(trimmed.prefix(12))
    }

    /// 商户榜：按归一化后商户聚合支出；ym 为 nil 表示全部时间
    static func merchants(txs: [Tx], data: LedgerData, ym: String? = nil, limit: Int = 10) -> [MerchantStat] {
        let pool = txs.filter { $0.type == .expense && $0.goalId == nil && (ym == nil || $0.ym == ym!) }
        let total = pool.reduce(0) { $0 + $1.amount }
        guard total > 0 else { return [] }
        var groups: [String: [Tx]] = [:]
        for tx in pool { groups[merchantKey(tx.note), default: []].append(tx) }
        var stats: [MerchantStat] = []
        for (key, list) in groups {
            let sum = list.reduce(0) { $0 + $1.amount }
            let last = list.max { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }
            let catCounts = Dictionary(grouping: list, by: { $0.categoryId ?? "" }).mapValues(\.count)
            let topCat = catCounts.max { $0.value < $1.value }?.key ?? ""
            let display = list.max { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }.map { displayMerchant($0.note) } ?? key
            stats.append(MerchantStat(name: display, total: Money.round2(sum), count: list.count,
                                      average: Money.round2(sum / Double(list.count)), share: sum / total,
                                      topCategoryName: data.category(topCat)?.name ?? "未分类",
                                      lastDateKey: last?.date ?? ""))
        }
        return Array(stats.sorted { ($0.total, $0.count) > ($1.total, $1.count) }.prefix(max(1, limit)))
    }

    static func monthComparison(txs: [Tx], data: LedgerData, ym: String) -> MonthComparisonV3 {
        let prev = DateKey.shiftMonth(ym, by: -1)
        let cur = txs.filter { $0.ym == ym }
        let old = txs.filter { $0.ym == prev }
        let curExp = Money.round2(cur.filter { $0.type == .expense && $0.goalId == nil }.reduce(0) { $0 + $1.amount })
        let oldExp = Money.round2(old.filter { $0.type == .expense && $0.goalId == nil }.reduce(0) { $0 + $1.amount })
        let curInc = Money.round2(cur.filter { $0.type == .income && $0.goalId == nil }.reduce(0) { $0 + $1.amount })
        let oldInc = Money.round2(old.filter { $0.type == .income && $0.goalId == nil }.reduce(0) { $0 + $1.amount })
        var out = MonthComparisonV3()
        out.ym = ym; out.previousYM = prev
        out.currentExpense = curExp; out.previousExpense = oldExp
        out.expenseDelta = Money.round2(curExp - oldExp)
        out.expensePercent = oldExp > 0 ? (curExp - oldExp) / oldExp : nil
        out.currentIncome = curInc; out.previousIncome = oldInc
        out.incomeDelta = Money.round2(curInc - oldInc)
        out.incomePercent = oldInc > 0 ? (curInc - oldInc) / oldInc : nil
        out.currentCount = cur.filter { $0.goalId == nil && $0.type != .transfer }.count
        out.previousCount = old.filter { $0.goalId == nil && $0.type != .transfer }.count
        let curTop = topCategory(txs: cur, data: data)
        let oldTop = topCategory(txs: old, data: data)
        out.topCategoryName = curTop.name
        if curTop.name == oldTop.name { out.topCategoryDelta = Money.round2(curTop.amount - oldTop.amount) }
        else { out.topCategoryDelta = curTop.amount }
        return out
    }

    static func topCategory(txs: [Tx], data: LedgerData) -> (name: String, amount: Double) {
        var sums: [String: Double] = [:]
        for tx in txs where tx.type == .expense && tx.goalId == nil {
            sums[tx.categoryId ?? "", default: 0] += tx.amount
        }
        guard let top = sums.max(by: { $0.value < $1.value }), top.value > 0 else { return ("暂无", 0) }
        return (data.category(top.key)?.name ?? "未分类", Money.round2(top.value))
    }

    static func yearOverYear(txs: [Tx], ym: String) -> YearOverYearV3 {
        let ly = "\(DateKey.year(of: ym) - 1)-\(String(format: "%02d", DateKey.month(of: ym)))"
        let cur = txs.filter { $0.ym == ym && $0.goalId == nil }
        let old = txs.filter { $0.ym == ly && $0.goalId == nil }
        let curExp = Money.round2(cur.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount })
        let oldExp = Money.round2(old.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount })
        let curInc = Money.round2(cur.filter { $0.type == .income }.reduce(0) { $0 + $1.amount })
        let oldInc = Money.round2(old.filter { $0.type == .income }.reduce(0) { $0 + $1.amount })
        return YearOverYearV3(ym: ym, lastYearYM: ly, currentExpense: curExp, lastYearExpense: oldExp,
                              delta: Money.round2(curExp - oldExp), percent: oldExp > 0 ? (curExp - oldExp) / oldExp : nil,
                              currentIncome: curInc, lastYearIncome: oldInc)
    }

    static func annualHighlights(txs: [Tx], data: LedgerData, year: Int) -> AnnualHighlights {
        let prefix = "\(year)-"
        let pool = txs.filter { $0.date.hasPrefix(prefix) && $0.goalId == nil }
        let expenses = pool.filter { $0.type == .expense }
        let incomes = pool.filter { $0.type == .income }
        let totalExp = Money.round2(expenses.reduce(0) { $0 + $1.amount })
        let totalInc = Money.round2(incomes.reduce(0) { $0 + $1.amount })
        var h = AnnualHighlights()
        h.year = year; h.totalExpense = totalExp; h.totalIncome = totalInc
        h.savings = Money.round2(totalInc - totalExp)
        h.savingsRate = totalInc > 0 ? (totalInc - totalExp) / totalInc : 0
        h.transactionCount = pool.filter { $0.type != .transfer }.count
        let topCat = topCategory(txs: pool, data: data)
        h.topCategoryName = topCat.name; h.topCategoryAmount = topCat.amount
        if let m = merchants(txs: pool, data: data, ym: nil, limit: 1).first {
            h.topMerchantName = m.name; h.topMerchantAmount = m.total; h.topMerchantCount = m.count
        }
        var byMonth: [String: Double] = [:]
        for tx in expenses { byMonth[tx.ym, default: 0] += tx.amount }
        if let busiest = byMonth.max(by: { $0.value < $1.value }) {
            h.busiestMonth = busiest.key; h.busiestMonthExpense = Money.round2(busiest.value)
        }
        let monthsWithData = Set(pool.map(\.ym)).count
        h.monthlyAverage = monthsWithData > 0 ? Money.round2(totalExp / Double(monthsWithData)) : 0
        // 无消费天数：仅统计从 1 月 1 日到有记录的最后一天（或今天，若同一年）的区间
        let cal = DateKey.calendar
        if let firstDay = pool.map(\.date).min(), let lastDay = pool.map(\.date).max() {
            let days = cal.dateComponents([.day], from: DateKey.date(from: firstDay), to: DateKey.date(from: lastDay)).day ?? 0
            let spendDays = Set(expenses.map(\.date)).count
            h.noSpendDays = max(0, days + 1 - spendDays)
        }
        h.categoriesUsed = Set(pool.compactMap(\.categoryId)).count
        return h
    }

    /// 年度分享长图 / 文案行（供 ShareLink 文本与海报视图共用）
    static func shareLines(year: Int, txs: [Tx], data: LedgerData, lang: String = AppLanguage.zh.rawValue) -> [String] {
        let h = annualHighlights(txs: txs, data: data, year: year)
        let en = lang == AppLanguage.en.rawValue
        var lines: [String] = []
        lines.append(en ? "My \(year) in Ledger" : "我的 \(year) 年 Ledger 账单")
        lines.append(en ? "Spent \(LedgerLocale.formatMoney(h.totalExpense, lang: lang)) · Income \(LedgerLocale.formatMoney(h.totalIncome, lang: lang))" : "总支出 \(LedgerLocale.formatMoney(h.totalExpense, lang: lang)) · 总收入 \(LedgerLocale.formatMoney(h.totalIncome, lang: lang))")
        lines.append(en ? "Saved \(LedgerLocale.formatMoney(h.savings, lang: lang)) · Savings rate \(LedgerLocale.formatPercent(h.savingsRate, lang: lang))" : "结余 \(LedgerLocale.formatMoney(h.savings, lang: lang)) · 储蓄率 \(LedgerLocale.formatPercent(h.savingsRate, lang: lang))")
        lines.append(en ? "Top category: \(h.topCategoryName) \(LedgerLocale.formatMoney(h.topCategoryAmount, lang: lang))" : "花得最多：\(h.topCategoryName) \(LedgerLocale.formatMoney(h.topCategoryAmount, lang: lang))")
        if !h.topMerchantName.isEmpty {
            lines.append(en ? "Top merchant: \(h.topMerchantName) ×\(h.topMerchantCount) · \(LedgerLocale.formatMoney(h.topMerchantAmount, lang: lang))" : "常去商户：\(h.topMerchantName) \(h.topMerchantCount) 次 · \(LedgerLocale.formatMoney(h.topMerchantAmount, lang: lang))")
        }
        if !h.busiestMonth.isEmpty {
            lines.append(en ? "Busiest month: \(LedgerLocale.formatMonth(h.busiestMonth, lang: lang)) · \(LedgerLocale.formatMoney(h.busiestMonthExpense, lang: lang))" : "消费最高月：\(LedgerLocale.formatMonth(h.busiestMonth, lang: lang)) · \(LedgerLocale.formatMoney(h.busiestMonthExpense, lang: lang))")
        }
        if h.noSpendDays > 0 {
            lines.append(en ? "\(h.noSpendDays) no-spend days" : "有 \(h.noSpendDays) 天一分没花，克制力在线")
        }
        return lines
    }

    static func shareText(year: Int, txs: [Tx], data: LedgerData, lang: String = AppLanguage.zh.rawValue) -> String {
        shareLines(year: year, txs: txs, data: data, lang: lang).joined(separator: "\n")
    }
}
