import Foundation

// MARK: - v3.7 债务 2.0：雪球 / 雪崩还款计划（纯 Foundation，可单测）

enum DebtStrategy: String, Codable, CaseIterable, Sendable {
    case snowball, avalanche

    var title: String { self == .snowball ? "雪球法" : "雪崩法" }
    var subtitle: String { self == .snowball ? "先还清最小一笔，靠成就感坚持下去" : "先还最高利率，总利息最省" }
    var emoji: String { self == .snowball ? "⛄️" : "🏔️" }
}

struct DebtPlanInput: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var balance: Double
    var aprPercent: Double
    var minimumPayment: Double
    var dueDateKey: String? = nil
}

struct DebtPlanOrderItem: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var balance: Double
    var aprPercent: Double
    var payoffMonth: Int
    var interestPaid: Double
}

struct DebtPayoffPlan: Equatable, Sendable {
    var strategy: DebtStrategy
    var feasible: Bool
    var months: Int
    var totalInterest: Double
    var totalPaid: Double
    var monthlyPayment: Double
    var order: [DebtPlanOrderItem]
    var summary: String
}

enum DebtPlanner {

    static func defaultMinimum(_ balance: Double) -> Double {
        guard balance > 0 else { return 0 }
        return max(20, Money.round2(balance * 0.05))
    }

    static func inputs(from debts: [Debt], direction: DebtDirection = .borrow, aprs: [String: Double] = [:], minimums: [String: Double] = [:]) -> [DebtPlanInput] {
        debts.filter { !$0.settled && $0.direction == direction }.map { d in
            let name = d.counterparty.trimmingCharacters(in: .whitespacesAndNewlines)
            return DebtPlanInput(id: d.id, name: name.isEmpty ? (d.direction == .borrow ? "欠款" : "应收") : name,
                                 balance: d.remaining, aprPercent: max(0, aprs[d.id] ?? 0),
                                 minimumPayment: max(0, minimums[d.id] ?? defaultMinimum(d.remaining)),
                                 dueDateKey: d.dueDateKey)
        }
    }

    /// 所有债务按「每月固定总还款额」模拟；还清一笔后，它的最低还款自动滚到下一笔（债务滚雪球）
    static func plan(debts: [DebtPlanInput], monthlyBudget: Double, strategy: DebtStrategy) -> DebtPayoffPlan {
        let clean = debts.filter { $0.balance > 0.005 }.map { d -> DebtPlanInput in
            var x = d
            x.balance = Money.round2(d.balance)
            x.aprPercent = max(0, min(100, d.aprPercent))
            x.minimumPayment = min(x.balance, max(0, Money.round2(d.minimumPayment > 0 ? d.minimumPayment : defaultMinimum(x.balance))))
            return x
        }
        guard !clean.isEmpty else {
            return DebtPayoffPlan(strategy: strategy, feasible: true, months: 0, totalInterest: 0, totalPaid: 0,
                                  monthlyPayment: 0, order: [], summary: "还没有未结清的债务，继续保持 ✓")
        }
        let totalMin = Money.round2(clean.reduce(0) { $0 + $1.minimumPayment })
        let budget = Money.round2(max(monthlyBudget, totalMin))
        let feasible = monthlyBudget + 0.005 >= totalMin

        let priority: [DebtPlanInput] = clean.sorted { a, b in
            switch strategy {
            case .snowball: return a.balance == b.balance ? a.aprPercent > b.aprPercent : a.balance < b.balance
            case .avalanche: return a.aprPercent == b.aprPercent ? a.balance < b.balance : a.aprPercent > b.aprPercent
            }
        }
        var balances = priority.map(\.balance)
        var interest = [Double](repeating: 0, count: priority.count)
        var payoff = [Int](repeating: 0, count: priority.count)
        var totalInterest = 0.0
        var month = 0
        let maxMonths = 600
        while month < maxMonths && balances.contains(where: { $0 > 0.005 }) {
            month += 1
            // 计息
            for i in priority.indices where balances[i] > 0.005 {
                let monthly = balances[i] * priority[i].aprPercent / 1200.0
                balances[i] += monthly
                interest[i] += monthly
                totalInterest += monthly
            }
            // 最低还款
            var paidSoFar = 0.0
            for i in priority.indices where balances[i] > 0.005 {
                let pay = min(balances[i], priority[i].minimumPayment)
                balances[i] -= pay
                paidSoFar += pay
            }
            // 剩余预算按优先级集中还款（已还清的最低还款自动滚入）
            var extra = max(0, budget - paidSoFar)
            if extra > 0.005 {
                for i in priority.indices where balances[i] > 0.005 {
                    let pay = min(balances[i], extra)
                    balances[i] -= pay
                    extra -= pay
                    if extra <= 0.005 { break }
                }
            }
            for i in priority.indices where payoff[i] == 0 && balances[i] <= 0.005 {
                payoff[i] = month
                balances[i] = 0
            }
            // 安全阈值：如果全部还在涨息或没有进展则停止
            if paidSoFar <= 0.005 && extra <= 0.005 { break }
        }
        let done = payoff.allSatisfy { $0 > 0 }
        let order = priority.indices.map { i in
            DebtPlanOrderItem(id: priority[i].id, name: priority[i].name, balance: priority[i].balance,
                              aprPercent: priority[i].aprPercent, payoffMonth: payoff[i], interestPaid: Money.round2(interest[i]))
        }.sorted { ($0.payoffMonth == 0 ? Int.max : $0.payoffMonth, $0.id) < ($1.payoffMonth == 0 ? Int.max : $1.payoffMonth, $1.id) }
        let totalPaid = Money.round2(clean.reduce(0) { $0 + $1.balance } + totalInterest)
        let summary: String
        if !done {
            summary = "按当前每月 \(Money.symbol(budget)) 的还款额，600 个月内还不完；试试提高每月还款或降低利率。"
        } else if totalInterest < 0.005 {
            summary = "\(strategy.title)：约 \(month) 个月还清，没有利息，总还款 \(Money.symbol(totalPaid))。"
        } else {
            summary = "\(strategy.title)：约 \(month) 个月还清，预计总利息 \(Money.symbol(Money.round2(totalInterest)))，总还款 \(Money.symbol(totalPaid))。"
        }
        return DebtPayoffPlan(strategy: strategy, feasible: feasible && done, months: done ? month : 0,
                              totalInterest: Money.round2(totalInterest), totalPaid: totalPaid,
                              monthlyPayment: budget, order: order, summary: summary)
    }
}
