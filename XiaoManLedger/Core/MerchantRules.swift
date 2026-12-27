import Foundation

// MARK: - v3.4 商户纠错记忆 + PDF / 小票结构化解析（纯 Foundation）

struct MerchantRule: Codable, Hashable, Sendable {
    var keyword: String       // 归一化后的商户关键词
    var categoryId: String
    var hitCount: Int = 1
}

enum MerchantRuleBook {
    static let storageKey = "xm.merchant.rules"

    /// 从备注 / 交易对方里提取可复用的商户关键词：去掉数字、标点，截取前 12 个字
    static func keyword(from note: String) -> String {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let stripped = trimmed.components(separatedBy: CharacterSet.decimalDigits.union(CharacterSet.punctuationCharacters).union(.symbols)).joined()
        let cleaned = stripped.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { return "" }
        return String(cleaned.prefix(12)).lowercased()
    }

    static func encode(_ rules: [MerchantRule]) -> Data {
        (try? JSONEncoder().encode(rules)) ?? Data()
    }

    static func decode(_ raw: Data) -> [MerchantRule] {
        (try? JSONDecoder().decode([MerchantRule].self, from: raw)) ?? []
    }

    /// 用户改过分类后学习：同关键词只保留最新分类并累加命中次数
    static func learn(_ rules: [MerchantRule], note: String, categoryId: String) -> [MerchantRule] {
        let key = keyword(from: note)
        guard !key.isEmpty, !categoryId.isEmpty else { return rules }
        var out = rules
        if let idx = out.firstIndex(where: { $0.keyword == key }) {
            let old = out[idx].hitCount
            out[idx].categoryId = categoryId
            out[idx].hitCount = old + 1
        } else {
            out.insert(MerchantRule(keyword: key, categoryId: categoryId, hitCount: 1), at: 0)
            if out.count > 60 { out = Array(out.prefix(60)) }
        }
        return out
    }

    /// 找到最长命中的关键词
    static func match(_ rules: [MerchantRule], note: String) -> String? {
        let lowered = note.lowercased()
        let hits = rules.filter { !$0.keyword.isEmpty && lowered.contains($0.keyword) }
        return hits.max { $0.keyword.count < $1.keyword.count }?.categoryId
    }
}

/// 小票 / 支付截图的结构化字段：商户、日期、时间、税额与总额
struct ReceiptDetails: Equatable, Sendable {
    var merchant: String
    var dateKey: String
    var time: String?
    var tax: Double?
    var total: Double?
    var rawLines: [String]
}

enum ReceiptDetailsParser {

    static func parse(lines: [String], fallbackDate: String) -> ReceiptDetails {
        let cleaned = lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let merchant = guessMerchant(cleaned)
        let dateKey = guessDate(cleaned) ?? fallbackDate
        let time = firstMatch(cleaned, pattern: "\\b((?:[01]?\\d|2[0-3]):[0-5]\\d)\\b")
        let tax = firstAmount(cleaned, pattern: "(?:税额|税费|税|TAX)\\s*[:：]?\\s*[¥￥]?\\s*([0-9]+(?:\\.[0-9]{1,2})?)")
        let total = firstAmount(cleaned, pattern: "(?:实付|实收|合计|总计|应付|支付金额|付款金额|小计|金额|TOTAL)\\s*[:：]?\\s*[¥￥]?\\s*([0-9]+(?:\\.[0-9]{1,2})?)")
            ?? lastCurrencyAmount(cleaned)
        return ReceiptDetails(merchant: merchant, dateKey: dateKey, time: time, tax: tax, total: total, rawLines: cleaned)
    }

    private static func firstMatch(_ lines: [String], pattern: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        for line in lines {
            let ns = line as NSString
            if let m = re.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1 {
                return ns.substring(with: m.range(at: 1))
            }
        }
        return nil
    }

    private static func firstAmount(_ lines: [String], pattern: String) -> Double? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        for line in lines {
            let ns = line as NSString
            if let m = re.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1,
               let v = Double(ns.substring(with: m.range(at: 1))), v > 0, v < 1_000_000 {
                return Money.round2(v)
            }
        }
        return nil
    }

    private static func lastCurrencyAmount(_ lines: [String]) -> Double? {
        guard let re = try? NSRegularExpression(pattern: "[¥￥]\\s*([0-9]+(?:\\.[0-9]{1,2})?)") else { return nil }
        var last: Double?
        for line in lines {
            let ns = line as NSString
            if let m = re.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1,
               let v = Double(ns.substring(with: m.range(at: 1))), v > 0, v < 1_000_000 {
                last = Money.round2(v)
            }
        }
        return last
    }

    private static func guessMerchant(_ lines: [String]) -> String {
        for line in lines.prefix(6) {
            let low = line.lowercased()
            if line.contains("¥") || line.contains("￥") { continue }
            if low.contains("小票") || low.contains("收据") || low.contains("支付凭证") || low.contains("账单详情") || low.contains("交易成功") || low.contains("发票") { continue }
            if line.rangeOfCharacter(from: CharacterSet.decimalDigits.inverted) == nil { continue }
            if line.count <= 24 { return line }
        }
        return ""
    }

    private static func guessDate(_ lines: [String]) -> String? {
        guard let re = try? NSRegularExpression(pattern: "(20\\d{2})[-/.年](\\d{1,2})[-/.月](\\d{1,2})") else { return nil }
        for line in lines {
            let ns = line as NSString
            if let m = re.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 3 {
                let y = ns.substring(with: m.range(at: 1))
                let mo = Int(ns.substring(with: m.range(at: 2))) ?? 1
                let d = Int(ns.substring(with: m.range(at: 3))) ?? 1
                return "\(y)-\(String(format: "%02d", mo))-\(String(format: "%02d", d))"
            }
        }
        return nil
    }
}

/// 银行 / 信用卡电子账单文本解析：逐行找「日期 + 金额（+ 商户/摘要）」
enum BankStatementParser {

    static func parse(text: String) -> [ImportedTx] {
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard let dateRe = try? NSRegularExpression(pattern: "(20\\d{2})[-/.年](\\d{1,2})[-/.月](\\d{1,2})") else { return [] }
        var out: [ImportedTx] = []
        for line in lines {
            let ns = line as NSString
            guard let dm = dateRe.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)), dm.numberOfRanges > 3 else { continue }
            if line.contains("合计") || line.contains("总计") || line.contains("本期应还") || line.contains("最低还款") { continue }
            let y = ns.substring(with: dm.range(at: 1))
            let mo = Int(ns.substring(with: dm.range(at: 2))) ?? 1
            let d = Int(ns.substring(with: dm.range(at: 3))) ?? 1
            let dateKey = "\(y)-\(String(format: "%02d", mo))-\(String(format: "%02d", d))"

            // 去掉日期本身，避免把日 / 年数字误当金额
            var rest = ns.substring(from: dm.range.location + dm.range.length)
            rest = rest.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: "，", with: "").replacingOccurrences(of: "¥", with: "").replacingOccurrences(of: "￥", with: "")
            let ws = rest.trimmingCharacters(in: .whitespacesAndNewlines)
            let tokens = ws.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "|" || $0 == "+" }).map(String.init)
            var amount: Double?
            var signed = false
            for tok in tokens.reversed() {
                let num = tok.trimmingCharacters(in: CharacterSet(charactersIn: "-−+"))
                if let v = Double(num), v >= 0.01, v < 10_000_000 {
                    amount = Money.round2(v)
                    signed = tok.hasPrefix("-") || tok.hasPrefix("−")
                    break
                }
            }
            guard let value = amount, value > 0 else { continue }
            let incomeWords = ["收入", "转入", "退款", "还款", "工资", "利息"]
            let expenseWords = ["消费", "支出", "转出", "取现", "扣款"]
            let isExpense = signed || expenseWords.contains { line.contains($0) }
            let isIncome = !isExpense && (ws.hasPrefix("+") || incomeWords.contains { line.contains($0) })
            // 摘要：去掉日期与金额数字后剩下的文字
            let summary = ws.replacingOccurrences(of: "[0-9]+(?:\\.[0-9]{1,2})?", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let merchant = summary.isEmpty ? "银行账单" : String(summary.prefix(20))
            out.append(ImportedTx(dateKey: dateKey, type: isIncome ? .income : .expense, amount: value,
                                  counterparty: merchant, note: String(ws.prefix(30)), payMethod: "银行卡", source: .wechat))
            if out.count >= 300 { break }
        }
        return out
    }
}