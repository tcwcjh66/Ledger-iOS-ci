import Foundation

// MARK: - v3.8 自动规则 3.0：优先级排序、试运行沙盒、应用到历史、撤销与解释日志（纯 Foundation）

struct RuleSandboxItem: Identifiable, Equatable, Sendable {
    var id: String { txID }
    var txID: String
    var dateKey: String
    var note: String
    var amount: Double
    var originalCategoryId: String?
    var newCategoryId: String?
    var originalAccountId: String
    var newAccountId: String
    var addedTag: String?
    var ruleIDs: [String]
    var ruleNames: [String]
    var explanation: String
    var changed: Bool
}

struct RuleSandboxReport: Equatable, Sendable {
    var items: [RuleSandboxItem] = []
    var scanned: Int = 0
    var affected: Int = 0
    var unchanged: Int = 0
    var hitCounts: [String: Int] = [:]
    var summary: String {
        if scanned == 0 { return "当前账本还没有可应用的支出流水" }
        if affected == 0 { return "扫描 \(scanned) 笔支出，没有流水会被改动" }
        return "扫描 \(scanned) 笔支出，\(affected) 笔会变化，\(unchanged) 笔已符合规则"
    }
}

struct RuleApplyResultV3: Equatable, Sendable {
    var applied: Bool = false
    var changedCount: Int = 0
    var before: [Tx] = []
    var report: RuleSandboxReport = RuleSandboxReport()
}

enum RulePriorityEngine {
    /// direction = -1 上移（优先级更高，先匹配），+1 下移
    static func move(rules: [AutomationRule], id: String, direction: Int) -> [AutomationRule] {
        guard let idx = rules.firstIndex(where: { $0.id == id }) else { return rules }
        let target = idx + direction
        guard target >= 0, target < rules.count else { return rules }
        var out = rules
        out.swapAt(idx, target)
        return out
    }

    static func setPriority(rules: [AutomationRule], id: String, to newIndex: Int) -> [AutomationRule] {
        guard let idx = rules.firstIndex(where: { $0.id == id }) else { return rules }
        let clamped = max(0, min(rules.count - 1, newIndex))
        guard clamped != idx else { return rules }
        var out = rules
        let item = out.remove(at: idx)
        out.insert(item, at: clamped)
        return out
    }
}

enum RuleSandboxEngine {

    /// 计算某条目应用规则后的结果；只返回合法且非空的动作
    private static func outcome(for tx: Tx, rules: [AutomationRule], data: LedgerData) -> RuleApplication {
        guard tx.type == .expense, tx.goalId == nil else { return RuleApplication(note: tx.note) }
        let applied = AutomationRuleEngine.apply(rules: rules, type: .expense, amount: tx.amount, note: tx.note, categoryId: tx.categoryId, accountId: tx.accountId)
        var out = applied
        if let cid = out.categoryId, !data.categories.contains(where: { $0.id == cid && $0.type == .expense }) { out.categoryId = nil }
        if let aid = out.accountId, !data.accounts.contains(where: { $0.id == aid && $0.id != Vault.id }) { out.accountId = nil }
        return out
    }

    /// 试运行：只读，不改账本
    static func preview(rules: [AutomationRule], data: LedgerData, limit: Int = 200) -> RuleSandboxReport {
        var report = RuleSandboxReport()
        let names = Dictionary(uniqueKeysWithValues: rules.map { ($0.id, $0.name) })
        let expenses = data.transactions.filter { $0.type == .expense && $0.goalId == nil }
        report.scanned = expenses.count
        for tx in expenses.sorted(by: { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }) {
            let out = outcome(for: tx, rules: rules, data: data)
            guard out.applied else { continue }
            let newCat = out.categoryId ?? tx.categoryId
            let newAcc = out.accountId ?? tx.accountId
            let newNote = out.note
            let changed = newCat != tx.categoryId || newAcc != tx.accountId || newNote != tx.note
            for rid in out.ruleIDs { report.hitCounts[rid, default: 0] += 1 }
            if changed {
                report.affected += 1
                if report.items.count < limit {
                    let parts = out.ruleIDs.compactMap { names[$0] }.map { "「\($0)」" }.joined(separator: " → ")
                    let oldCat = data.category(tx.categoryId)?.name ?? "无"
                    let newCatName = data.category(newCat)?.name ?? oldCat
                    let oldAcc = data.accounts.first(where: { $0.id == tx.accountId })?.name ?? tx.accountId
                    let newAccName = data.accounts.first(where: { $0.id == newAcc })?.name ?? oldAcc
                    var exp = "命中规则 \(parts)"
                    if newCat != tx.categoryId { exp += " · 分类 \(oldCat) → \(newCatName)" }
                    if newAcc != tx.accountId { exp += " · 账户 \(oldAcc) → \(newAccName)" }
                    if newNote != tx.note { exp += " · 备注追加标签" }
                    report.items.append(RuleSandboxItem(txID: tx.id, dateKey: tx.date, note: tx.note, amount: tx.amount,
                                                        originalCategoryId: tx.categoryId, newCategoryId: newCat,
                                                        originalAccountId: tx.accountId, newAccountId: newAcc,
                                                        addedTag: out.tag, ruleIDs: out.ruleIDs,
                                                        ruleNames: out.ruleIDs.compactMap { names[$0] },
                                                        explanation: exp, changed: true))
                }
            } else {
                report.unchanged += 1
            }
        }
        return report
    }

    /// 把规则批量应用到全部历史支出；返回修改后的 LedgerData 与撤销快照
    static func applyToHistory(rules: [AutomationRule], data: LedgerData) -> (data: LedgerData, result: RuleApplyResultV3) {
        let report = preview(rules: rules, data: data)
        var out = data
        var changed = 0
        let before = data.transactions
        guard report.affected > 0 else {
            return (out, RuleApplyResultV3(applied: false, changedCount: 0, before: before, report: report))
        }
        for i in out.transactions.indices {
            var tx = out.transactions[i]
            guard tx.type == .expense, tx.goalId == nil else { continue }
            let res = outcome(for: tx, rules: rules, data: data)
            guard res.applied else { continue }
            let oldCat = tx.categoryId, oldAcc = tx.accountId, oldNote = tx.note
            // 只有确有变化才计数
            if let cid = res.categoryId { tx.categoryId = cid }
            if let aid = res.accountId { tx.accountId = aid }
            tx.note = res.note
            if tx.categoryId != oldCat || tx.accountId != oldAcc || tx.note != oldNote {
                out.transactions[i] = tx
                changed += 1
            }
        }
        return (out, RuleApplyResultV3(applied: true, changedCount: changed, before: before, report: report))
    }

    /// 撤销：把事务列表恢复为 before（只替换 transactions，不动其它数据）
    static func undo(data: LedgerData, before: [Tx]) -> LedgerData {
        var out = data
        out.transactions = before
        return out
    }
}
