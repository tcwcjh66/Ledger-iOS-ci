import Foundation

// MARK: - 多币种：离线静态汇率（1 外币 = N 元人民币），支持手动覆盖，不联网

struct CurrencyInfo: Codable, Hashable, Identifiable, Sendable {
    var code: String
    var zhName: String
    var enName: String
    var symbol: String
    var rateToCNY: Double
    var decimals: Int
    var id: String { code }
}

enum CurrencyBook {
    static let all: [CurrencyInfo] = [
        CurrencyInfo(code: "CNY", zhName: "人民币", enName: "Chinese Yuan", symbol: "¥", rateToCNY: 1.0, decimals: 2),
        CurrencyInfo(code: "USD", zhName: "美元", enName: "US Dollar", symbol: "$", rateToCNY: 7.12, decimals: 2),
        CurrencyInfo(code: "HKD", zhName: "港币", enName: "Hong Kong Dollar", symbol: "HK$", rateToCNY: 0.915, decimals: 2),
        CurrencyInfo(code: "JPY", zhName: "日元", enName: "Japanese Yen", symbol: "¥", rateToCNY: 0.047, decimals: 0),
        CurrencyInfo(code: "EUR", zhName: "欧元", enName: "Euro", symbol: "€", rateToCNY: 7.75, decimals: 2),
        CurrencyInfo(code: "GBP", zhName: "英镑", enName: "British Pound", symbol: "£", rateToCNY: 9.05, decimals: 2),
        CurrencyInfo(code: "KRW", zhName: "韩元", enName: "Korean Won", symbol: "₩", rateToCNY: 0.0052, decimals: 0),
        CurrencyInfo(code: "THB", zhName: "泰铢", enName: "Thai Baht", symbol: "฿", rateToCNY: 0.21, decimals: 2),
        CurrencyInfo(code: "SGD", zhName: "新加坡元", enName: "Singapore Dollar", symbol: "S$", rateToCNY: 5.30, decimals: 2),
        CurrencyInfo(code: "MYR", zhName: "马来西亚林吉特", enName: "Malaysian Ringgit", symbol: "RM", rateToCNY: 1.60, decimals: 2),
        CurrencyInfo(code: "AUD", zhName: "澳元", enName: "Australian Dollar", symbol: "A$", rateToCNY: 4.70, decimals: 2),
        CurrencyInfo(code: "CAD", zhName: "加元", enName: "Canadian Dollar", symbol: "C$", rateToCNY: 5.15, decimals: 2),
        CurrencyInfo(code: "NZD", zhName: "新西兰元", enName: "NZ Dollar", symbol: "NZ$", rateToCNY: 4.20, decimals: 2)
    ]

    static func info(_ code: String?) -> CurrencyInfo {
        let c = (code ?? "CNY").uppercased()
        return all.first { $0.code == c } ?? all[0]
    }

    /// 解析手动汇率覆盖："USD=7.2, JPY=0.048"（无效项忽略）
    static func parseOverrides(_ raw: String) -> [String: Double] {
        var out: [String: Double] = [:]
        for part in raw.split(whereSeparator: { $0 == "," || $0 == "，" || $0 == ";" || $0 == "\n" }) {
            let kv = part.split(separator: "=")
            guard kv.count == 2 else { continue }
            let code = kv[0].trimmingCharacters(in: .whitespaces).uppercased()
            guard all.contains(where: { $0.code == code }), code != "CNY", let v = Double(kv[1].trimmingCharacters(in: .whitespaces)), v > 0 else { continue }
            out[code] = v
        }
        return out
    }

    static func rate(for code: String, overrides: [String: Double] = [:]) -> Double {
        let c = code.uppercased()
        if let o = overrides[c], o > 0 { return o }
        return info(c).rateToCNY
    }

    /// 外币金额 → 人民币（四舍五入到分）
    static func toCNY(_ amount: Double, code: String, overrides: [String: Double] = [:]) -> Double {
        Money.round2(amount * rate(for: code, overrides: overrides))
    }

    /// 人民币 → 外币
    static func fromCNY(_ cny: Double, code: String, overrides: [String: Double] = [:]) -> Double {
        let r = rate(for: code, overrides: overrides)
        guard r > 0 else { return 0 }
        let info = info(code)
        let value = cny / r
        let scale = pow(10.0, Double(info.decimals))
        return (value * scale).rounded() / scale
    }

    /// 原币格式：$12.50 / ¥1,200 / ₩15,000
    static func format(_ amount: Double, code: String) -> String {
        let info = info(code)
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.numberStyle = .decimal
        f.minimumFractionDigits = info.decimals
        f.maximumFractionDigits = info.decimals
        f.usesGroupingSeparator = true
        let body = f.string(from: NSNumber(value: amount)) ?? String(format: "%.\(info.decimals)f", amount)
        let sign = amount < 0 ? "−" : ""
        return sign + info.symbol + (info.code == "CNY" ? body : body)
    }
}

extension Tx {
    /// 是否外币记账
    var isForeignCurrency: Bool { (currency ?? "CNY").uppercased() != "CNY" }

    /// 列表展示金额：外币显示原币 + 括号人民币，例如 "$12.50"
    var displayAmount: String {
        if let c = currency, let o = originalAmount, c != "CNY" { return CurrencyBook.format(o, code: c) }
        return Money.symbol(amount)
    }

    /// 外币时的折算说明："≈ ¥89.00"
    var convertedNote: String? {
        guard let c = currency, let o = originalAmount, c != "CNY" else { return nil }
        return "\(CurrencyBook.format(o, code: c)) ≈ \(Money.symbol(amount))"
    }
}
