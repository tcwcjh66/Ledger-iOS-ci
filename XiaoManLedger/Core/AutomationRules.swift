import Foundation

// MARK: - v3.6 可视化自动规则 2.0 / 退款自动配对 / 订阅涨价提醒（纯 Foundation）

enum RuleMatchField: String, Codable, CaseIterable, Hashable, Sendable {
    case merchant, amountRange, category, account

    var title: String {
        switch self {
        case .merchant: return "商户 / 备注包含"
        case .amountRange: return "金额范围"
        case .category: return "当前分类是"
        case .account: return "当前账户是"
        }
    }

    var icon: String {
        switch self {
        case .merchant: return "🏪"
        case .amountRange: return "💰"
        case .category: return "🏷️"
        case .account: return "💳"
        }
    }
}

/// 一条自动记账规则：支出保存 / 导入时匹配，自动改分类、账户并追加 #标签
struct AutomationRule: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var enabled: Bool
    var field: RuleMatchField
    /// merchant = 关键词；category / account = 分类 / 账户 id；amountRange 不使用
    var keyword: String
    /// 金额下限 / 上限；0 表示不限制
    var minAmount: Double
    var maxAmount: Double
    var actionCategoryId: String?
    var actionAccountId: String?
    var actionTag: String?
    var createdAt: Date

    init(id: String = "", name: String = "", enabled: Bool = true, field: RuleMatchField = .merchant,
         keyword: String = "", minAmount: Double = 0, maxAmount: Double = 0,
         actionCategoryId: String? = nil, actionAccountId: String? = nil, actionTag: String? = nil,
         createdAt: Date = Date()) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.field = field
        self.keyword = keyword
        self.minAmount = minAmount
        self.maxAmount = maxAmount
        self.actionCategoryId = actionCategoryId
        self.actionAccountId = actionAccountId
        self.actionTag = actionTag
        self.createdAt = createdAt
    }
}

struct RuleApplication: Equatable, Sendable {
    var ruleIDs: [String] = []
    var categoryId: String? = nil
    var accountId: String? = nil
    var tag: String? = nil
    var note: String = ""
    var applied: Bool { !ruleIDs.isEmpty }
}

enum AutomationRuleEngine {

    static func normalized(_ r: AutomationRule) -> AutomationRule {
        var x = r
        x.name = r.name.trimmingCharacters(in: .whitespacesAndNewlines)
        x.keyword = r.keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        if let tag = r.actionTag {
            let clean = tag.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
            x.actionTag = clean.isEmpty ? nil : clean
        }
        return x
    }

    /// 返回错误文案；nil 表示合法
    static func validate(_ r: AutomationRule) -> String? {
        let x = normalized(r)
        guard !x.name.isEmpty else { return "给规则起个名字吧" }
        guard x.minAmount.isFinite, x.maxAmount.isFinite, x.minAmount >= 0, x.maxAmount >= 0 else { return "金额范围不能为负数" }
        if x.maxAmount > 0, x.minAmount > x.maxAmount { return "金额下限不能大于上限" }
        if x.field == .merchant || x.field == .category || x.field == .account {
            guard !x.keyword.isEmpty else { return "请填写要匹配的商户关键词 / 分类 / 账户" }
        }
        if x.field == .amountRange, x.minAmount <= 0, x.maxAmount <= 0 { return "金额范围至少填一个上限或下限" }
        guard x.actionCategoryId != nil || x.actionAccountId != nil || x.actionTag != nil else { return "至少选择一个自动动作（改分类 / 改账户 / 加标签）" }
        return nil
    }

    static func matches(_ rule: AutomationRule, amount: Double, note: String, categoryId: String?, accountId: String?) -> Bool {
        guard rule.enabled else { return false }
        if rule.minAmount > 0, amount < rule.minAmount { return false }
        if rule.maxAmount > 0, amount > rule.maxAmount { return false }
        switch rule.field {
        case .merchant:
            let kw = rule.keyword.trimmingCharacters(in: .whitespacesAndNewlines)
            return kw.isEmpty ? true : note.localizedCaseInsensitiveContains(kw)
        case .amountRange:
            return true
        case .category:
            return categoryId == rule.keyword
        case .account:
            return accountId == rule.keyword
        }
    }

    /// 只对支出生效：按顺序匹配启用的规则，第一个非空动作生效，命中规则 id 全部记录
    static func apply(rules: [AutomationRule], type: TxType, amount: Double, note: String,
                      categoryId: String?, accountId: String?) -> RuleApplication {
        var out = RuleApplication(note: note)
        guard type == .expense else { return out }
        for raw in rules {
            let r = normalized(raw)
            guard matches(r, amount: amount, note: note, categoryId: categoryId, accountId: accountId) else { continue }
            out.ruleIDs.append(r.id)
            if out.categoryId == nil, let c = r.actionCategoryId, !c.isEmpty { out.categoryId = c }
            if out.accountId == nil, let a = r.actionAccountId, !a.isEmpty { out.accountId = a }
            if out.tag == nil, let t = r.actionTag, !t.isEmpty { out.tag = t }
        }
        if let tag = out.tag, !tag.isEmpty, !out.note.contains("#\(tag)") {
            out.note = out.note.isEmpty ? "#\(tag)" : "\(out.note) #\(tag)"
        }
        return out
    }
}

enum AutomationRuleFileCodec {
    static func encode(_ rules: [AutomationRule]) -> Data {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? enc.encode(rules)) ?? Data()
    }

    static func decode(_ raw: Data) -> [AutomationRule] {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return (try? dec.decode([AutomationRule].self, from: raw)) ?? []
    }
}

// MARK: - 退款自动配对（支出与后续退款收入，同额 + 30 天内 + 备注关键词）

struct RefundMatch: Identifiable, Equatable, Sendable {
    var id: String { expense.id }
    var expense: Tx
    var refund: Tx
    var daysApart: Int
    /// 0...1，同商户关键词更高
    var confidence: Double
    var reason: String
}

enum RefundMatcher {

    static let refundKeywords = ["退款", "退回", "返还", "refund", "已退", "退票"]

    static func isRefundNote(_ note: String) -> Bool {
        let lower = note.lowercased()
        return refundKeywords.contains { lower.contains($0.lowercased()) }
    }

    private static func tokens(_ note: String) -> Set<String> {
        let stop: Set<String> = ["退款", "退回", "返还", "refund", "已退", "退票", "订单", "支付", "微信", "支付宝"]
        var s = note.lowercased()
        for w in stop { s = s.replacingOccurrences(of: w, with: " ") }
        let parts = s.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count >= 2 }
        return Set(parts)
    }

    static func daysBetween(_ a: String, _ b: String) -> Int? {
        guard DateKey.isValidKey(a), DateKey.isValidKey(b) else { return nil }
        let d1 = DateKey.date(from: a), d2 = DateKey.date(from: b)
        return abs(DateKey.calendar.dateComponents([.day], from: d1, to: d2).day ?? 0)
    }

    /// 返回未处理的退款候选（同一笔退款只配对一次，按相差天数升序、置信度降序）
    static func find(txs: [Tx], windowDays: Int = 30) -> [RefundMatch] {
        let expenses = txs.filter { $0.type == .expense && !$0.note.contains("#已退款") && $0.goalId == nil }
        let incomes = txs.filter { $0.type == .income && $0.goalId == nil }
        let refundIncomes = incomes.filter { isRefundNote($0.note) }
        var candidates: [RefundMatch] = []
        for inc in refundIncomes {
            for exp in expenses {
                guard exp.accountId == inc.accountId || exp.accountId != "" else { continue }
                guard abs(exp.amount - inc.amount) < 0.011 else { continue }
                guard exp.date <= inc.date, let days = daysBetween(exp.date, inc.date), days <= windowDays else { continue }
                let et = tokens(exp.note), it = tokens(inc.note)
                let overlap = !et.isEmpty && !it.isEmpty && !et.isDisjoint(with: it)
                let confidence = overlap ? 0.96 : 0.74
                let reason = overlap ? "同商户关键词 · 同额 · \(days) 天内" : "同额 · 同账户 · \(days) 天内"
                candidates.append(RefundMatch(expense: exp, refund: inc, daysApart: days, confidence: confidence, reason: reason))
            }
        }
        candidates.sort { ($0.daysApart, -$0.confidence) < ($1.daysApart, -$1.confidence) }
        var usedExp: Set<String> = [], usedInc: Set<String> = []
        var out: [RefundMatch] = []
        for c in candidates {
            guard !usedExp.contains(c.expense.id), !usedInc.contains(c.refund.id) else { continue }
            usedExp.insert(c.expense.id); usedInc.insert(c.refund.id)
            out.append(c)
        }
        return out
    }
}

// MARK: - 订阅 / 定期扣款涨价提醒

struct PriceWatchAlert: Identifiable, Equatable, Sendable {
    var id: String { "\(merchantKey)-\(latestDate)" }
    var merchantKey: String
    var previous: Double
    var latest: Double
    var deltaPercent: Double
    var previousDate: String
    var latestDate: String
    var message: String
}

enum SubscriptionPriceWatch {

    static func merchantKey(_ note: String) -> String {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        var out = ""
        for ch in trimmed where !ch.isNumber && !ch.isWhitespace && !ch.isPunctuation && !ch.isSymbol {
            out.append(ch)
        }
        if out.isEmpty { out = trimmed.components(separatedBy: .whitespaces).first ?? trimmed }
        return String(out.prefix(10))
    }

    /// 同一商户名连续两笔支出相隔 15–45 天，最新一笔比前一笔涨价 ≥5% 且 ≥¥1 时提醒
    static func alerts(txs: [Tx], limit: Int = 4) -> [PriceWatchAlert] {
        let expenses = txs.filter { $0.type == .expense && $0.goalId == nil && !$0.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        var groups: [String: [Tx]] = [:]
        for t in expenses {
            let key = merchantKey(t.note)
            guard key.count >= 2 else { continue }
            groups[key, default: []].append(t)
        }
        var out: [PriceWatchAlert] = []
        for (key, list) in groups {
            let sorted = list.sorted { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }
            guard sorted.count >= 2 else { continue }
            let prev = sorted[sorted.count - 2]
            let last = sorted[sorted.count - 1]
            guard let days = RefundMatcher.daysBetween(prev.date, last.date), days >= 15, days <= 45 else { continue }
            guard prev.amount > 0, last.amount >= prev.amount + 1, (last.amount - prev.amount) / prev.amount >= 0.05 else { continue }
            let pct = (last.amount - prev.amount) / prev.amount * 100
            out.append(PriceWatchAlert(
                merchantKey: key, previous: prev.amount, latest: last.amount, deltaPercent: pct,
                previousDate: prev.date, latestDate: last.date,
                message: "「\(key)」从 \(Money.symbol(prev.amount)) 涨到 \(Money.symbol(last.amount))（+\(String(format: "%.1f", pct))%），要不要看看能不能换套餐？"
            ))
        }
        return out.sorted { $0.deltaPercent > $1.deltaPercent }.prefix(limit).map { $0 }
    }
}
