import Foundation

// MARK: - 借还款 / AA 分账（纯值类型 + 纯函数，可直接单测）

enum DebtDirection: String, Codable, CaseIterable, Sendable {
    case lend, borrow
    var title: String { self == .lend ? "借出" : "借入" }
    var emoji: String { self == .lend ? "🤝" : "🫴" }
    var subtitle: String { self == .lend ? "别人欠我" : "我欠别人" }
}

struct Debt: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var counterparty: String
    var direction: DebtDirection
    var amount: Double
    var paid: Double
    var dateKey: String
    var note: String
    var createdAt: Date
    /// v3.7 到期日（yyyy-MM-dd，可空；用于还款提醒与规划）
    var dueDateKey: String? = nil

    var remaining: Double { max(0, Money.round2(amount - paid)) }
    var settled: Bool { remaining <= 0.005 }
    var progress: Double { amount > 0 ? min(1, max(0, paid / amount)) : 0 }
}

enum DebtEngine {
    static func total(_ debts: [Debt], direction: DebtDirection) -> Double {
        Money.round2(debts.filter { $0.direction == direction && !$0.settled }.reduce(0) { $0 + $1.remaining })
    }
    /// 净应收：别人欠我的 − 我欠别人的（正数=应收，负数=应付）
    static func netReceivable(_ debts: [Debt]) -> Double {
        Money.round2(total(debts, direction: .lend) - total(debts, direction: .borrow))
    }
    static func active(_ debts: [Debt]) -> [Debt] { debts.filter { !$0.settled } }
    static func settled(_ debts: [Debt]) -> [Debt] { debts.filter { $0.settled } }

    /// 还款：返回新债务（自动封顶不超过剩余），remaining 归零即结清
    static func repay(_ debt: Debt, amount: Double) -> Debt {
        var d = debt
        let pay = max(0, Money.round2(amount))
        d.paid = Money.round2(min(d.amount, d.paid + pay))
        return d
    }

    /// 距离到期日还有几天（负数=已逾期；未设置到期日返回 nil）
    static func daysUntilDue(_ debt: Debt, now: Date = Date()) -> Int? {
        guard !debt.settled, let key = debt.dueDateKey, DateKey.isValidKey(key) else { return nil }
        let cal = DateKey.calendar
        let today = cal.startOfDay(for: now)
        let due = cal.startOfDay(for: DateKey.date(from: key))
        return cal.dateComponents([.day], from: today, to: due).day
    }

    static func isOverdue(_ debt: Debt, now: Date = Date()) -> Bool {
        guard let d = daysUntilDue(debt, now: now) else { return false }
        return d < 0
    }

    /// 即将到期 / 已逾期的未结债务（按到期日升序）
    static func dueSoon(_ debts: [Debt], within days: Int = 7, now: Date = Date()) -> [Debt] {
        debts.filter { d in
            guard let n = daysUntilDue(d, now: now) else { return false }
            return n <= days
        }.sorted { ($0.dueDateKey ?? "") < ($1.dueDateKey ?? "") }
    }
}

/// v3.7 债务规划附加信息（利率与每月最低还款，按债务 id 存储）
struct DebtMeta: Codable, Hashable, Sendable {
    var aprPercent: Double = 0
    var minimumPayment: Double? = nil
}

enum AACalculator {
    /// AA 分账：total 总额、people 人数（含自己）、tipRate 服务费/小费比例（0...0.5）
    /// 返回：每人应付、我垫付时别人一共该还我多少
    static func split(total: Double, people: Int, tipRate: Double = 0, iPaid: Bool = true) -> (perPerson: Double, othersOweMe: Double, grandTotal: Double) {
        let n = max(1, people)
        let tip = min(0.5, max(0, tipRate))
        let grand = Money.round2(total * (1 + tip))
        let per = Money.round2(grand / Double(n))
        let others = iPaid ? Money.round2(grand - per) : 0
        return (per, others, grand)
    }

    /// 把“别人该还我的钱”生成一笔借出记录（方便在借还款里追踪）
    static func makeDebt(total: Double, people: Int, tipRate: Double, iPaid: Bool, note: String, now: Date = Date()) -> Debt? {
        let r = split(total: total, people: people, tipRate: tipRate, iPaid: iPaid)
        guard iPaid, r.othersOweMe > 0 else { return nil }
        return Debt(id: "debt-" + UUID().uuidString.prefix(8).lowercased(), counterparty: "AA 分账（\(max(1, people) - 1) 人）",
                    direction: .lend, amount: r.othersOweMe, paid: 0, dateKey: DateKey.key(from: now), note: note, createdAt: now)
    }
}
