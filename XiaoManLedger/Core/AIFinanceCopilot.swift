import Foundation

// MARK: - 本地 AI 3.0：离线财务复盘引擎（规则可解释 + Foundation Models 增强可选）

struct AIInsight: Identifiable, Codable, Equatable, Sendable {
    var id: String
    var icon: String
    var title: String
    var detail: String
    var kind: Kind

    enum Kind: String, Codable, Sendable { case good, warning, tip, info }
}

struct AIReview: Codable, Equatable, Sendable {
    var score: Int
    var grade: String
    var headline: String
    var summary: String
    var highlights: [AIInsight]
    var warnings: [AIInsight]
    var suggestions: [AIInsight]
    var monthSpend: Double
    var monthIncome: Double
    var monthBudget: Double
    var savingsRate: Double
    var transactionCount: Int
    var isSample: Bool
    var generatedAt: Date
}

enum AIFinanceCopilot {
    @MainActor
    static func review(store: LedgerStore, now: Date = Date()) -> AIReview {
        makeReview(data: store.data, now: now)
    }

    static func makeReview(data: LedgerData, now: Date = Date()) -> AIReview {
        let txList = data.transactions
        let curYM = DateKey.currentYM(now: now)
        let elapsed = max(1, DateKey.daysElapsed(in: curYM, now: now))
        let monthTx = txList.filter { String($0.date.prefix(7)) == curYM }
        let expenseTx = monthTx.filter { $0.type == .expense }
        let incomeTx = monthTx.filter { $0.type == .income }
        let spend = Money.round2(expenseTx.reduce(0) { $0 + $1.amount })
        let income = Money.round2(incomeTx.reduce(0) { $0 + $1.amount })
        let budget = max(0, data.settings.totalBudget)
        let savingsRate = income > 0 ? (income - spend) / income : 0
        let catName: [String: LedgerCategory] = Dictionary(uniqueKeysWithValues: data.categories.map { ($0.id, $0) })

        // 分类汇总
        var curCat: [String: Double] = [:]
        for tx in expenseTx {
            let key = tx.categoryId ?? "other"
            curCat[key, default: 0] += tx.amount
        }
        let sortedCats = curCat.sorted { $0.value > $1.value }
        let topCat = sortedCats.first
        let topCatName = topCat.flatMap { catName[$0.key]?.name } ?? "其他"

        // 前 3 个月各分类月均
        var pastCat: [String: [String: Double]] = [:]  // ym -> cat -> amount
        for i in 1...3 {
            let ym = DateKey.shiftMonth(curYM, by: -i)
            pastCat[ym] = [:]
        }
        for tx in txList where tx.type == .expense {
            let ym = String(tx.date.prefix(7))
            if pastCat[ym] != nil {
                pastCat[ym]![tx.categoryId ?? "other", default: 0] += tx.amount
            }
        }
        var baseline: [String: Double] = [:]
        for (_, cats) in pastCat {
            for (k, v) in cats { baseline[k, default: 0] += v }
        }
        for k in baseline.keys { baseline[k] = (baseline[k] ?? 0) / 3 }

        // 支出天数
        let spendDays = Set(expenseTx.map { $0.date }).count
        let recordedDays = Set(monthTx.map { $0.date }).count
        let activeDays = DateKey.daysElapsed(in: curYM, now: now)
        let dailyAvg = spendDays > 0 ? spend / Double(spendDays) : 0
        let biggest = expenseTx.max { $0.amount < $1.amount }

        var highlights: [AIInsight] = []
        var warnings: [AIInsight] = []
        var suggestions: [AIInsight] = []
        var score = 76.0

        // 1. 示例账本 / 空账本
        if data.settings.isSample && !txList.isEmpty {
            warnings.append(AIInsight(id: "sample", icon: "🧪", title: "当前是示例账本", detail: "示例数据只用来体验，清空后记下自己的真实流水，复盘会准确得多。", kind: .warning))
            score -= 8
        }
        if monthTx.isEmpty {
            return AIReview(
                score: data.settings.isSample ? 62 : 60,
                grade: "待启动", headline: "本月还没有流水，先记一笔吧",
                summary: "记账不是目的，看清钱去哪了才是。今天花 10 秒记下第一笔，小账就会开始帮你复盘。",
                highlights: [AIInsight(id: "empty", icon: "🌱", title: "从第一笔开始", detail: "首页点「记一笔」或长按图标快捷记账。", kind: .info)],
                warnings: warnings,
                suggestions: [AIInsight(id: "start", icon: "✍️", title: "先定一个月预算", detail: budget > 0 ? "当前月预算 \(Money.symbol(budget))，记满 7 天就能看到消费节奏。" : "去「预算」里设一个你舒服的数字，不用太紧。", kind: .tip)],
                monthSpend: 0, monthIncome: 0, monthBudget: budget, savingsRate: 0,
                transactionCount: 0, isSample: data.settings.isSample, generatedAt: now
            )
        }

        // 2. 预算评分
        var budgetUsage = 0.0
        if budget > 0 {
            budgetUsage = spend / budget
            if budgetUsage <= 0.7 { score += 12; highlights.append(AIInsight(id: "budget-good", icon: "🛡️", title: "预算守得很稳", detail: "已用 \(Int(budgetUsage * 100))%，还剩 \(Money.symbol(max(0, budget - spend)))，节奏很舒服。", kind: .good)) }
            else if budgetUsage <= 1.0 { score += 3; warnings.append(AIInsight(id: "budget-near", icon: "⚠️", title: "预算快见底了", detail: "已用 \(Int(budgetUsage * 100))%，剩余 \(Money.symbol(max(0, budget - spend)))，接下来 \(DateKey.daysLeft(in: curYM, now: now)) 天日均可用 \(Money.symbol(max(0, budget - spend) / Double(max(1, DateKey.daysLeft(in: curYM, now: now))))) 。", kind: .warning)) }
            else {
                let over = spend - budget
                score -= min(24, 10 + Double(Int(budgetUsage * 100) - 100) * 0.5)
                warnings.append(AIInsight(id: "budget-over", icon: "🚨", title: "本月预算已超支", detail: "超出 \(Money.symbol(over))（\(Int(budgetUsage * 100))%），建议先暂停非必要消费。", kind: .warning))
            }
        } else {
            suggestions.append(AIInsight(id: "no-budget", icon: "🎯", title: "还没设置月预算", detail: "参考本月已花 \(Money.symbol(spend))，可以先把预算定在 \(Money.symbol(max(300, (spend * 1.1).rounded()))) 左右。", kind: .tip))
        }

        // 3. 结余与储蓄率
        if income > 0 {
            if savingsRate >= 0.3 {
                score += 10
                highlights.append(AIInsight(id: "save-great", icon: "💰", title: "储蓄率 \(Int(savingsRate * 100))%", detail: "本月收入 \(Money.symbol(income))，花掉 \(Money.symbol(spend))，结余 \(Money.symbol(income - spend))，超过 30% 的健康线。", kind: .good))
            } else if savingsRate >= 0.1 {
                score += 4
                highlights.append(AIInsight(id: "save-ok", icon: "🐷", title: "每月都在剩钱", detail: "储蓄率 \(Int(savingsRate * 100))%，结余 \(Money.symbol(income - spend))。再省 \(Money.symbol(max(0, income * 0.2 - (income - spend)))) 就能摸到 20% 线。", kind: .good))
            } else if savingsRate >= 0 {
                warnings.append(AIInsight(id: "save-low", icon: "😮‍💨", title: "结余偏薄", detail: "收入 \(Money.symbol(income))，支出 \(Money.symbol(spend))，储蓄率只有 \(Int(savingsRate * 100))%。", kind: .warning))
            } else {
                score -= 12
                warnings.append(AIInsight(id: "save-neg", icon: "📉", title: "本月支出高于收入", detail: "缺口 \(Money.symbol(spend - income))，可以看看下面的大额分类。", kind: .warning))
            }
        } else if spend > 0 {
            suggestions.append(AIInsight(id: "no-income", icon: "📝", title: "本月还没记收入", detail: "把工资 / 生活费也记上，AI 才能算出你的真实储蓄率。", kind: .tip))
        }

        // 4. 分类结构 & 异常增长
        if let top = topCat, spend > 0 {
            let share = top.value / spend
            let name = catName[top.key]?.name ?? "其他"
            if name != "其他" {
                highlights.append(AIInsight(id: "topcat", icon: catName[top.key]?.icon ?? "🏷️", title: "最大开销：\(name)", detail: "\(Money.symbol(top.value))，占本月支出 \(Int(share * 100))%。", kind: .info))
            }
            if share > 0.45 && name != "居住" && name != "学习" && name != "医疗" {
                warnings.append(AIInsight(id: "concentrated", icon: "🔍", title: "支出有点集中", detail: "「\(name)」占了 \(Int(share * 100))%，分散一下风险更低。", kind: .warning))
            }
        }
        var anomalyCount = 0
        for (catId, amount) in sortedCats.prefix(6) {
            guard let avg = baseline[catId], avg >= 80 else { continue }
            if amount >= avg * 1.6 && amount - avg >= 100 {
                anomalyCount += 1
                score -= 3
                let name = catName[catId]?.name ?? "其他"
                let pct = Int(((amount - avg) / avg) * 100)
                warnings.append(AIInsight(id: "anomaly-\(catId)", icon: "📈", title: "「\(name)」比平时高了 \(pct)%", detail: "本月 \(Money.symbol(amount))，前 3 个月平均 \(Money.symbol(avg))，多花了 \(Money.symbol(amount - avg))。", kind: .warning))
                suggestions.append(AIInsight(id: "tip-\(catId)", icon: "✂️", title: "\(name) 先省 \(Money.symbol(max(30, (amount - avg) * 0.5)))", detail: "下个月把 \(name) 控制在 \(Money.symbol(avg)) 左右，就能把多花的一半省回来。", kind: .tip))
            }
        }
        if anomalyCount == 0 && !sortedCats.isEmpty {
            highlights.append(AIInsight(id: "stable", icon: "🌊", title: "消费节奏挺稳", detail: "主要分类都没有明显高于前 3 个月均值，继续保持。", kind: .good))
        }

        // 5. 分类预算
        for (catId, amount) in sortedCats {
            guard let cat = catName[catId], cat.budget > 0, amount > cat.budget else { continue }
            warnings.append(AIInsight(id: "catbudget-\(catId)", icon: "🧾", title: "「\(cat.name)」超出分类预算", detail: "花了 \(Money.symbol(amount))，预算 \(Money.symbol(cat.budget))，超 \(Money.symbol(amount - cat.budget))。", kind: .warning))
        }

        // 6. 记账坚持度
        let ratio = Double(recordedDays) / Double(elapsed)
        if ratio >= 0.75 { score += 6; highlights.append(AIInsight(id: "streak", icon: "🔥", title: "本月已记账 \(recordedDays) 天", detail: "坚持得很棒，\(Int(ratio * 100))% 的日子都有记录。", kind: .good)) }
        else if recordedDays <= 3 { score -= 4; suggestions.append(AIInsight(id: "more-days", icon: "🗓️", title: "多记几天会更准", detail: "本月只记了 \(recordedDays) 天，试试用快捷指令或桌面小组件随手记。", kind: .tip)) }

        // 7. 单笔大额
        if let big = biggest, big.amount >= max(500, spend * 0.35) {
            let note = big.note.isEmpty ? (catName[big.categoryId ?? ""]?.name ?? "一笔支出") : big.note
            suggestions.append(AIInsight(id: "big", icon: "💡", title: "最大一笔：\(Money.symbol(big.amount))", detail: "「\(note)」占了本月支出的 \(Int(big.amount / max(1, spend) * 100))%，下次可以先问问自己是否真的需要。", kind: .tip))
        }

        // 8. 日均
        let daysLeft = max(1, DateKey.daysLeft(in: curYM, now: now))
        if budget > 0 && spend <= budget {
            suggestions.append(AIInsight(id: "daily", icon: "📅", title: "接下来日均可用 \(Money.symbol((budget - spend) / Double(daysLeft)))", detail: "本月还剩 \(daysLeft) 天，已花 \(Money.symbol(spend))，当前日均 \(Money.symbol(dailyAvg))。", kind: .tip))
        }
        if suggestions.isEmpty {
            suggestions.append(AIInsight(id: "keep", icon: "✨", title: "保持现在的节奏", detail: "没有发现明显漏洞，继续记满这个月，AI 会给出更细的建议。", kind: .tip))
        }

        score = min(100, max(20, score.rounded()))
        let grade: String
        switch score {
        case 90...100: grade = "S · 财务大师"
        case 80..<90: grade = "A · 稳稳当当"
        case 65..<80: grade = "B · 渐入佳境"
        case 50..<65: grade = "C · 需要关注"
        default: grade = "D · 先记账起步"
        }

        let headline: String
        if budget > 0 && spend > budget {
            headline = "这个月花超了 \(Money.symbol(spend - budget))，先踩一脚刹车"
        } else if savingsRate >= 0.3 && income > 0 {
            headline = "本月攒下了 \(Int(savingsRate * 100))% 的收入，很能打"
        } else if let top = topCat, spend > 0, top.value / spend > 0.45 {
            headline = "钱主要花在「\(topCatName)」上了，占 \(Int(top.value / spend * 100))%"
        } else if budget > 0 {
            headline = "预算还剩 \(Money.symbol(max(0, budget - spend)))，节奏可控"
        } else {
            headline = "本月已花 \(Money.symbol(spend))，结构清晰"
        }

        let incomeText = income > 0 ? "，收入 \(Money.symbol(income))，结余 \(Money.symbol(income - spend))" : ""
        let budgetText = budget > 0 ? "；月预算 \(Money.symbol(budget))（已用 \(Int(budgetUsage * 100))%）" : "；还没设置月预算"
        let summary = "\(curYM) 已记 \(monthTx.count) 笔：支出 \(Money.symbol(spend))\(incomeText)\(budgetText)。"

        return AIReview(
            score: Int(score), grade: grade, headline: headline, summary: summary,
            highlights: highlights, warnings: warnings, suggestions: suggestions,
            monthSpend: spend, monthIncome: income, monthBudget: budget, savingsRate: savingsRate,
            transactionCount: monthTx.count, isSample: data.settings.isSample, generatedAt: now
        )
    }

    /// 把复盘压成一段可朗读 / 可分享的纯文本
    static func plainText(_ review: AIReview) -> String {
        var lines: [String] = ["【Ledger AI 财务复盘】\(review.grade) · \(review.score) 分", review.headline, review.summary]
        if !review.warnings.isEmpty {
            lines.append("需要留意：")
            lines.append(contentsOf: review.warnings.prefix(3).map { "· \($0.title)：\($0.detail)" })
        }
        if !review.suggestions.isEmpty {
            lines.append("小账建议：")
            lines.append(contentsOf: review.suggestions.prefix(3).map { "· \($0.title)：\($0.detail)" })
        }
        return lines.joined(separator: "\n")
    }
}