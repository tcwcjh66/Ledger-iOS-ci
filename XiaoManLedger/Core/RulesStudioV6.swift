import Foundation

// MARK: - v6.0 规则引擎 4.0：冲突检测、优先级解释、商户别名合并、订阅涨价提醒（复用 3.x 自动化规则模型）

struct RuleConflictV6: Identifiable, Equatable, Sendable {
    var id: String
    var higherPriorityRuleId: String
    var lowerPriorityRuleId: String
    var higherPriorityName: String
    var lowerPriorityName: String
    var fieldTitle: String
    var message: String
}

struct RuleExplanationV6: Identifiable, Equatable, Sendable {
    var id: String
    var ruleId: String
    var priority: Int
    var estimatedHits: Int
    var actions: [String]
    var conditionText: String
    var summary: String
}

struct MerchantAliasGroupV6: Identifiable, Equatable, Sendable {
    var id: String
    var canonical: String
    var variants: [String]
    var totalCount: Int
    var suggestion: String
}

struct MerchantAliasBookV6: Codable, Equatable, Sendable {
    var canonical: String
    var aliases: [String]
}

enum RulesStudioV6 {

    static func conditionText(_ rule: AutomationRule) -> String {
        let r = AutomationRuleEngine.normalized(rule)
        var parts: [String] = []
        switch r.field {
        case .merchant: parts.append("备注包含「\(r.keyword.isEmpty ? "任意" : r.keyword)」")
        case .category: parts.append("分类是「\(r.keyword)」")
        case .account: parts.append("账户是「\(r.keyword)」")
        case .amountRange: break
        }
        if r.minAmount > 0 { parts.append("金额 ≥ \(Money.symbol(r.minAmount))") }
        if r.maxAmount > 0 { parts.append("金额 ≤ \(Money.symbol(r.maxAmount))") }
        if parts.isEmpty { parts.append("任意支出") }
        return parts.joined(separator: " 且 ")
    }

    static func actionTexts(_ rule: AutomationRule, data: LedgerData) -> [String] {
        var out: [String] = []
        if let cid = rule.actionCategoryId, !cid.isEmpty {
            out.append("分类 → \(data.categoryName(cid))")
        }
        if let aid = rule.actionAccountId, !aid.isEmpty {
            out.append("账户 → \(data.accountName(aid))")
        }
        if let tag = rule.actionTag, !tag.isEmpty {
            out.append("追加 #\(tag)")
        }
        return out
    }

    /// 检查同条件、不同动作的规则冲突；列表越靠前优先级越高
    static func conflicts(rules: [AutomationRule]) -> [RuleConflictV6] {
        var out: [RuleConflictV6] = []
        let enabled = rules.enumerated().filter { $0.element.enabled }
        for i in 0..<enabled.count {
            for j in (i + 1)..<enabled.count {
                let a = enabled[i].element
                let b = enabled[j].element
                guard sameCondition(a, b) else { continue }
                let catConflict = a.actionCategoryId != nil && b.actionCategoryId != nil && a.actionCategoryId != b.actionCategoryId
                let accConflict = a.actionAccountId != nil && b.actionAccountId != nil && a.actionAccountId != b.actionAccountId
                let tagConflict = a.actionTag != nil && b.actionTag != nil && a.actionTag != b.actionTag
                if catConflict || accConflict || tagConflict {
                    let detail: String
                    if catConflict { detail = "分类动作会由「\(a.name)」先命中，后面的「\(b.name)」不会生效" }
                    else if accConflict { detail = "账户动作会由「\(a.name)」先命中，后面的「\(b.name)」不会生效" }
                    else { detail = "标签动作会由「\(a.name)」先命中，后面的「\(b.name)」不会生效" }
                    out.append(RuleConflictV6(
                        id: "\(a.id)-\(b.id)", higherPriorityRuleId: a.id, lowerPriorityRuleId: b.id,
                        higherPriorityName: a.name, lowerPriorityName: b.name,
                        fieldTitle: a.field.title,
                        message: detail + "；建议合并规则或调整优先级。"
                    ))
                }
            }
        }
        return out
    }

    static func sameCondition(_ a: AutomationRule, _ b: AutomationRule) -> Bool {
        let x = AutomationRuleEngine.normalized(a)
        let y = AutomationRuleEngine.normalized(b)
        guard x.field == y.field else { return false }
        if x.field == .amountRange {
            return rangesOverlap(x, y)
        }
        return x.keyword.lowercased() == y.keyword.lowercased()
    }

    private static func rangesOverlap(_ a: AutomationRule, _ b: AutomationRule) -> Bool {
        let aLow = a.minAmount > 0 ? a.minAmount : 0
        let aHigh = a.maxAmount > 0 ? a.maxAmount : Double.greatestFiniteMagnitude
        let bLow = b.minAmount > 0 ? b.minAmount : 0
        let bHigh = b.maxAmount > 0 ? b.maxAmount : Double.greatestFiniteMagnitude
        return aLow <= bHigh && bLow <= aHigh
    }

    static func explain(rules: [AutomationRule], data: LedgerData) -> [RuleExplanationV6] {
        rules.enumerated().map { idx, rule in
            let hits = data.transactions.filter { tx in
                tx.type == .expense && tx.goalId == nil && AutomationRuleEngine.matches(rule, amount: tx.amount, note: tx.note, categoryId: tx.categoryId, accountId: tx.accountId)
            }.count
            let actions = actionTexts(rule, data: data)
            let cond = conditionText(rule)
            let stateText = rule.enabled ? "启用" : "已停用"
            return RuleExplanationV6(
                id: rule.id, ruleId: rule.id, priority: idx + 1, estimatedHits: hits,
                actions: actions, conditionText: cond,
                summary: "优先级 #\(idx + 1) · \(stateText) · 条件：\(cond) → \(actions.isEmpty ? "无动作" : actions.joined(separator: "，")) · 历史命中约 \(hits) 笔"
            )
        }
    }

    static func subscriptionRises(txs: [Tx], limit: Int = 6) -> [PriceWatchAlert] {
        SubscriptionPriceWatch.alerts(txs: txs, limit: limit)
    }

    static func merchantKey(_ note: String) -> String {
        SubscriptionPriceWatch.merchantKey(note)
    }

    /// 把备注里的别名替换成统一商户名（长别名优先，避免部分覆盖）
    static func applyAliases(note: String, books: [MerchantAliasBookV6]) -> String {
        var out = note
        for book in books {
            let pairs = book.aliases.filter { !$0.isEmpty }.sorted { $0.count > $1.count }
            for alias in pairs where out.localizedCaseInsensitiveContains(alias) {
                out = out.replacingOccurrences(of: alias, with: book.canonical, options: .caseInsensitive)
            }
        }
        return out
    }

    /// 从历史支出里发现疑似同一商户的别名（前缀包含关系），给出合并建议
    static func aliasSuggestions(txs: [Tx], limit: Int = 6) -> [MerchantAliasGroupV6] {
        var counts: [String: Int] = [:]
        var samples: [String: String] = [:]
        for tx in txs where tx.type == .expense && tx.goalId == nil {
            let raw = tx.note.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty else { continue }
            let key = merchantKey(raw)
            guard key.count >= 2 else { continue }
            counts[key, default: 0] += 1
            if samples[key] == nil { samples[key] = raw }
        }
        let keys = counts.keys.sorted { (counts[$0] ?? 0) > (counts[$1] ?? 0) }
        var used = Set<String>()
        var groups: [MerchantAliasGroupV6] = []
        for key in keys where !used.contains(key) {
            let variants = keys.filter { other in
                other != key && !used.contains(other) && other.count >= 2 && (other.contains(key) || key.contains(other))
            }
            guard !variants.isEmpty else { continue }
            var all = [key] + variants
            all.sort { $0.count < $1.count }
            let canonical = all.first ?? key
            let total = all.reduce(0) { $0 + (counts[$1] ?? 0) }
            used.insert(key)
            variants.forEach { used.insert($0) }
            groups.append(MerchantAliasGroupV6(
                id: canonical, canonical: canonical, variants: all.filter { $0 != canonical },
                totalCount: total,
                suggestion: "建议把 \(all.joined(separator: " / ")) 合并为「\(canonical)」，合并后可统一分类与统计（历史 \(total) 笔）。"
            ))
            if groups.count >= limit { break }
        }
        return groups.sorted { $0.totalCount > $1.totalCount }
    }

    static func renameNotes(data: LedgerData, books: [MerchantAliasBookV6]) -> (data: LedgerData, changed: Int) {
        var out = data
        var changed = 0
        for i in out.transactions.indices {
            let old = out.transactions[i].note
            let new = applyAliases(note: old, books: books)
            if new != old {
                out.transactions[i].note = new
                changed += 1
            }
        }
        return (out, changed)
    }
}