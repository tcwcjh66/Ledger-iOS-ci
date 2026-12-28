import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - v8.0 工程 3：真本地 AI 财务总监（本地检索/规则引擎 + Apple Foundation Models 升级）

enum DirectorEngineV8: String, Sendable {
    case appleOnDevice = "Apple 端侧模型 + 本地账本工具"
    case localRules = "本地财务规则引擎（离线/老机型降级）"
}

enum DirectorAvailabilityV8: Equatable, Sendable {
    case appleIntelligence
    case ios26Required
    case deviceNotEligible
    case appleIntelligenceOff
    case modelNotReady
    case unknown

    var title: String {
        switch self {
        case .appleIntelligence: return "Apple Foundation Models 可用"
        case .ios26Required: return "iOS 18–25：本地规则引擎"
        case .deviceNotEligible: return "此设备不支持 Apple Intelligence · 本地规则引擎"
        case .appleIntelligenceOff: return "Apple Intelligence 未开启 · 本地规则引擎"
        case .modelNotReady: return "端侧模型准备中 · 本地规则引擎"
        case .unknown: return "端侧模型暂不可用 · 本地规则引擎"
        }
    }

    var isAppleAvailable: Bool { self == .appleIntelligence }
}

struct EvidenceV8: Identifiable, Codable, Hashable, Sendable {
    var id: String
    var date: String
    var amount: Double
    var kind: String
    var categoryName: String
    var note: String
}

struct DirectorAnswerV8: Sendable, Equatable {
    var question: String
    var answer: String
    var evidence: [EvidenceV8]
    var engine: DirectorEngineV8
    var confidence: Double
    var followUps: [String]
    var generatedAt: Date
}

enum LocalDirectorEngineV8 {
    struct MonthStats {
        var ym: String
        var income: Double
        var expense: Double
        var balance: Double
        var txCount: Int
        var topCategory: String
        var topAmount: Double
        var topThree: [(name: String, amount: Double)]
    }

    static func monthStats(ym: String, data: LedgerData) -> MonthStats {
        let txs = data.transactions.filter { $0.ym == ym }
        let income = Money.round2(txs.filter { $0.type == .income }.reduce(0) { $0 + $1.amount })
        let expense = Money.round2(txs.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount })
        var byCat: [String: Double] = [:]
        for tx in txs where tx.type == .expense {
            let name = data.categoryName(tx.categoryId)
            byCat[name, default: 0] += tx.amount
        }
        let ranked = byCat.map { (name: $0.key, amount: Money.round2($0.value)) }
            .sorted { $0.amount > $1.amount }
        return MonthStats(
            ym: ym, income: income, expense: expense, balance: Money.round2(income - expense),
            txCount: txs.count,
            topCategory: ranked.first?.name ?? "暂无支出",
            topAmount: ranked.first?.amount ?? 0,
            topThree: Array(ranked.prefix(3))
        )
    }

    static func previousYM(_ now: Date) -> String {
        let cal = DateKey.calendar
        let date = cal.date(byAdding: .month, value: -1, to: now) ?? now
        return DateKey.ym(from: date)
    }

    static func currentYM(_ now: Date) -> String { DateKey.ym(from: now) }

    static func netWorth(data: LedgerData) -> (assets: Double, debts: Double, net: Double) {
        var assets = 0.0, debts = 0.0
        for acc in data.accounts {
            let b = LedgerMath.accountBalance(acc, in: data.transactions)
            if b >= 0 { assets += b } else { debts += -b }
        }
        return (Money.round2(assets), Money.round2(debts), Money.round2(assets - debts))
    }

    static func evidence(from txs: [Tx], data: LedgerData, limit: Int = 5) -> [EvidenceV8] {
        txs.sorted { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date > rhs.date }
            return lhs.createdAt > rhs.createdAt
        }.prefix(limit).map { tx in
            EvidenceV8(id: tx.id, date: tx.date, amount: tx.amount, kind: tx.type.title,
                       categoryName: data.categoryName(tx.categoryId), note: tx.note)
        }
    }

    static func budgetStatus(data: LedgerData, ym: String) -> (budget: Double, spent: Double, remaining: Double, over: [(name: String, spent: Double, budget: Double)]) {
        let txs = data.transactions.filter { $0.ym == ym && $0.type == .expense }
        let spent = Money.round2(txs.reduce(0) { $0 + $1.amount })
        var budget = data.categories.reduce(0) { $0 + max(0, $1.budget) }
        if budget <= 0 { budget = data.settings.totalBudget }
        var spentByCat: [String: Double] = [:]
        for tx in txs { spentByCat[tx.categoryId ?? "other", default: 0] += tx.amount }
        let over = data.categories.compactMap { cat -> (name: String, spent: Double, budget: Double)? in
            guard cat.budget > 0 else { return nil }
            let used = spentByCat[cat.id] ?? 0
            guard used > cat.budget else { return nil }
            return (cat.name, Money.round2(used), cat.budget)
        }.sorted { ($0.spent - $0.budget) > ($1.spent - $1.budget) }
        return (Money.round2(budget), spent, Money.round2(budget - spent), over)
    }

    static func contextSummary(for query: String, data: LedgerData, now: Date) -> String {
        let ym = currentYM(now)
        let stats = monthStats(ym: ym, data: data)
        let prev = monthStats(ym: previousYM(now), data: data)
        let nw = netWorth(data: data)
        let budget = budgetStatus(data: data, ym: ym)
        let recent = evidence(from: data.transactions, data: data, limit: 8)
        let topCats = stats.topThree.map { "\($0.name)¥\(Money.plain($0.amount))" }.joined(separator: "、")
        let recentLines = recent.map { "\($0.date) \($0.kind) ¥\(Money.plain($0.amount)) \($0.categoryName) \($0.note)" }.joined(separator: "; ")
        let over = budget.over.map { "\($0.name)超支¥\(Money.plain($0.spent - $0.budget))" }.joined(separator: "、")
        let input = PlanningInputV8.from(data: data, now: now)
        let sim = SimulationEngineV8.simulate(input: input, scenario: .baseline, months: 60)
        return """
        [Ledger 本地只读事实] 查询主题：\(query) 当前账期：\(ym)
        净资产：¥\(Money.plain(nw.net))（资产¥\(Money.plain(nw.assets)) 负债¥\(Money.plain(nw.debts))）
        本月收入：¥\(Money.plain(stats.income)) 本月支出：¥\(Money.plain(stats.expense)) 结余：¥\(Money.plain(stats.balance)) 流水\(stats.txCount)笔
        本月最大分类：\(stats.topCategory) ¥\(Money.plain(stats.topAmount))；前三分类：\(topCats.isEmpty ? "暂无" : topCats)
        上月支出：¥\(Money.plain(prev.expense)) 上月收入：¥\(Money.plain(prev.income))
        本月预算：¥\(Money.plain(budget.budget)) 已花：¥\(Money.plain(budget.spent)) 剩余：¥\(Money.plain(budget.remaining)) \(over.isEmpty ? "无分类超支" : "超支分类：\(over)")
        FIRE 目标：¥\(Money.plain(input.fireNumber)) 60个月推演期末净资产：¥\(Money.plain(sim.finalNetWorth)) 储蓄率：\(Int((input.savingsRate * 100).rounded()))%
        最近流水：\(recentLines.isEmpty ? "暂无" : recentLines)
        """
    }

    static func analyze(question rawQuestion: String, data: LedgerData, now: Date = Date()) -> DirectorAnswerV8 {
        let question = rawQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        let q = question.lowercased()
        let ym = currentYM(now)
        let stats = monthStats(ym: ym, data: data)
        let nw = netWorth(data: data)
        let budget = budgetStatus(data: data, ym: ym)
        var answer = ""
        var evidenceTxs: [Tx] = []
        var confidence = 0.82
        var followUps = ["本月钱花在哪了？", "预算还剩多少？", "我的储蓄率健康吗？"]

        if q.contains("预算") {
            let state = budget.remaining >= 0
                ? "本月预算 ¥\(Money.plain(budget.budget))，已花 ¥\(Money.plain(budget.spent))，还剩 ¥\(Money.plain(budget.remaining))。"
                : "本月预算 ¥\(Money.plain(budget.budget))，已花 ¥\(Money.plain(budget.spent))，已超支 ¥\(Money.plain(-budget.remaining))。"
            let overText = budget.over.isEmpty ? "目前没有分类超预算。" : "超支分类：" + budget.over.prefix(2).map { "\($0.name)超 ¥\(Money.plain($0.spent - $0.budget))" }.joined(separator: "、") + "。"
            answer = state + overText + "建议接下来优先压缩「\(stats.topCategory)」的弹性支出。"
            evidenceTxs = data.transactions.filter { $0.ym == ym && $0.type == .expense }
            confidence = 0.9
            followUps = ["本月最大分类是什么？", "本月支出明细", "帮我做长期规划"]
        } else if q.contains("上月") || q.contains("上个月") {
            let prev = monthStats(ym: previousYM(now), data: data)
            let diff = Money.round2(stats.expense - prev.expense)
            let direction = diff >= 0 ? "增加" : "减少"
            answer = "上月（\(prev.ym)）支出 ¥\(Money.plain(prev.expense))、收入 ¥\(Money.plain(prev.income))，最大分类是「\(prev.topCategory)」¥\(Money.plain(prev.topAmount))。本月截至目前支出较上月\(direction) ¥\(Money.plain(abs(diff)))。"
            evidenceTxs = data.transactions.filter { $0.ym == prev.ym }
            confidence = 0.88
            followUps = ["本月预算还剩多少？", "上月最大支出是哪几笔？", "我的储蓄率健康吗？"]
        } else if q.contains("异常") || q.contains("大额") || q.contains("最近") {
            let recent = Array(data.transactions.filter { $0.type == .expense }.sorted { $0.amount > $1.amount }.prefix(5))
            let list = recent.prefix(3).map { "\($0.date) \(data.categoryName($0.categoryId)) ¥\(Money.plain($0.amount))" }.joined(separator: "；")
            answer = recent.isEmpty ? "账本里暂时没有支出记录，记几笔后我就能帮你抓异常大额消费。" : "近期最大额支出：\(list)。可以先确认这些是否为一次性支出，若是固定支出可考虑拆到对应预算分类。"
            evidenceTxs = recent
            confidence = 0.86
            followUps = ["本月预算还剩多少？", "本月最大分类是什么？", "帮我做长期规划"]
        } else if q.contains("储蓄") || q.contains("存钱") || q.contains("结余") {
            let rate = Int((max(-1, min(1, stats.income > 0 ? stats.balance / stats.income : 0)) * 100).rounded())
            let advice = rate >= 20 ? "储蓄率处于健康区间，保持当前节奏并继续自动定投即可。" : (stats.income <= 0 ? "本月还没有记录收入，先补全收入流水，我才能准确计算储蓄率。" : "建议先把月结余的 20% 自动转入存钱目标，再逐步优化最大分类支出。")
            answer = "本月收入 ¥\(Money.plain(stats.income))、支出 ¥\(Money.plain(stats.expense))，结余 ¥\(Money.plain(stats.balance))，储蓄率约 \(rate)%。\(advice)"
            evidenceTxs = data.transactions.filter { $0.ym == ym && ($0.type == .income || $0.categoryId == data.transactions.filter { $0.ym == ym && $0.type == .expense }.first?.categoryId) }
            confidence = 0.87
            followUps = ["预算还剩多少？", "帮我做长期规划", "最近有哪些大额支出？"]
        } else if q.contains("fire") || q.contains("退休") || q.contains("养老") || q.contains("规划") || q.contains("未来") {
            let input = PlanningInputV8.from(data: data, now: now)
            let sim = SimulationEngineV8.simulate(input: input, scenario: .baseline, months: 60)
            let fireText = sim.fireYear.map { "按当前轨迹约在 \($0) 年达到 FIRE 目标" } ?? "按当前储蓄节奏，60 个月内尚未达到 FIRE 目标"
            answer = "按最近 6 个月均值测算，你的 FIRE 目标约 ¥\(Money.plain(input.fireNumber))，\(fireText)；60 个月后预计净资产 ¥\(Money.plain(sim.finalNetWorth))，平均月结余 ¥\(Money.plain(input.monthlySurplus))。可以先稳定提高结余率，再用长期规划页跑不同情景。"
            evidenceTxs = data.transactions.filter { $0.ym == ym && $0.type == .expense }
            confidence = 0.84
            followUps = ["预算还剩多少？", "我的储蓄率健康吗？", "本月最大分类是什么？"]
        } else if q.contains("净资产") || q.contains("资产") || q.contains("负债") {
            answer = "当前净资产 ¥\(Money.plain(nw.net))：资产 ¥\(Money.plain(nw.assets))，负债 ¥\(Money.plain(nw.debts))，共 \(data.accounts.count) 个账户。若信用卡负债偏高，优先保持每月固定还款再考虑新增投资。"
            evidenceTxs = data.transactions
            confidence = 0.9
            followUps = ["帮我做长期规划", "本月预算还剩多少？", "本月最大分类是什么？"]
        } else if q.contains("最大") || q.contains("最多") || q.contains("分类") || q.contains("花在") || q.contains("钱花") {
            let top = stats.topThree.isEmpty ? "本月还没有支出记录" : stats.topThree.map { "\($0.name) ¥\(Money.plain($0.amount))" }.joined(separator: "、")
            answer = "本月（\(ym)）支出 ¥\(Money.plain(stats.expense))，最大分类是「\(stats.topCategory)」¥\(Money.plain(stats.topAmount))。前三分类：\(top)。想省钱可以先从最大分类设一个更细的预算。"
            evidenceTxs = data.transactions.filter { $0.ym == ym && $0.type == .expense }
            confidence = 0.89
            followUps = ["本月预算还剩多少？", "我的储蓄率健康吗？", "最近有哪些大额支出？"]
        } else {
            let prev = monthStats(ym: previousYM(now), data: data)
            let overText = budget.over.isEmpty ? "预算暂时没超支" : "注意「\(budget.over[0].name)」已超预算 ¥\(Money.plain(budget.over[0].spent - budget.over[0].budget))"
            answer = "本月（\(ym)）支出 ¥\(Money.plain(stats.expense))、收入 ¥\(Money.plain(stats.income))、结余 ¥\(Money.plain(stats.balance))；最大分类是「\(stats.topCategory)」¥\(Money.plain(stats.topAmount))。上月支出 ¥\(Money.plain(prev.expense))，\(overText)。当前净资产 ¥\(Money.plain(nw.net))。"
            evidenceTxs = data.transactions.filter { $0.ym == ym }
            confidence = 0.8
        }

        if evidenceTxs.isEmpty { evidenceTxs = Array(data.transactions.prefix(5)) }
        if question.isEmpty {
            answer = "你可以问我：本月花了多少、预算还剩多少、最大分类是什么、储蓄率如何，或者让我帮你看长期规划。"
            confidence = 0.5
        }
        return DirectorAnswerV8(
            question: question, answer: answer,
            evidence: evidence(from: evidenceTxs, data: data, limit: 5),
            engine: .localRules, confidence: confidence,
            followUps: followUps, generatedAt: now
        )
    }
}

enum AIFinanceDirectorV8 {
    static func availability() -> DirectorAvailabilityV8 {
        if #available(iOS 26.0, *) {
            #if canImport(FoundationModels)
            switch SystemLanguageModel.default.availability {
            case .available: return .appleIntelligence
            case .unavailable(let reason):
                switch reason {
                case .deviceNotEligible: return .deviceNotEligible
                case .appleIntelligenceNotEnabled: return .appleIntelligenceOff
                case .modelNotReady: return .modelNotReady
                @unknown default: return .unknown
                }
            @unknown default: return .unknown
            }
            #else
            return .ios26Required
            #endif
        }
        return .ios26Required
    }

    static func ask(question: String, data: LedgerData, now: Date = Date()) async -> DirectorAnswerV8 {
        let fallback = LocalDirectorEngineV8.analyze(question: question, data: data, now: now)
        guard availability() == .appleIntelligence else { return fallback }
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            do {
                let text = try await AppleFoundationDirectorV8.generate(question: question, data: data, now: now)
                let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleaned.isEmpty else { return fallback }
                var result = fallback
                result.answer = cleaned
                result.engine = .appleOnDevice
                result.confidence = max(fallback.confidence, 0.9)
                return result
            } catch {
                return fallback
            }
        }
        #endif
        return fallback
    }

    static func shareText(_ answer: DirectorAnswerV8) -> String {
        var lines = ["Ledger 财务总监 · \(answer.engine.rawValue)", "问：\(answer.question)", "答：\(answer.answer)"]
        if !answer.evidence.isEmpty {
            lines.append("引用账单：")
            for e in answer.evidence { lines.append("· \(e.date) \(e.kind) ¥\(Money.plain(e.amount)) \(e.categoryName) \(e.note)") }
        }
        return lines.joined(separator: "\n")
    }
}