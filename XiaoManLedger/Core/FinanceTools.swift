import Foundation

// MARK: - v3.3 真实利率（IRR）/ 汇率目标 / 隐私脱敏工具

struct InstallmentCost: Codable, Equatable, Sendable {
    var principal: Double
    var totalRepay: Double
    var months: Int
    var monthlyPayment: Double
    var totalFee: Double
    var nominalAPR: Double       // 名义年化（单利口径，%=月费率×12）
    var effectiveAPR: Double     // 实际年化（IRR 复利口径，%）
    var monthlyIRR: Double       // 月利率（小数）
    var isHighCost: Bool { effectiveAPR >= 24 }
}

enum FinanceTools {
    /// 数值法求内部收益率（IRR）：cashflows[0] 为负（放款/支出），后续为正（还款/收入）
    static func irr(cashflows: [Double]) -> Double? {
        guard cashflows.count >= 2, cashflows.contains(where: { $0 > 0 }), cashflows.contains(where: { $0 < 0 }) else { return nil }
        func npv(_ r: Double) -> Double {
            var sum = 0.0
            var factor = 1.0
            for (i, cf) in cashflows.enumerated() {
                if i > 0 { factor *= (1 + r) }
                sum += cf / factor
            }
            return sum
        }
        var lo = -0.9999
        var hi = 10.0
        var fLo = npv(lo)
        var fHi = npv(hi)
        guard fLo * fHi <= 0 else { return nil }
        for _ in 0..<120 {
            let mid = (lo + hi) / 2
            let fMid = npv(mid)
            if abs(fMid) < 1e-9 { return mid }
            if fLo * fMid <= 0 { hi = mid; fHi = fMid } else { lo = mid; fLo = fMid }
        }
        return (lo + hi) / 2
    }

    /// 等额本息 / 等额本金分期：已知本金、每期还款额、期数 → 计算真实年化
    static func installmentCost(principal: Double, monthlyPayment: Double, months: Int) -> InstallmentCost? {
        guard principal > 0, monthlyPayment > 0, months > 0 else { return nil }
        var flows = [-principal]
        flows.append(contentsOf: Array(repeating: monthlyPayment, count: months))
        guard let r = irr(cashflows: flows) else { return nil }
        let total = Money.round2(monthlyPayment * Double(months))
        let fee = Money.round2(total - principal)
        let nominal = max(0, (monthlyPayment * Double(months) - principal) / principal / Double(months) * 12 * 100)
        let effective = max(0, (pow(1 + r, 12) - 1) * 100)
        return InstallmentCost(principal: principal, totalRepay: total, months: months, monthlyPayment: monthlyPayment,
                               totalFee: fee, nominalAPR: nominal, effectiveAPR: effective, monthlyIRR: r)
    }

    /// 已知本金、一次性总手续费、期数（等额本金/等额本息近似为等额月供）→ 计算真实年化
    static func installmentCostFromFee(principal: Double, totalFee: Double, months: Int) -> InstallmentCost? {
        guard principal > 0, months > 0, totalFee >= 0 else { return nil }
        let monthly = Money.round2((principal + totalFee) / Double(months))
        return installmentCost(principal: principal, monthlyPayment: monthly, months: months)
    }

    static func formatPercent(_ v: Double) -> String {
        String(format: "%.2f%%", v)
    }

    /// 常见分期名义月费率换算参考
    static func planFromMonthlyRate(principal: Double, monthlyRatePercent: Double, months: Int) -> InstallmentCost? {
        guard principal > 0, months > 0, monthlyRatePercent >= 0 else { return nil }
        let fee = principal * monthlyRatePercent / 100 * Double(months)
        return installmentCostFromFee(principal: principal, totalFee: fee, months: months)
    }
}

// MARK: - 汇率目标提醒（1 外币兑人民币，低于等于目标价视为达标）

struct FxTargetStatus: Equatable, Sendable {
    var code: String
    var target: Double
    var current: Double
    var hit: Bool
    var gapPercent: Double   // 当前汇率高于目标多少 %（>0 表示还没到目标价）
}

enum FxTargetEngine {
    static func status(code: String, target: Double, overrides: [String: Double]) -> FxTargetStatus? {
        let c = code.uppercased()
        guard c != "CNY", target > 0 else { return nil }
        let cur = CurrencyBook.rate(for: c, overrides: overrides)
        let gap = cur > 0 ? (cur - target) / target * 100 : 0
        return FxTargetStatus(code: c, target: target, current: cur, hit: cur <= target + 1e-9, gapPercent: gap)
    }

    static func allStatuses(targets: [String: Double], overrides: [String: Double]) -> [FxTargetStatus] {
        targets.keys.sorted().compactMap { code in
            guard let t = targets[code] else { return nil }
            return status(code: code, target: t, overrides: overrides)
        }
    }
}

// MARK: - 隐私工具：金额遮罩 + 脱敏摘要导出

enum PrivacyTools {
    static let maskKey = "xm.privacy.mask"
    static let lastFxAlertDayKey = "xm.fx.alert.day"

    static func maskedSymbol(_ v: Double) -> String { v < 0 ? "−¥••••" : "¥••••" }

    /// 不含任何具体金额与备注的脱敏月报文本，可安全分享
    static func redactedSummary(data: LedgerData, now: Date = Date()) -> String {
        let ym = DateKey.currentYM(now: now)
        let stats = LedgerMath.monthStats(ym, txs: data.transactions)
        let slices = LedgerMath.expenseSlices(stats, categories: data.categories)
        let ymKey = DateKey.month(of: ym)
        var lines: [String] = []
        lines.append("Ledger 脱敏月报 · \(DateKey.year(of: ym)) 年 \(ymKey) 月")
        lines.append("（金额已隐藏，仅展示结构与习惯）")
        lines.append("")
        lines.append("本月共记 \(stats.count) 笔，其中支出 \(stats.expenseCount) 笔、收入 \(stats.incomeCount) 笔。")
        lines.append("本月支出总额：\(maskedSymbol(stats.expense))")
        lines.append("本月收入总额：\(maskedSymbol(stats.income))")
        lines.append("")
        if slices.isEmpty {
            lines.append("本月还没有支出分类记录。")
        } else {
            lines.append("支出分类 TOP\(min(5, slices.count))：")
            for (i, s) in slices.prefix(5).enumerated() {
                lines.append("  \(i + 1). \(s.name) · 占比 \(String(format: "%.0f%%", s.ratio * 100))")
            }
        }
        let p = PersonalityEngine.analyze(txs: data.transactions, categories: data.categories, now: now)
        lines.append("")
        lines.append("消费人格：\(p.emoji) \(p.title) — \(p.subtitle)")
        let fact = FunContent.dailyFact(dayKey: DateKey.todayKey(now: now))
        lines.append("今日省钱冷知识：\(fact.emoji) \(fact.text)")
        lines.append("")
        lines.append("由 Ledger 在本机生成 · 未上传任何数据")
        return lines.joined(separator: "\n")
    }
}
