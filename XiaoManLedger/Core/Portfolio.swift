import Foundation

// MARK: - v3.6 资产 / 负债 2.0：投资交易流水、已实现收益、信用卡体检、净资产趋势（纯 Foundation）

enum InvestmentTradeKind: String, Codable, CaseIterable, Hashable, Sendable {
    case buy, sell, dividend, fee

    var title: String {
        switch self {
        case .buy: return "买入"
        case .sell: return "卖出"
        case .dividend: return "分红"
        case .fee: return "费用"
        }
    }

    var icon: String {
        switch self {
        case .buy: return "🟢"
        case .sell: return "🔴"
        case .dividend: return "🎁"
        case .fee: return "🧾"
        }
    }

    var isTrade: Bool { self == .buy || self == .sell }
}

struct InvestmentTrade: Codable, Hashable, Identifiable, Sendable {
    var id: String
    /// 关联的 InvestmentHolding.id；留空表示不关联具体持仓（例如账户管理费）
    var holdingId: String
    var kind: InvestmentTradeKind
    /// 买入 / 卖出的份额；分红 / 费用不使用
    var shares: Double
    /// 买入 / 卖出的成交单价；分红 / 费用不使用
    var price: Double
    /// 分红 / 费用金额；买入 / 卖出留 0 时自动按 shares × price 计算
    var amount: Double
    /// 手续费（买入 / 卖出 / 分红均可填）
    var fee: Double
    var date: String
    var note: String
    var createdAt: Date

    init(id: String = "", holdingId: String = "", kind: InvestmentTradeKind = .buy,
         shares: Double = 0, price: Double = 0, amount: Double = 0, fee: Double = 0,
         date: String = "", note: String = "", createdAt: Date = Date()) {
        self.id = id
        self.holdingId = holdingId
        self.kind = kind
        self.shares = shares
        self.price = price
        self.amount = amount
        self.fee = fee
        self.date = date
        self.note = note
        self.createdAt = createdAt
    }

    var grossAmount: Double {
        if kind.isTrade {
            let calc = max(0, shares) * max(0, price)
            return Money.round2(calc > 0 ? calc : max(0, amount))
        }
        return Money.round2(max(0, amount))
    }
}

struct PortfolioSummary: Equatable, Sendable {
    var marketValue: Double = 0
    var cost: Double = 0
    var unrealized: Double = 0
    var realizedGross: Double = 0
    var dividends: Double = 0
    var fees: Double = 0
    var realizedNet: Double = 0
    /// 浮动盈亏 + 已实现净收益（已扣手续费）
    var totalProfit: Double = 0
    var totalReturnRate: Double = 0
    var tradeCount: Int = 0
}

enum PortfolioEngine {

    static func normalized(_ t: InvestmentTrade) -> InvestmentTrade {
        var x = t
        x.holdingId = t.holdingId.trimmingCharacters(in: .whitespacesAndNewlines)
        x.note = t.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if x.kind.isTrade, x.amount <= 0 {
            x.amount = Money.round2(max(0, x.shares) * max(0, x.price))
        }
        return x
    }

    /// 返回错误文案；nil 表示合法
    static func validate(_ t: InvestmentTrade, holdingExists: ((String) -> Bool)? = nil) -> String? {
        guard DateKey.isValidKey(t.date) else { return "请选择有效的交易日期" }
        guard t.fee.isFinite, t.fee >= 0 else { return "手续费不能为负数" }
        if t.kind.isTrade {
            guard t.shares.isFinite, t.shares > 0 else { return "买入 / 卖出份额需要大于 0" }
            guard t.price.isFinite, t.price > 0 else { return "成交单价需要大于 0" }
        } else {
            guard t.amount.isFinite, t.amount > 0 else { return t.kind == .dividend ? "分红金额需要大于 0" : "费用金额需要大于 0" }
        }
        if let check = holdingExists, !t.holdingId.isEmpty, !check(t.holdingId) {
            return "关联的持仓不存在，请重新选择"
        }
        return nil
    }

    /// 已实现收益（按持仓当前成本单价近似成本基准）：
    /// 卖出 = 卖出总额 − 卖出份额 × 成本单价；分红 = 分红金额；费用 = 手续费 + 费用金额
    static func realized(trades: [InvestmentTrade], holding: InvestmentHolding?) -> (gross: Double, dividends: Double, fees: Double) {
        var gross = 0.0
        var div = 0.0
        var fee = 0.0
        let costPrice = holding?.costPrice ?? 0
        for t in trades {
            cashFee(t.fee, into: &fee)
            switch t.kind {
            case .sell:
                let basis = max(0, t.shares) * max(0, costPrice)
                gross += t.grossAmount - basis
            case .dividend:
                div += t.grossAmount
            case .fee:
                fee += t.grossAmount
            case .buy:
                break
            }
        }
        return (Money.round2(gross), Money.round2(div), Money.round2(fee))
    }

    private static func cashFee(_ value: Double, into total: inout Double) {
        if value.isFinite, value > 0 { total += value }
    }

    static func summary(trades: [InvestmentTrade], holdings: [InvestmentHolding], now: Date = Date()) -> PortfolioSummary {
        let inv = InvestmentEngine.summary(holdings, now: now)
        var out = PortfolioSummary()
        out.marketValue = inv.marketValue
        out.cost = inv.cost
        out.unrealized = inv.profit
        out.tradeCount = trades.count
        let byHolding = Dictionary(grouping: trades.filter { $0.kind == .sell || $0.kind == .dividend || $0.kind == .buy || $0.kind == .fee }, by: { $0.holdingId })
        for (hid, list) in byHolding {
            let holding = holdings.first { $0.id == hid }
            let r = realized(trades: list, holding: holding)
            out.realizedGross += r.gross
            out.dividends += r.dividends
            out.fees += r.fees
        }
        out.realizedGross = Money.round2(out.realizedGross)
        out.dividends = Money.round2(out.dividends)
        out.fees = Money.round2(out.fees)
        out.realizedNet = Money.round2(out.realizedGross + out.dividends - out.fees)
        out.totalProfit = Money.round2(out.unrealized + out.realizedNet)
        out.totalReturnRate = out.cost > 0 ? out.totalProfit / out.cost : 0
        return out
    }

    /// 按 id 合并：同 id 取 createdAt 较新的一份，本地没有的补入
    static func merge(local: [InvestmentTrade], incoming: [InvestmentTrade]) -> [InvestmentTrade] {
        var merged = local
        var indexByID: [String: Int] = [:]
        for (i, t) in merged.enumerated() { indexByID[t.id] = i }
        for t in incoming {
            if let i = indexByID[t.id] {
                if t.createdAt > merged[i].createdAt { merged[i] = t }
            } else {
                merged.append(t)
                indexByID[t.id] = merged.count - 1
            }
        }
        return merged.sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
    }
}

enum PortfolioFileCodec {
    static func encode(_ trades: [InvestmentTrade]) -> Data {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? enc.encode(trades)) ?? Data()
    }

    static func decode(_ raw: Data) -> [InvestmentTrade] {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return (try? dec.decode([InvestmentTrade].self, from: raw)) ?? []
    }
}

// MARK: - 信用卡 / 负债体检

struct CreditCardStatus: Identifiable, Equatable, Sendable {
    var id: String { accountId }
    var accountId: String
    var name: String
    var balance: Double
    var limit: Double
    var available: Double
    /// 0.72 = 已用额度 72%
    var utilization: Double
    var minimumPayment: Double
    var statementDay: Int
    var dueDay: Int
    var dueDateKey: String
    var estimatedMonthlyInterest: Double
    var healthLabel: String
    var healthIndex: Int
}

struct PayoffPlan: Equatable, Sendable {
    var months: Int
    var totalInterest: Double
    var totalPaid: Double
}

enum CreditCardEngine {

    static func minimumPayment(balance: Double, rate: Double = 0.10) -> Double {
        let b = Money.round2(max(0, balance))
        guard b > 0 else { return 0 }
        let r = min(1, max(0.01, rate))
        return Money.round2(min(b, max(min(10, b), b * r)))
    }

    static func dueDateKey(now: Date = Date(), dueDay: Int = 10) -> String {
        let cal = DateKey.calendar
        let day = min(max(1, dueDay), 28)
        let today = cal.startOfDay(for: now)
        let currentDay = cal.component(.day, from: today)
        var comps = cal.dateComponents([.year, .month], from: today)
        comps.day = day
        var due = cal.date(from: comps) ?? today
        if currentDay > day {
            due = cal.date(byAdding: .month, value: 1, to: due) ?? due
        }
        return DateKey.key(from: due)
    }

    static func status(account: LedgerAccount, txs: [Tx], now: Date = Date(), statementDay: Int = 27, dueDay: Int = 10, aprPercent: Double = 18.25) -> CreditCardStatus {
        let raw = LedgerMath.accountBalance(account, in: txs)
        let balance = Money.round2(max(0, -raw))
        let limit = max(0, Money.round2(account.creditLimit))
        let available = limit > 0 ? Money.round2(max(0, limit - balance)) : 0
        let util = limit > 0 ? balance / limit : (balance > 0 ? 1 : 0)
        let health: String
        let idx: Int
        if balance <= 0 { health = "当期无欠款，保持得很好"; idx = 0 }
        else if util < 0.3 { health = "额度使用健康"; idx = 0 }
        else if util < 0.7 { health = "额度使用偏高，注意控制"; idx = 1 }
        else { health = "高杠杆，建议尽快还款"; idx = 2 }
        return CreditCardStatus(
            accountId: account.id, name: account.name, balance: balance, limit: limit, available: available,
            utilization: util, minimumPayment: minimumPayment(balance: balance),
            statementDay: min(28, max(1, statementDay)), dueDay: min(28, max(1, dueDay)),
            dueDateKey: dueDateKey(now: now, dueDay: dueDay),
            estimatedMonthlyInterest: Money.round2(balance * max(0, aprPercent) / 100 / 12),
            healthLabel: health, healthIndex: idx
        )
    }

    /// 只还最低还款 vs 固定月供的粗略还清月数（按月复利，不含新增消费）
    static func payoffPlan(balance: Double, aprPercent: Double, monthlyPayment: Double) -> PayoffPlan? {
        let b = Money.round2(balance)
        guard b > 0, monthlyPayment > 0 else { return nil }
        let r = max(0, aprPercent) / 100 / 12
        if r <= 0 {
            let n = Int(ceil(b / monthlyPayment))
            return PayoffPlan(months: n, totalInterest: 0, totalPaid: Money.round2(monthlyPayment * Double(n)))
        }
        guard monthlyPayment > b * r else { return nil }
        let n = Int(ceil(-log(1 - b * r / monthlyPayment) / log(1 + r)))
        let months = min(600, max(1, n))
        var left = b
        var paid = 0.0
        for _ in 0..<months where left > 0.005 {
            let interest = left * r
            left += interest
            let pay = min(left, monthlyPayment)
            left -= pay
            paid += pay
        }
        return PayoffPlan(months: months, totalInterest: Money.round2(max(0, paid - b)), totalPaid: Money.round2(paid))
    }
}

// MARK: - 净资产趋势 / 资产负债汇总

struct NetWorthBreakdown: Equatable, Sendable {
    var cash: Double = 0
    var investments: Double = 0
    var receivables: Double = 0
    var creditDebt: Double = 0
    var payables: Double = 0
    var assets: Double { Money.round2(cash + investments + receivables) }
    var liabilities: Double { Money.round2(creditDebt + payables) }
    var net: Double { Money.round2(assets - liabilities) }
}

struct NetWorthPoint: Identifiable, Equatable, Sendable {
    var ym: String
    var label: String
    var assets: Double
    var debts: Double
    var net: Double
    var investmentValue: Double
    var id: String { ym }
}

enum NetWorthEngine {

    static func breakdown(data: LedgerData, investments: [InvestmentHolding], debts: [Debt], now: Date = Date()) -> NetWorthBreakdown {
        var out = NetWorthBreakdown()
        for a in data.accounts {
            let b = LedgerMath.accountBalance(a, in: data.transactions)
            if b >= 0 { out.cash += b } else { out.creditDebt += -b }
        }
        out.cash = Money.round2(out.cash)
        out.creditDebt = Money.round2(out.creditDebt)
        out.investments = InvestmentEngine.summary(investments, now: now).marketValue
        out.receivables = DebtEngine.total(debts, direction: .lend)
        out.payables = DebtEngine.total(debts, direction: .borrow)
        return out
    }

    /// 最近 N 个月（含本月）的净资产走势：按月末截取流水，投资部分按当前估值计入（估算值）
    static func trend(data: LedgerData, investments: [InvestmentHolding], debts: [Debt], months: Int = 6, now: Date = Date()) -> [NetWorthPoint] {
        let count = max(1, min(24, months))
        let endYM = DateKey.currentYM(now: now)
        let invValue = InvestmentEngine.summary(investments, now: now).marketValue
        var points: [NetWorthPoint] = []
        for offset in stride(from: count - 1, through: 0, by: -1) {
            let ym = DateKey.shiftMonth(endYM, by: -offset)
            let endKey = "\(ym)-\(String(format: "%02d", DateKey.daysInMonth(ym)))"
            let txs = data.transactions.filter { $0.date <= endKey }
            let nw = LedgerMath.netWorth(accounts: data.accounts, txs: txs)
            let recv = Money.round2(debts.filter { $0.direction == .lend && $0.dateKey <= endKey }.reduce(0) { $0 + $1.remaining })
            let pay = Money.round2(debts.filter { $0.direction == .borrow && $0.dateKey <= endKey }.reduce(0) { $0 + $1.remaining })
            let assets = Money.round2(nw.asset + invValue + recv)
            let liabilities = Money.round2(nw.debt + pay)
            points.append(NetWorthPoint(ym: ym, label: "\(DateKey.month(of: ym))月", assets: assets, debts: liabilities,
                                        net: Money.round2(assets - liabilities), investmentValue: invValue))
        }
        return points
    }
}
