import Foundation

// MARK: - v5.0 本地 AI 管家 4.0（纯本地规则/统计引擎，无网络、无第三方库）

struct ButlerCategoryAdvice: Identifiable, Equatable, Sendable {
    var categoryId: String
    var name: String
    var icon: String
    var averageMonthly: Double
    var suggested: Double
    var delta: Double
    var id: String { categoryId + name }
}

struct ButlerBudgetAdvice: Equatable, Sendable {
    var monthlyIncome: Double
    var needsLimit: Double
    var wantsLimit: Double
    var savingsTarget: Double
    var suggestedTotal: Double
    var currentTotal: Double
    var reason: String
    var categories: [ButlerCategoryAdvice]
}

struct ButlerForecast: Equatable, Sendable {
    var nextMonthExpense: Double
    var nextMonthIncome: Double
    var expectedNet: Double
    var currentRunRate: Double
    var budgetRisk: Double
    var riskLabel: String
    var advice: String
}

struct ButlerSavings: Equatable, Sendable {
    var keyword: String
    var dailyAverage: Double
    var monthlySave: Double
    var yearlySave: Double
    var message: String
}

struct ButlerHabitSuggestion: Identifiable, Equatable, Sendable {
    var keyword: String
    var categoryId: String
    var categoryName: String
    var categoryIcon: String
    var count: Int
    var sampleNote: String
    var confidence: Double
    var id: String { keyword + "|" + categoryId }
}

enum AIFinanceButlerV5 {

    static let quickPrompts: [String] = [
        "这个月钱都花去哪了？",
        "帮我生成下个月预算",
        "如果每天少喝一杯 25 元奶茶，一年能省多少？",
        "预测一下下个月会花多少",
        "我有哪些消费习惯可以自动分类？",
        "这个月最大的一笔支出是什么？"
    ]

    // MARK: 基础统计

    private static func monthsBack(_ count: Int, now: Date) -> [String] {
        let cal = Calendar(identifier: .gregorian)
        var out: [String] = []
        for i in 0..<count {
            if let d = cal.date(byAdding: .month, value: -i, to: now) {
                out.append(DateKey.currentYM(now: d))
            }
        }
        return out
    }

    private static func categoryMap(_ data: LedgerData) -> [String: LedgerCategory] {
        Dictionary(uniqueKeysWithValues: data.categories.map { ($0.id, $0) })
    }

    private static func expenseRows(_ data: LedgerData, months: [String]) -> [Tx] {
        let set = Set(months)
        return data.transactions.filter { tx in
            tx.type == .expense && tx.goalId == nil && set.contains(String(tx.date.prefix(7)))
        }
    }

    private static func firstNumber(in text: String) -> Double? {
        guard let regex = try? NSRegularExpression(pattern: "\\d+(?:\\.\\d+)?") else { return nil }
        let ns = text as NSString
        guard let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return Double(ns.substring(with: m.range))
    }

    // MARK: 预算建议

    static func budgetAdvice(data: LedgerData, now: Date = Date()) -> ButlerBudgetAdvice {
        let keys = monthsBack(3, now: now)
        let rows = expenseRows(data, months: keys)
        let incomeRows = data.transactions.filter { $0.type == .income && $0.goalId == nil && keys.contains(String($0.date.prefix(7))) }
        let activeMonths = max(1, Set(rows.map { String($0.date.prefix(7)) }).count)
        let incomeMonths = max(1, Set(incomeRows.map { String($0.date.prefix(7)) }).count)
        let avgExpense = rows.reduce(0) { $0 + $1.amount } / Double(activeMonths)
        let avgIncome = incomeRows.reduce(0) { $0 + $1.amount } / Double(incomeMonths)

        let needs: Double
        let wants: Double
        let savings: Double
        let suggested: Double
        let reason: String
        if avgIncome > 0 {
            needs = Money.round2(avgIncome * 0.5)
            wants = Money.round2(avgIncome * 0.3)
            savings = Money.round2(avgIncome * 0.2)
            suggested = Money.round2(avgIncome * 0.8)
            reason = "按近 3 个月平均收入 \(Money.symbol(avgIncome)) 的 50/30/20 法则计算：必要 50%、想要 30%、存钱 20%。"
        } else {
            needs = Money.round2(avgExpense * 0.6)
            wants = Money.round2(avgExpense * 0.3)
            savings = Money.round2(avgExpense * 0.1)
            suggested = Money.round2(avgExpense * 0.9)
            reason = "还没有稳定收入记录，先按近 3 个月平均支出 \(Money.symbol(avgExpense)) 的 9 折作为目标预算。"
        }

        let cats = categoryMap(data)
        var totals: [String: Double] = [:]
        for tx in rows { totals[tx.categoryId ?? "other", default: 0] += tx.amount }
        let advices: [ButlerCategoryAdvice] = totals.map { id, total in
            let c = cats[id]
            let avg = Money.round2(total / Double(activeMonths))
            let cap = Money.round2(avg * 0.9)
            return ButlerCategoryAdvice(categoryId: id, name: c?.name ?? "未分类", icon: c?.icon ?? "✨",
                                        averageMonthly: avg, suggested: cap, delta: Money.round2(cap - avg))
        }
        .sorted { $0.averageMonthly > $1.averageMonthly }
        .prefix(6).map { $0 }

        return ButlerBudgetAdvice(monthlyIncome: Money.round2(avgIncome), needsLimit: needs, wantsLimit: wants,
                                  savingsTarget: savings, suggestedTotal: max(0, suggested),
                                  currentTotal: data.settings.totalBudget, reason: reason, categories: Array(advices))
    }

    // MARK: 下月预测

    static func forecast(data: LedgerData, now: Date = Date()) -> ButlerForecast {
        let cal = Calendar(identifier: .gregorian)
        let currentYM = DateKey.currentYM(now: now)
        let pastKeys = Array(monthsBack(4, now: now).dropFirst())
        let currentRows = data.transactions.filter { $0.type == .expense && $0.goalId == nil && String($0.date.prefix(7)) == currentYM }
        let currentExpense = currentRows.reduce(0) { $0 + $1.amount }
        let day = max(1, cal.component(.day, from: now))
        let dim = cal.range(of: .day, in: .month, for: now)?.count ?? 30
        let runRate = Money.round2(currentExpense / Double(day) * Double(dim))

        let pastRows = expenseRows(data, months: pastKeys)
        let pastActive = max(1, Set(pastRows.map { String($0.date.prefix(7)) }).count)
        let pastAvg = pastRows.reduce(0) { $0 + $1.amount } / Double(pastActive)
        let historical = pastRows.isEmpty ? currentExpense : pastAvg
        let nextExpense = Money.round2(historical * 0.6 + runRate * 0.4)

        let pastIncome = data.transactions.filter { $0.type == .income && $0.goalId == nil && pastKeys.contains(String($0.date.prefix(7))) }
        let incomeMonths = max(1, Set(pastIncome.map { String($0.date.prefix(7)) }).count)
        let nextIncome = pastIncome.isEmpty ? 0 : Money.round2(pastIncome.reduce(0) { $0 + $1.amount } / Double(incomeMonths))

        let budget = data.settings.totalBudget
        let risk = budget > 0 ? nextExpense / budget : 0
        let label: String
        let advice: String
        if budget <= 0 {
            label = "还没设预算"
            advice = "建议先按近 3 个月均值设置一个月度总预算，再来看超支风险。"
        } else if risk > 1.1 {
            label = "高企 · 可能超支"
            advice = "按当前节奏预计超出预算 \(Money.symbol(nextExpense - budget))，建议优先压缩「想要」类支出。"
        } else if risk > 0.9 {
            label = "偏紧 · 接近上限"
            advice = "预计会用到预算的 \(Int((risk * 100).rounded()))%，接下来每天尽量控制在 \(Money.symbol(max(0, (budget - currentExpense) / Double(max(1, dim - day + 1))))) 以内。"
        } else {
            label = "健康"
            advice = "按当前节奏，下月预计还能结余 \(Money.symbol(max(0, nextIncome - nextExpense)))（按已知收入估算）。"
        }
        return ButlerForecast(nextMonthExpense: nextExpense, nextMonthIncome: nextIncome,
                              expectedNet: Money.round2(nextIncome - nextExpense), currentRunRate: runRate,
                              budgetRisk: risk, riskLabel: label, advice: advice)
    }

    // MARK: 省钱模拟

    static func simulateCutting(data: LedgerData, keywords: [String], dailyOverride: Double? = nil, now: Date = Date()) -> ButlerSavings {
        let cal = Calendar(identifier: .gregorian)
        guard let start = cal.date(byAdding: .day, value: -29, to: now) else {
            let daily = dailyOverride ?? 20
            return ButlerSavings(keyword: keywords.first ?? "这项消费", dailyAverage: daily, monthlySave: Money.round2(daily * 30),
                                 yearlySave: Money.round2(daily * 365), message: "按每天 \(Money.symbol(daily)) 估算，一年能省 \(Money.symbol(daily * 365))。")
        }
        let startKey = DateKey.key(from: start)
        let matchedRows = data.transactions.filter { tx in
            guard tx.type == .expense, tx.goalId == nil, tx.date >= startKey else { return false }
            return keywords.contains { tx.note.localizedCaseInsensitiveContains($0) }
        }
        let spent = matchedRows.reduce(0) { $0 + $1.amount }
        let computedDaily = spent > 0 ? spent / 30.0 : nil
        let daily = dailyOverride ?? computedDaily ?? 20
        let keyword = keywords.first ?? "这项消费"
        let monthly = Money.round2(daily * 30)
        let yearly = Money.round2(daily * 365)
        let basis = computedDaily != nil
            ? "近 30 天你在含「\(keyword)」的消费上花了 \(Money.symbol(spent))，日均约 \(Money.symbol(daily))。"
            : "按每天 \(Money.symbol(daily)) 估算。"
        return ButlerSavings(keyword: keyword, dailyAverage: Money.round2(daily), monthlySave: monthly, yearlySave: yearly,
                             message: "\(basis)少花这笔钱，一个月能省 \(Money.symbol(monthly))，一年能省 **\(Money.symbol(yearly))**。")
    }

    // MARK: 消费习惯学习

    static func habitSuggestions(data: LedgerData) -> [ButlerHabitSuggestion] {
        let cats = categoryMap(data)
        var bucket: [String: (total: Int, byCat: [String: Int], sample: String)] = [:]
        for tx in data.transactions where tx.type == .expense && tx.goalId == nil {
            let note = tx.note.trimmingCharacters(in: .whitespacesAndNewlines)
            guard note.count >= 2 else { continue }
            let cleaned = note.replacingOccurrences(of: "#", with: "")
            let keyword = String(cleaned.prefix(4))
            guard keyword.rangeOfCharacter(from: .letters) != nil || keyword.unicodeScalars.contains(where: { $0.value > 0x4E00 }) else { continue }
            var item = bucket[keyword] ?? (0, [:], note)
            item.total += 1
            let cid = tx.categoryId ?? "other"
            item.byCat[cid, default: 0] += 1
            bucket[keyword] = item
        }
        var out: [ButlerHabitSuggestion] = []
        for (keyword, item) in bucket where item.total >= 2 {
            guard let top = item.byCat.max(by: { $0.value < $1.value }) else { continue }
            let confidence = Double(top.value) / Double(item.total)
            guard confidence >= 0.7 else { continue }
            let c = cats[top.key]
            out.append(ButlerHabitSuggestion(keyword: keyword, categoryId: top.key,
                                             categoryName: c?.name ?? "未分类", categoryIcon: c?.icon ?? "✨",
                                             count: item.total, sampleNote: item.sample, confidence: confidence))
        }
        return out.sorted { ($0.count, $0.confidence) > ($1.count, $1.confidence) }.prefix(8).map { $0 }
    }

    // MARK: 对话入口

    static func answer(question raw: String, data: LedgerData, now: Date = Date()) -> String {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return "问小账一个问题吧，比如「帮我生成下个月预算」。" }
        let cats = categoryMap(data)
        let currentYM = DateKey.currentYM(now: now)
        let monthExpenses = data.transactions.filter { $0.type == .expense && $0.goalId == nil && String($0.date.prefix(7)) == currentYM }
        let monthExpense = monthExpenses.reduce(0) { $0 + $1.amount }
        let monthIncome = data.transactions.filter { $0.type == .income && $0.goalId == nil && String($0.date.prefix(7)) == currentYM }.reduce(0) { $0 + $1.amount }

        // 省钱模拟
        let savingIntent = q.contains("省") || (q.contains("少") && !q.contains("多少"))
        if savingIntent {
            let keys = ["奶茶", "咖啡", "外卖", "烟", "打车", "零食", "饮料", "游戏", "会员", "快递"]
            let matched = keys.filter { q.contains($0) }
            let keywords = matched.isEmpty ? ["这项消费"] : matched
            let number = firstNumber(in: q)
            let simulation = simulateCutting(data: data, keywords: keywords, dailyOverride: number, now: now)
            return simulation.message
        }
        // 预算建议（必须早于「下个月」预测匹配，避免“下个月预算”被误判为预测）
        if q.contains("预算") {
            let a = budgetAdvice(data: data, now: now)
            let lines = a.categories.prefix(3).map { "· \($0.icon) \($0.name)：近 3 月月均 \(Money.symbol($0.averageMonthly))，建议 \(Money.symbol($0.suggested))" }.joined(separator: "\n")
            return "建议下月总预算 \(Money.symbol(a.suggestedTotal))（当前 \(Money.symbol(a.currentTotal))）。\n必要支出上限 \(Money.symbol(a.needsLimit))，弹性消费 \(Money.symbol(a.wantsLimit))，先存下 \(Money.symbol(a.savingsTarget))。\n\(a.reason)\n\(lines.isEmpty ? "" : "\n分类参考：\n" + lines)"
        }
        // 下月预测
        if q.contains("下月") || q.contains("下个月") || q.contains("预测") {
            let f = forecast(data: data, now: now)
            return "按当前节奏预测：下月支出约 \(Money.symbol(f.nextMonthExpense))，收入约 \(Money.symbol(f.nextMonthIncome))，预计结余 \(Money.symbol(f.expectedNet))。\n风险评级：\(f.riskLabel)。\(f.advice)"
        }
        // 消费习惯
        if q.contains("习惯") || q.contains("自动分类") || q.contains("规则") {
            let list = habitSuggestions(data: data)
            if list.isEmpty {
                return "暂时还没有发现稳定的消费习惯。多记几笔带商户名的账单后，我会自动帮你归纳可一键学习的分类规则。"
            }
            let lines = list.prefix(5).map { "· 「\($0.keyword)」出现 \($0.count) 次 → \($0.categoryIcon) \($0.categoryName)（置信 \(Int($0.confidence * 100))%）" }.joined(separator: "\n")
            return "我发现了这些可以自动分类的习惯，可在下方「一键学习」：\n\(lines)"
        }
        // 最大支出
        if q.contains("最大") || q.contains("大额") {
            let top = monthExpenses.sorted { $0.amount > $1.amount }.prefix(3)
            if top.isEmpty { return "这个月还没有支出记录。" }
            let lines = top.enumerated().map { idx, tx in
                let name = tx.note.isEmpty ? (cats[tx.categoryId ?? ""]?.name ?? "支出") : tx.note
                return "\(idx + 1). \(name) \(Money.symbol(tx.amount))（\(tx.date)）"
            }.joined(separator: "\n")
            return "本月最大支出：\n\(lines)"
        }
        // 分类去向
        if q.contains("花去") || q.contains("花在哪") || q.contains("分类") || q.contains("最多") {
            var totals: [String: Double] = [:]
            for tx in monthExpenses { totals[tx.categoryId ?? "other", default: 0] += tx.amount }
            if totals.isEmpty { return "本月还没有支出，先记一笔试试吧。" }
            let total = max(0.01, monthExpense)
            let lines = totals.sorted { $0.value > $1.value }.prefix(5).map { id, amount in
                let c = cats[id]
                return "· \(c?.icon ?? "✨") \(c?.name ?? "未分类") \(Money.symbol(amount))（\(Int((amount / total * 100).rounded()))%）"
            }.joined(separator: "\n")
            return "本月共花 \(Money.symbol(monthExpense))，主要去向：\n\(lines)"
        }
        // 默认月度概览
        let review = AIFinanceCopilot.makeReview(data: data, now: now)
        let topName = monthExpenses.max { $0.amount < $1.amount }.flatMap { tx in
            tx.note.isEmpty ? cats[tx.categoryId ?? ""]?.name : tx.note
        } ?? "暂无"
        return "本月已花 \(Money.symbol(monthExpense))，收入 \(Money.symbol(monthIncome))，财务健康分 \(review.score) 分（\(review.grade)）。最大一笔是「\(topName)」。\(review.headline)\n你可以继续问我：预算怎么定、下月会花多少、或者怎么做省钱模拟。"
    }
}