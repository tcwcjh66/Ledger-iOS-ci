import Foundation

// MARK: - v3.8 性能 2.0：一次构建、多次查询的账本索引（10 万笔流水场景）
// 适用于反复按账期 / 分类读取统计的页面；构建 O(n)，之后单月统计 O(1)（返回预先聚合结果）。

struct LedgerIndex: Sendable {
    private var monthTx: [String: [Tx]] = [:]
    private var monthStatsCache: [String: MonthStats] = [:]
    private var categoryMonthTotals: [String: [String: Double]] = [:]
    private var noteTokens: [String: [String]] = [:]
    private(set) var totalCount: Int = 0
    private(set) var buildNanos: UInt64 = 0

    init(txs: [Tx]) {
        let start = DispatchTime.now().uptimeNanoseconds
        var grouped: [String: [Tx]] = [:]
        grouped.reserveCapacity(64)
        for tx in txs {
            grouped[tx.ym, default: []].append(tx)
        }
        var stats: [String: MonthStats] = [:]
        var catTotals: [String: [String: Double]] = [:]
        for (ym, list) in grouped {
            var m = MonthStats(ym: ym)
            var byCat: [String: Double] = [:]
            var incCat: [String: Double] = [:]
            var byDay: [String: Double] = [:]
            var maxTx: Tx? = nil
            for t in list where t.goalId == nil {
                switch t.type {
                case .expense:
                    m.expense += t.amount; m.expenseCount += 1
                    byCat[t.categoryId ?? "", default: 0] += t.amount
                    byDay[t.date, default: 0] += t.amount
                    if maxTx == nil || t.amount > (maxTx?.amount ?? 0) { maxTx = t }
                case .income:
                    m.income += t.amount; m.incomeCount += 1
                    incCat[t.categoryId ?? "", default: 0] += t.amount
                case .transfer:
                    break
                }
            }
            m.expense = Money.round2(m.expense); m.income = Money.round2(m.income)
            m.byCategory = byCat; m.incomeByCategory = incCat; m.byDay = byDay; m.maxExpense = maxTx
            m.count = m.expenseCount + m.incomeCount
            stats[ym] = m
            catTotals[ym] = byCat
        }
        self.monthTx = grouped
        self.monthStatsCache = stats
        self.categoryMonthTotals = catTotals
        self.totalCount = txs.count
        self.buildNanos = DispatchTime.now().uptimeNanoseconds - start
    }

    var buildMilliseconds: Double { Double(buildNanos) / 1_000_000 }

    var monthKeys: [String] { monthStatsCache.keys.sorted() }

    func monthStats(ym: String) -> MonthStats {
        monthStatsCache[ym] ?? MonthStats(ym: ym)
    }

    func transactions(ym: String) -> [Tx] {
        monthTx[ym] ?? []
    }

    func categorySplit(ym: String) -> [(categoryId: String, amount: Double)] {
        (categoryMonthTotals[ym] ?? [:]).map { (categoryId: $0.key, amount: Money.round2($0.value)) }.sorted { $0.amount > $1.amount }
    }

    /// 按关键词在已构建索引中筛选（遍历原始月份分桶，避免每次重新分组）
    func search(keyword: String) -> [Tx] {
        let kw = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !kw.isEmpty else { return [] }
        var out: [Tx] = []
        for key in monthKeys {
            for tx in transactions(ym: key) where tx.note.localizedCaseInsensitiveContains(kw) {
                out.append(tx)
            }
        }
        return out.sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
    }

    /// 全局 expenseSlices：直接使用月统计与分类定义
    func expenseSlices(ym: String, categories: [LedgerCategory]) -> [CategorySlice] {
        let stats = monthStats(ym: ym)
        let total = max(0.0001, stats.expense)
        return stats.byCategory.compactMap { id, amount -> CategorySlice? in
            guard amount > 0, let c = categories.first(where: { $0.id == id }) else { return nil }
            return CategorySlice(id: id, name: c.name, icon: c.icon, colorHex: c.colorHex, amount: Money.round2(amount), ratio: amount / total)
        }.sorted { $0.amount > $1.amount }
    }
}
