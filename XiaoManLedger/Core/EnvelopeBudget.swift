import Foundation

// MARK: - v3.4 预算 2.0：50-30-20 自动分配 + 信封预算 + 结余滚动（纯 Foundation）

struct BudgetAllocation: Equatable, Sendable {
    var income: Double
    var needs: Double      // 50%
    var wants: Double      // 30%
    var savings: Double    // 20%
}

struct BudgetEnvelope: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var icon: String
    var colorHex: String
    var budget: Double
    var spent: Double
    var carryIn: Double

    var available: Double { Money.round2(budget + carryIn - spent) }
    var progress: Double { budget > 0 ? spent / budget : 0 }
    var isOver: Bool { available < 0 }
    var overspend: Double { max(0, Money.round2(-available)) }
    var surplus: Double { max(0, available) }
}

struct EnvelopeCarryFile: Codable, Equatable, Sendable {
    var carry: [String: Double] = [:]
    var lastYM: String = ""
}

enum EnvelopeBudgetEngine {

    static let needsRatio = 0.50
    static let wantsRatio = 0.30
    static let savingsRatio = 0.20

    static func allocate(income: Double) -> BudgetAllocation {
        let base = max(0, Money.round2(income))
        var needs = Money.round2(base * needsRatio)
        var wants = Money.round2(base * wantsRatio)
        var savings = Money.round2(base - needs - wants)
        if savings < 0 { savings = 0 }
        // 修正四舍五入误差
        let diff = Money.round2(base - needs - wants - savings)
        if diff != 0 { wants = Money.round2(wants + diff) }
        if needs < 0 { needs = 0 }
        return BudgetAllocation(income: base, needs: needs, wants: wants, savings: savings)
    }

    private static let needKeywords = ["房租", "房", "水电", "燃气", "物业", "交通", "地铁", "公交", "打车", "话费", "宽带", "医疗", "药", "学费", "教育", "书", "保险", "还款", "伙食", "餐", "食堂", "超市", "日用", "办公"]

    /// 粗略把分类分到「必要开支 / 想要开支」
    static func bucket(for name: String) -> String {
        needKeywords.contains { name.contains($0) } ? "need" : "want"
    }

    static func bucketTitle(_ id: String) -> String {
        switch id {
        case "need": return "必要开支 · 50%"
        case "want": return "想要开支 · 30%"
        default: return "储蓄投资 · 20%"
        }
    }

    /// 当前月的信封列表（仅含设置了月预算的支出分类）
    static func envelopes(categories: [LedgerCategory], carry: [String: Double], txs: [Tx], ym: String) -> [BudgetEnvelope] {
        var spentByCat: [String: Double] = [:]
        for t in txs where t.type == .expense && t.ym == ym {
            spentByCat[t.categoryId ?? "other", default: 0] += t.amount
        }
        return categories.filter { $0.type == .expense && $0.budget > 0 }.map { cat in
            BudgetEnvelope(id: cat.id, name: cat.name, icon: cat.icon, colorHex: cat.colorHex,
                           budget: Money.round2(cat.budget),
                           spent: Money.round2(spentByCat[cat.id] ?? 0),
                           carryIn: Money.round2(carry[cat.id] ?? 0))
        }
    }

    /// 上个月信封结余（只滚存正结余，透支不滚存）→ 作为本月可用额度
    static func rolloverCarry(categories: [LedgerCategory], previousCarry: [String: Double], txs: [Tx], prevYM: String) -> [String: Double] {
        var out: [String: Double] = [:]
        for e in envelopes(categories: categories, carry: previousCarry, txs: txs, ym: prevYM) {
            let left = e.available
            if left > 0 { out[e.id] = left }
        }
        return out
    }

    /// 超支调拨建议：从有结余的信封借一点给超支的信封
    static func rebalanceHints(envelopes: [BudgetEnvelope]) -> [String] {
        let overs = envelopes.filter { $0.isOver }.sorted { $0.overspend > $1.overspend }
        var pools = envelopes.filter { !$0.isOver && $0.surplus > 0 }.sorted { $0.surplus > $1.surplus }
        guard !overs.isEmpty, !pools.isEmpty else { return [] }
        var hints: [String] = []
        for o in overs {
            var need = o.overspend
            for i in pools.indices where need > 0 {
                let take = min(need, pools[i].surplus)
                if take <= 0 { continue }
                hints.append("「\(o.name)」超支 \(Money.symbol(o.overspend))：可从「\(pools[i].name)」结余借 \(Money.symbol(take))，调拨后本月仍可控。")
                pools[i] = BudgetEnvelope(id: pools[i].id, name: pools[i].name, icon: pools[i].icon, colorHex: pools[i].colorHex,
                                          budget: pools[i].budget, spent: pools[i].spent, carryIn: pools[i].carryIn - take)
                need = Money.round2(need - take)
            }
            if need > 0 {
                hints.append("「\(o.name)」还差 \(Money.symbol(need)) 没着落：后面几天少点外卖或从下月预算预先挪一点。")
            }
        }
        return hints
    }

    static func totalBudget(envelopes: [BudgetEnvelope]) -> Double {
        Money.round2(envelopes.reduce(0) { $0 + $1.budget })
    }

    static func totalAvailable(envelopes: [BudgetEnvelope]) -> Double {
        Money.round2(envelopes.reduce(0) { $0 + $1.available })
    }
}