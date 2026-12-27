import Foundation

// MARK: - v3.5 投资资产（纯 Foundation）
// 支持基金 / 股票 / 定期存款 / 其他；价格手动更新，完全离线，不接券商、不联网。

enum InvestmentKind: String, Codable, CaseIterable, Hashable, Sendable {
    case fund, stock, deposit, other

    var title: String {
        switch self {
        case .fund: return "基金"
        case .stock: return "股票"
        case .deposit: return "定期存款"
        case .other: return "其他"
        }
    }

    var icon: String {
        switch self {
        case .fund: return "📊"
        case .stock: return "📈"
        case .deposit: return "🏦"
        case .other: return "💎"
        }
    }

    var tintHex: String {
        switch self {
        case .fund: return "#4FB6FF"
        case .stock: return "#FF8FBF"
        case .deposit: return "#56D6B8"
        case .other: return "#B69CFF"
        }
    }
}

struct InvestmentHolding: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var code: String
    var kind: InvestmentKind
    /// 基金 / 股票 / 其他 = 持有份额；定期存款 = 本金（元）
    var shares: Double
    /// 基金 / 股票 / 其他 = 成本单价；定期存款不使用（固定为 1）
    var costPrice: Double
    /// 基金 / 股票 / 其他 = 当前单价；定期存款不使用（固定为 1）
    var currentPrice: Double
    /// 定期存款年化利率（%）
    var annualRate: Double
    /// 定期存款起息日 yyyy-MM-dd
    var startDate: String
    /// 定期存款存期（月）
    var termMonths: Int
    var note: String
    var updatedAt: Date
    /// v3.7：计价币种（nil / CNY 表示人民币；外币持仓在估值时按离线/自定义汇率折算成人民币）
    var currency: String? = nil

    var currencyCode: String { (currency ?? "CNY").uppercased() }

    init(id: String = "", name: String = "", code: String = "", kind: InvestmentKind = .fund,
         shares: Double = 0, costPrice: Double = 0, currentPrice: Double = 0,
         annualRate: Double = 0, startDate: String = "", termMonths: Int = 0,
         note: String = "", updatedAt: Date = Date(), currency: String? = nil) {
        self.id = id
        self.name = name
        self.code = code
        self.kind = kind
        self.shares = shares
        self.costPrice = costPrice
        self.currentPrice = currentPrice
        self.annualRate = annualRate
        self.startDate = startDate
        self.termMonths = termMonths
        self.note = note
        self.updatedAt = updatedAt
        self.currency = currency
    }
}

struct InvestmentSummary: Equatable, Sendable {
    var count: Int = 0
    var cost: Double = 0
    var marketValue: Double = 0
    var profit: Double = 0
    /// 浮盈比例，0.12 = +12%
    var profitRate: Double = 0

    var isProfit: Bool { profit >= 0 }
}

struct InvestmentAllocation: Identifiable, Equatable, Sendable {
    var kind: InvestmentKind
    var value: Double
    var ratio: Double
    var id: String { kind.rawValue }
    var colorHex: String { kind.tintHex }
}

enum InvestmentEngine {

    private static func fx(_ code: String, rates: [String: Double]) -> Double {
        let c = code.uppercased()
        guard c != "CNY" else { return 1 }
        return CurrencyBook.rate(for: c, overrides: rates)
    }

    /// 持仓成本（人民币）：定期存款即本金；基金 / 股票 = 份额 × 成本单价，外币按汇率折算
    static func cost(_ h: InvestmentHolding, rateOverrides: [String: Double] = [:]) -> Double {
        if h.kind == .deposit { return Money.round2(max(0, h.shares)) }
        let raw = max(0, h.shares) * max(0, h.costPrice)
        return Money.round2(raw * fx(h.currencyCode, rates: rateOverrides))
    }

    /// 当前估值（人民币）：定期存款按实际持有天数计单利（到期后不再增长）；基金 / 股票 = 份额 × 现价，外币折算
    static func marketValue(_ h: InvestmentHolding, now: Date = Date(), rateOverrides: [String: Double] = [:]) -> Double {
        if h.kind == .deposit {
            let principal = max(0, h.shares)
            guard principal > 0, h.annualRate > 0, h.termMonths > 0, !h.startDate.isEmpty else {
                return Money.round2(principal)
            }
            let start = DateKey.date(from: h.startDate)
            let end = DateKey.calendar.date(byAdding: .month, value: h.termMonths, to: start) ?? start
            let capped = min(max(now, start), end)
            let totalDays = max(1, DateKey.calendar.dateComponents([.day], from: start, to: end).day ?? h.termMonths * 30)
            let elapsed = min(totalDays, max(0, DateKey.calendar.dateComponents([.day], from: start, to: capped).day ?? 0))
            let interest = principal * (h.annualRate / 100) * Double(elapsed) / 365.0
            return Money.round2(principal + interest)
        }
        let price = h.currentPrice > 0 ? h.currentPrice : h.costPrice
        let raw = max(0, h.shares) * max(0, price)
        return Money.round2(raw * fx(h.currencyCode, rates: rateOverrides))
    }

    static func profit(_ h: InvestmentHolding, now: Date = Date(), rateOverrides: [String: Double] = [:]) -> Double {
        Money.round2(marketValue(h, now: now, rateOverrides: rateOverrides) - cost(h, rateOverrides: rateOverrides))
    }

    static func profitRate(_ h: InvestmentHolding, now: Date = Date(), rateOverrides: [String: Double] = [:]) -> Double {
        let c = cost(h, rateOverrides: rateOverrides)
        guard c > 0 else { return 0 }
        return profit(h, now: now, rateOverrides: rateOverrides) / c
    }

    /// 定期存款是否已到期
    static func isMatured(_ h: InvestmentHolding, now: Date = Date()) -> Bool {
        guard h.kind == .deposit, h.termMonths > 0, !h.startDate.isEmpty else { return false }
        let start = DateKey.date(from: h.startDate)
        let end = DateKey.calendar.date(byAdding: .month, value: h.termMonths, to: start) ?? start
        return now >= end
    }

    /// 定期存款已计息天数 / 总天数（用于进度条）
    static func depositProgress(_ h: InvestmentHolding, now: Date = Date()) -> (elapsed: Int, total: Int, ratio: Double) {
        guard h.kind == .deposit, h.termMonths > 0, !h.startDate.isEmpty else { return (0, 0, 0) }
        let start = DateKey.date(from: h.startDate)
        let end = DateKey.calendar.date(byAdding: .month, value: h.termMonths, to: start) ?? start
        let total = max(1, DateKey.calendar.dateComponents([.day], from: start, to: end).day ?? h.termMonths * 30)
        let capped = min(max(now, start), end)
        let elapsed = min(total, max(0, DateKey.calendar.dateComponents([.day], from: start, to: capped).day ?? 0))
        return (elapsed, total, Double(elapsed) / Double(total))
    }

    static func summary(_ holdings: [InvestmentHolding], now: Date = Date(), rateOverrides: [String: Double] = [:]) -> InvestmentSummary {
        var s = InvestmentSummary()
        s.count = holdings.count
        var costSum = 0.0
        var valueSum = 0.0
        for h in holdings {
            costSum += cost(h, rateOverrides: rateOverrides)
            valueSum += marketValue(h, now: now, rateOverrides: rateOverrides)
        }
        s.cost = Money.round2(costSum)
        s.marketValue = Money.round2(valueSum)
        s.profit = Money.round2(s.marketValue - s.cost)
        s.profitRate = s.cost > 0 ? s.profit / s.cost : 0
        return s
    }

    static func allocation(_ holdings: [InvestmentHolding], now: Date = Date(), rateOverrides: [String: Double] = [:]) -> [InvestmentAllocation] {
        var byKind: [InvestmentKind: Double] = [:]
        for h in holdings {
            let v = marketValue(h, now: now, rateOverrides: rateOverrides)
            guard v > 0 else { continue }
            byKind[h.kind, default: 0] += v
        }
        let total = byKind.values.reduce(0, +)
        guard total > 0 else { return [] }
        return byKind.map { kind, value in
            InvestmentAllocation(kind: kind, value: Money.round2(value), ratio: value / total)
        }
        .sorted { $0.value > $1.value }
    }

    /// 按 id 合并：同一持仓取 updatedAt 较新的一份，本地没有的补入
    static func merge(local: [InvestmentHolding], incoming: [InvestmentHolding]) -> [InvestmentHolding] {
        var merged = local
        var indexByID: [String: Int] = [:]
        for (i, h) in merged.enumerated() { indexByID[h.id] = i }
        for h in incoming {
            if let i = indexByID[h.id] {
                if h.updatedAt > merged[i].updatedAt { merged[i] = h }
            } else {
                merged.append(h)
                indexByID[h.id] = merged.count - 1
            }
        }
        return merged
    }

    /// 清洗文本字段（不改 id / 时间）
    static func normalized(_ h: InvestmentHolding) -> InvestmentHolding {
        var x = h
        x.name = h.name.trimmingCharacters(in: .whitespacesAndNewlines)
        x.code = h.code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        x.note = h.note.trimmingCharacters(in: .whitespacesAndNewlines)
        if x.kind == .deposit {
            x.costPrice = 1
            x.currentPrice = 1
            x.currency = nil
        } else {
            let c = (x.currency ?? "CNY").uppercased()
            x.currency = c == "CNY" ? nil : c
        }
        return x
    }

    /// 返回错误文案；nil 表示合法
    static func validate(_ h: InvestmentHolding) -> String? {
        guard !h.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "请填写持仓名称" }
        guard h.shares.isFinite, h.shares > 0 else { return h.kind == .deposit ? "本金需要大于 0" : "持有份额 / 数量需要大于 0" }
        if h.kind == .deposit {
            guard h.annualRate.isFinite, h.annualRate >= 0, h.annualRate <= 100 else { return "年化利率请在 0%–100% 之间" }
            guard h.termMonths >= 1, h.termMonths <= 600 else { return "存期请填写 1–600 个月" }
            guard DateKey.isValidKey(h.startDate) else { return "请选择有效的起息日" }
            return nil
        }
        guard h.costPrice.isFinite, h.costPrice >= 0, h.currentPrice.isFinite, h.currentPrice >= 0 else { return "成本价与现价不能为负数" }
        guard h.costPrice > 0 || h.currentPrice > 0 else { return "成本价和现价至少填一个" }
        return nil
    }
}

enum InvestmentFileCodec {
    static func encode(_ holdings: [InvestmentHolding]) -> Data {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? enc.encode(holdings)) ?? Data()
    }

    static func decode(_ raw: Data) -> [InvestmentHolding] {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return (try? dec.decode([InvestmentHolding].self, from: raw)) ?? []
    }
}