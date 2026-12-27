import Foundation

// MARK: - 年度可视化大片 2.0（纯计算，可单测；视图层负责海报与动画）

struct AnnualDayHighlight: Codable, Equatable, Sendable {
    var dayKey: String
    var amount: Double
}

struct AnnualCategoryFlow: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var icon: String
    var colorHex: String
    var amount: Double
    var share: Double
}

struct AnnualMerchantItem: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var count: Int
    var amount: Double
}

struct AnnualStoryBadge: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var icon: String
    var title: String
    var detail: String
}

struct AnnualStoryV4: Codable, Equatable, Sendable {
    var year: Int
    var totalExpense: Double
    var totalIncome: Double
    var netSaved: Double
    var txCount: Int
    var activeDays: Int
    var noSpendDays: Int
    var averagePerSpendDay: Double
    var topCategory: AnnualCategoryFlow?
    var categories: [AnnualCategoryFlow]
    var monthlyExpense: [Double]
    var monthlyIncome: [Double]
    var merchants: [AnnualMerchantItem]
    var longestStreak: Int
    var mostExpensiveDay: AnnualDayHighlight?
    var quietestMonth: Int?
    var peakMonth: Int?
    var badges: [AnnualStoryBadge]
    var netWorthStart: Double?
    var netWorthEnd: Double?
    var generatedAt: Date
}

enum AnnualStoryEngine {
    static func make(data: LedgerData, year: Int? = nil, netWorthPoints: [NetWorthPoint] = [], now: Date = Date()) -> AnnualStoryV4 {
        let y = year ?? (Int(DateKey.todayKey(now: now).prefix(4)) ?? 2026)
        let prefix = "\(y)-"
        let allYear = data.transactions.filter { $0.date.hasPrefix(prefix) }
        let expenses = allYear.filter { $0.type == .expense }
        let incomes = allYear.filter { $0.type == .income }
        let totalExpense = Money.round2(expenses.reduce(0) { $0 + $1.amount })
        let totalIncome = Money.round2(incomes.reduce(0) { $0 + $1.amount })

        let catMap = Dictionary(uniqueKeysWithValues: data.categories.map { ($0.id, $0) })
        var catTotals: [String: Double] = [:]
        for tx in expenses { catTotals[tx.categoryId ?? "other", default: 0] += tx.amount }

        var flows: [AnnualCategoryFlow] = []
        for (id, amount) in catTotals {
            let cat = catMap[id]
            let name = cat?.name ?? (id == "other" ? "其他" : "未分类")
            flows.append(AnnualCategoryFlow(
                id: id, name: name, icon: cat?.icon ?? "🧾", colorHex: cat?.colorHex ?? "#8E8E93",
                amount: Money.round2(amount), share: totalExpense > 0 ? amount / totalExpense : 0
            ))
        }
        flows.sort { $0.amount > $1.amount }
        let topCategory = flows.first
        // 超过 5 类时把尾巴合并成“其他”
        var displayFlows: [AnnualCategoryFlow] = []
        if flows.count > 6 {
            displayFlows = Array(flows.prefix(5))
            let restAmount = flows.dropFirst(5).reduce(0) { $0 + $1.amount }
            displayFlows.append(AnnualCategoryFlow(
                id: "other-rest", name: "其他 \(flows.count - 5) 类", icon: "📦", colorHex: "#A0AEC0",
                amount: Money.round2(restAmount), share: totalExpense > 0 ? restAmount / totalExpense : 0
            ))
        } else {
            displayFlows = flows
        }

        var monthlyExpense = [Double](repeating: 0, count: 12)
        var monthlyIncome = [Double](repeating: 0, count: 12)
        for tx in allYear {
            guard let m = Int(tx.date.dropFirst(5).prefix(2)), (1...12).contains(m) else { continue }
            if tx.type == .expense { monthlyExpense[m - 1] += tx.amount }
            else if tx.type == .income { monthlyIncome[m - 1] += tx.amount }
        }
        monthlyExpense = monthlyExpense.map { Money.round2($0) }
        monthlyIncome = monthlyIncome.map { Money.round2($0) }

        // 每日支出
        var dayTotals: [String: Double] = [:]
        for tx in expenses { dayTotals[tx.date, default: 0] += tx.amount }
        let activeDays = dayTotals.count
        let isLeap = (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
        let daysInYear = isLeap ? 366 : 365
        let noSpendDays = max(0, daysInYear - activeDays)
        let averagePerSpendDay = activeDays > 0 ? Money.round2(totalExpense / Double(activeDays)) : 0
        let mostExpensiveDay = dayTotals.max { $0.value < $1.value }.map {
            AnnualDayHighlight(dayKey: $0.key, amount: Money.round2($0.value))
        }

        // 最长连续记账
        let sortedDays = dayTotals.keys.sorted()
        var longest = 0
        var run = 0
        var prevDate: Date?
        for d in sortedDays {
            let date = DateKey.date(from: d)
            if let p = prevDate,
               let delta = DateKey.calendar.dateComponents([.day], from: p, to: date).day,
               delta == 1 {
                run += 1
            } else {
                run = 1
            }
            longest = max(longest, run)
            prevDate = date
        }

        // 商户 Top（按备注）
        var merchantTotals: [String: (count: Int, amount: Double)] = [:]
        for tx in expenses {
            let n = tx.note.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !n.isEmpty else { continue }
            var cur = merchantTotals[n] ?? (0, 0)
            cur.count += 1
            cur.amount += tx.amount
            merchantTotals[n] = cur
        }
        let merchants = merchantTotals
            .map { AnnualMerchantItem(id: $0.key, name: $0.key, count: $0.value.count, amount: Money.round2($0.value.amount)) }
            .sorted { $0.amount > $1.amount }
            .prefix(5)
            .map { $0 }

        let nonZero = monthlyExpense.enumerated().filter { $0.element > 0 }
        let peakMonth = nonZero.max { $0.element < $1.element }?.offset
        let quietestMonth = nonZero.min { $0.element < $1.element }?.offset

        // 净资产区间（可由调用方传入 12 个月趋势）
        let yearPoints = netWorthPoints.filter { $0.ym.hasPrefix(prefix) }
        let netStart = yearPoints.first?.net
        let netEnd = yearPoints.last?.net

        // 年度徽章
        var badges: [AnnualStoryBadge] = []
        if !allYear.isEmpty {
            badges.append(AnnualStoryBadge(id: "record", icon: "📒", title: "坚持记录", detail: "今年记下 \(allYear.count) 笔流水"))
        }
        if totalIncome > 0 && totalIncome > totalExpense {
            let rate = Int((totalIncome - totalExpense) / totalIncome * 100)
            badges.append(AnnualStoryBadge(id: "saver", icon: "🐷", title: "年度存钱能手", detail: "全年结余 \(Money.symbol(totalIncome - totalExpense))，储蓄率 \(rate)%"))
        }
        if activeDays >= 100 {
            badges.append(AnnualStoryBadge(id: "days100", icon: "🔥", title: "百天有账", detail: "今年有 \(activeDays) 天都在认真生活"))
        } else if longest >= 7 {
            badges.append(AnnualStoryBadge(id: "streak7", icon: "✨", title: "连续记账 \(longest) 天", detail: "最长连续记账纪录"))
        }
        if flows.count >= 5 {
            badges.append(AnnualStoryBadge(id: "diverse", icon: "🎨", title: "生活丰富度满分", detail: "消费覆盖 \(flows.count) 个分类"))
        }
        if expenses.contains(where: { $0.isForeignCurrency }) {
            let foreign = Set(expenses.filter { $0.isForeignCurrency }.compactMap { $0.currency })
            badges.append(AnnualStoryBadge(id: "traveler", icon: "✈️", title: "环球记账员", detail: "用过 \(foreign.sorted().joined(separator: " / ")) 记账"))
        }
        if let top = topCategory, totalExpense > 0 {
            badges.append(AnnualStoryBadge(id: "topcat", icon: top.icon, title: "年度主旋律：\(top.name)", detail: "花了 \(Money.symbol(top.amount))，占全年 \(Int(top.share * 100))%"))
        }

        return AnnualStoryV4(
            year: y, totalExpense: totalExpense, totalIncome: totalIncome,
            netSaved: Money.round2(totalIncome - totalExpense), txCount: allYear.count,
            activeDays: activeDays, noSpendDays: noSpendDays, averagePerSpendDay: averagePerSpendDay,
            topCategory: topCategory, categories: displayFlows,
            monthlyExpense: monthlyExpense, monthlyIncome: monthlyIncome,
            merchants: Array(merchants), longestStreak: longest, mostExpensiveDay: mostExpensiveDay,
            quietestMonth: quietestMonth, peakMonth: peakMonth, badges: badges,
            netWorthStart: netStart, netWorthEnd: netEnd, generatedAt: now
        )
    }

    /// 海报分享文案
    static func shareCaption(_ story: AnnualStoryV4) -> String {
        var parts = ["我的 \(story.year) 年度账本大片 🎬", "全年支出 \(Money.symbol(story.totalExpense))，记了 \(story.txCount) 笔，有支出的日子 \(story.activeDays) 天。"]
        if let top = story.topCategory { parts.append("花得最多的是「\(top.name)」\(Money.symbol(top.amount))。") }
        if story.totalIncome > 0 { parts.append("全年结余 \(Money.symbol(story.netSaved))。") }
        parts.append("#Ledger #年度复盘 #小账本")
        return parts.joined(separator: "\n")
    }
}