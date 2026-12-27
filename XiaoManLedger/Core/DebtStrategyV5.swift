import Foundation

// MARK: - v5.0 债务策略 2.0：雪球法 / 雪崩法 / 提前还款模拟 / 真实年化

enum DebtStrategyMethod: String, CaseIterable, Identifiable, Sendable {
    case snowball
    case avalanche

    var id: String { rawValue }
    var title: String { self == .snowball ? "雪球法" : "雪崩法" }
    var emoji: String { self == .snowball ? "⛄️" : "🏔️" }
    var subtitle: String {
        self == .snowball ? "先还清最小的一笔，快速获得成就感" : "优先偿还年化利率最高的一笔，利息最省"
    }
}

struct DebtStrategyItem: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var originalBalance: Double
    var aprPercent: Double
    var minimumPayment: Double
    var payoffMonth: Int
    var interestPaid: Double
    var order: Int
    var isHighRate: Bool
}

struct DebtStrategyPlan: Equatable, Sendable {
    var method: DebtStrategyMethod
    var monthlyBudget: Double
    var totalBalance: Double
    var totalMinimum: Double
    var monthsToDebtFree: Int
    var totalInterest: Double
    var totalPaid: Double
    var debtFreeDateKey: String
    var items: [DebtStrategyItem]
    var feasible: Bool
    var note: String
}

enum DebtStrategyEngine {

    static func plan(debts: [Debt], meta: [String: DebtMeta], monthlyBudget: Double,
                     now: Date = Date(), method: DebtStrategyMethod = .avalanche) -> DebtStrategyPlan {
        let active = debts.filter { $0.direction == .borrow && $0.remaining > 0.005 }
        let totalBalance = Money.round2(active.reduce(0) { $0 + $1.remaining })
        guard !active.isEmpty else {
            return DebtStrategyPlan(method: method, monthlyBudget: monthlyBudget, totalBalance: 0, totalMinimum: 0,
                                    monthsToDebtFree: 0, totalInterest: 0, totalPaid: 0,
                                    debtFreeDateKey: DateKey.key(from: now), items: [], feasible: true,
                                    note: "当前没有需要偿还的欠款，保持住！")
        }

        struct Working {
            var id: String
            var name: String
            var balance: Double
            var apr: Double
            var minimum: Double
            var interest: Double = 0
            var payoffMonth: Int = 0
        }

        var working: [Working] = active.map { debt in
            let m = meta[debt.id] ?? DebtMeta()
            let minPay = m.minimumPayment ?? max(20, Money.round2(debt.remaining * 0.05))
            return Working(id: debt.id, name: debt.counterparty, balance: debt.remaining,
                           apr: max(0, m.aprPercent), minimum: min(minPay, debt.remaining))
        }
        let totalMinimum = Money.round2(working.reduce(0) { $0 + $1.minimum })
        let budget = monthlyBudget > 0 ? monthlyBudget : totalMinimum

        // 排序：决定“额外还款”优先砸向谁
        func priority(_ list: [Working]) -> [Working] {
            switch method {
            case .snowball:
                return list.sorted { ($0.balance, -$0.apr) < ($1.balance, -$1.apr) }
            case .avalanche:
                return list.sorted { ($0.apr, $0.balance) > ($1.apr, $1.balance) }
            }
        }

        if budget + 0.005 < totalMinimum {
            let items = priority(working).enumerated().map { idx, w in
                DebtStrategyItem(id: w.id, name: w.name, originalBalance: Money.round2(w.balance), aprPercent: w.apr,
                                 minimumPayment: Money.round2(w.minimum), payoffMonth: 0, interestPaid: 0, order: idx + 1,
                                 isHighRate: w.apr >= 15)
            }
            return DebtStrategyPlan(method: method, monthlyBudget: Money.round2(budget), totalBalance: totalBalance,
                                    totalMinimum: totalMinimum, monthsToDebtFree: 0, totalInterest: 0, totalPaid: 0,
                                    debtFreeDateKey: DateKey.key(from: now), items: items, feasible: false,
                                    note: "每月可还 \(Money.symbol(budget)) 小于最低还款合计 \(Money.symbol(totalMinimum))，请提高月供或先与债权人协商。")
        }

        var months = 0
        let maxMonths = 600
        // 先确定初始优先级顺序（用于展示）
        let initialOrder = priority(working).map { $0.id }
        var guardCounter = 0
        while working.contains(where: { $0.balance > 0.005 }) && months < maxMonths {
            months += 1
            guardCounter += 1
            if guardCounter > 1000 { break }
            // 1) 计息
            for i in working.indices where working[i].balance > 0.005 {
                let interest = working[i].balance * working[i].apr / 100.0 / 12.0
                working[i].balance += interest
                working[i].interest += interest
            }
            // 2) 最低还款
            var remainingBudget = budget
            for i in working.indices where working[i].balance > 0.005 {
                let pay = min(working[i].balance, min(working[i].minimum, remainingBudget))
                working[i].balance -= pay
                remainingBudget -= pay
                if working[i].balance <= 0.005 {
                    working[i].balance = 0
                    if working[i].payoffMonth == 0 { working[i].payoffMonth = months }
                }
            }
            // 3) 额外还款按策略砸向第一笔未还清的债，溢出继续下一笔
            if remainingBudget > 0.005 {
                let ordered = priority(working).filter { $0.balance > 0.005 }
                for target in ordered {
                    if remainingBudget <= 0.005 { break }
                    guard let idx = working.firstIndex(where: { $0.id == target.id }), working[idx].balance > 0.005 else { continue }
                    let pay = min(working[idx].balance, remainingBudget)
                    working[idx].balance -= pay
                    remainingBudget -= pay
                    if working[idx].balance <= 0.005 {
                        working[idx].balance = 0
                        if working[idx].payoffMonth == 0 { working[idx].payoffMonth = months }
                    }
                }
            }
        }

        let stillOwed = working.contains { $0.balance > 0.25 }
        let totalInterest = Money.round2(working.reduce(0) { $0 + $1.interest })
        let totalPaid = Money.round2(totalBalance + totalInterest)
        let orderedFinal = initialOrder.compactMap { id in working.first { $0.id == id } }
        let items = orderedFinal.enumerated().map { idx, w in
            DebtStrategyItem(id: w.id, name: w.name, originalBalance: Money.round2(active.first { $0.id == w.id }?.remaining ?? 0),
                             aprPercent: w.apr, minimumPayment: Money.round2(active.first { $0.id == w.id }.flatMap { meta[$0.id]?.minimumPayment } ?? max(20, Money.round2((active.first { $0.id == w.id }?.remaining ?? 0) * 0.05))),
                             payoffMonth: w.payoffMonth, interestPaid: Money.round2(w.interest), order: idx + 1,
                             isHighRate: w.apr >= 15)
        }
        let cal = Calendar(identifier: .gregorian)
        let date = cal.date(byAdding: .month, value: stillOwed ? maxMonths : months, to: now) ?? now
        let freeKey = DateKey.key(from: date)
        let note: String
        if stillOwed {
            note = "按当前月供 50 年仍无法还清，建议提高月供或降低利率。"
        } else if method == .avalanche {
            note = "雪崩法优先处理高息债务，总利息 \(Money.symbol(totalInterest))，预计 \(months) 个月还清。"
        } else {
            note = "雪球法先清小额债务，总利息 \(Money.symbol(totalInterest))，预计 \(months) 个月还清。"
        }
        return DebtStrategyPlan(method: method, monthlyBudget: Money.round2(budget), totalBalance: totalBalance,
                                totalMinimum: totalMinimum, monthsToDebtFree: stillOwed ? 0 : months, totalInterest: totalInterest,
                                totalPaid: totalPaid, debtFreeDateKey: freeKey, items: items, feasible: !stillOwed, note: note)
    }

    /// 简单对比：同一组债务，雪球法 vs 雪崩法的利息差
    static func compare(debts: [Debt], meta: [String: DebtMeta], monthlyBudget: Double, now: Date = Date()) -> (snowball: DebtStrategyPlan, avalanche: DebtStrategyPlan) {
        (plan(debts: debts, meta: meta, monthlyBudget: monthlyBudget, now: now, method: .snowball),
         plan(debts: debts, meta: meta, monthlyBudget: monthlyBudget, now: now, method: .avalanche))
    }

    /// 提前还款模拟：一次性提前还 `extra` 元，能省多少利息、提前几个月还清
    static func simulatePrepay(debts: [Debt], meta: [String: DebtMeta], monthlyBudget: Double, extra: Double,
                               now: Date = Date(), method: DebtStrategyMethod = .avalanche) -> (base: DebtStrategyPlan, after: DebtStrategyPlan, interestSaved: Double, monthsSaved: Int) {
        let base = plan(debts: debts, meta: meta, monthlyBudget: monthlyBudget, now: now, method: method)
        var adjusted = debts
        var left = max(0, extra)
        let sorted = adjusted.enumerated().filter { $0.element.direction == .borrow && $0.element.remaining > 0 }.sorted { a, b in
            let ma = meta[a.element.id]?.aprPercent ?? 0
            let mb = meta[b.element.id]?.aprPercent ?? 0
            return ma > mb
        }
        for (idx, debt) in sorted where left > 0.005 {
            let pay = min(debt.remaining, left)
            adjusted[idx].paid = Money.round2(adjusted[idx].paid + pay)
            left -= pay
        }
        let after = plan(debts: adjusted, meta: meta, monthlyBudget: monthlyBudget, now: now, method: method)
        let saved = base.feasible && after.feasible ? Money.round2(max(0, base.totalInterest - after.totalInterest)) : 0
        let monthsSaved = base.feasible && after.feasible ? max(0, base.monthsToDebtFree - after.monthsToDebtFree) : 0
        return (base, after, saved, monthsSaved)
    }

    /// 真实年化 APR（复利口径）：月费率 -> 年化
    static func aprFromMonthlyFee(_ monthlyRatePercent: Double) -> Double {
        let r = max(0, monthlyRatePercent) / 100.0
        return Money.round2((pow(1 + r, 12) - 1) * 100)
    }
}