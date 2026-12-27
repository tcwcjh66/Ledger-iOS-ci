import Foundation

// MARK: - v3.8 自然语言记账 2.0（复用 QuickParser，纯本地规则；支持批量分句、中文数字金额、分类全名、相对日期、收入/支出判断）

struct SmartEntryDraft: Equatable, Sendable {
    var raw: String
    var draft: QuickDraft
    var explanation: String
    var confidence: Double

    var isValid: Bool { draft.isValid && draft.amount > 0 }
}

enum SmartEntryEngine {

    static let examples: [String] = [
        "午饭 35 微信 餐饮",
        "昨天 瑞幸 9.9 支付宝 咖啡",
        "工资 5000 银行卡",
        "3天前 打车 18 微信 交通",
        "买书 45 京东 #学习"
    ]

    static let batchExample = "午饭 32 微信 餐饮；打车 18 支付宝 交通；奶茶 12 现金"

    // MARK: 中文数字金额（支持 一 到 九百九十九，如 三十五 / 二十五块）

    private static let digitMap: [Character: Int] = [
        "零": 0, "〇": 0, "一": 1, "二": 2, "两": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9
    ]

    static func chineseNumber(_ raw: String) -> Double? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        var total = 0, current = 0, seen = false
        var decimal: Double = 0
        var inDecimal = false
        var decimalPlace = 0.1
        for ch in s {
            if ch == "点" || ch == "块" { inDecimal = true; continue }
            if inDecimal {
                guard let d = digitMap[ch] else { return seen ? Double(total) + decimal : nil }
                decimal += Double(d) * decimalPlace
                decimalPlace /= 10
                seen = true
                continue
            }
            if ch == "十" { total += (current == 0 ? 1 : current) * 10; current = 0; seen = true }
            else if ch == "百" { total += (current == 0 ? 1 : current) * 100; current = 0; seen = true }
            else if let d = digitMap[ch] { current = d; seen = true }
            else { return nil }
        }
        guard seen else { return nil }
        return Double(total + current) + decimal
    }

    /// 把文本里的中文数字金额换成阿拉伯数字（仅处理“数字 + 块/元”或独立的十以内数字，避免误伤“一下/一起”）
    static func normalizeChineseAmounts(_ text: String) -> String {
        var out = text
        // 口语小数：三十五块五 / 五块五毛 → 35.5块 / 5.5块（先于整数规则处理，避免把小数位丢掉）
        let spokenDecimal = "([一二两三四五六七八九十百零〇]{1,8})\\s*(?:块|元)\\s*([一二两三四五六七八九])(?:毛|角)?(?![一二两三四五六七八九十百千万零〇])"
        if let re = try? NSRegularExpression(pattern: spokenDecimal) {
            let ns = out as NSString
            let matches = re.matches(in: out, range: NSRange(location: 0, length: ns.length)).reversed()
            for m in matches {
                guard m.numberOfRanges >= 3,
                      let whole = chineseNumber(ns.substring(with: m.range(at: 1))),
                      let digit = digitMap[Character(ns.substring(with: m.range(at: 2)))] else { continue }
                let replacement = "\(TxDraft.text(from: whole + Double(digit) / 10))块"
                if let fr = Range(m.range, in: out) { out.replaceSubrange(fr, with: replacement) }
            }
        }
        let patterns: [String] = [
            "([一二两三四五六七八九十百点零〇]{1,8})\\s*(?:块|元)",
            "(?:块|元)\\s*([一二两三四五六七八九十百点零〇]{1,8})"
        ]
        for p in patterns {
            guard let re = try? NSRegularExpression(pattern: p) else { continue }
            let ns = out as NSString
            let matches = re.matches(in: out, range: NSRange(location: 0, length: ns.length)).reversed()
            for m in matches {
                let full = ns.substring(with: m.range)
                let r = m.range(at: 1)
                let numStr = ns.substring(with: r)
                guard let val = chineseNumber(numStr) else { continue }
                let replacement = "\(TxDraft.text(from: val))块"
                if let fr = Range(m.range, in: out) { out.replaceSubrange(fr, with: replacement) }
                _ = full
            }
        }
        return out
    }

    // MARK: 单句解析

    static func parseOne(_ raw: String, categories: [LedgerCategory], accounts: [LedgerAccount], lastAccountId: String?, now: Date = Date()) -> SmartEntryDraft {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return SmartEntryDraft(raw: raw, draft: QuickDraft(dateKey: DateKey.todayKey(now: now)), explanation: "请输入一句话，比如「午饭 35 微信」", confidence: 0)
        }
        let normalized = normalizeChineseAmounts(trimmed)
        var draft = QuickParser.parse(normalized, categories: categories, accounts: accounts, lastAccountId: lastAccountId, now: now)
        var explicit = false

        // 1) 显式分类名命中（如「餐饮」「交通」「咖啡」）
        let pool: [LedgerCategory] = draft.type == .income ? categories.filter { $0.type == .income } : categories.filter { $0.type == .expense }
        if let named = pool.first(where: { !$0.name.isEmpty && trimmed.contains($0.name) && $0.id != draft.categoryId }) {
            draft.categoryId = named.id; explicit = true
        } else if pool.contains(where: { $0.id == draft.categoryId }) && !draft.categoryId.isEmpty {
            // QuickParser 的默认「其他」不算显式分类
            if draft.categoryId != "other" && draft.categoryId != "other_in" { explicit = true }
        }

        // 2) 收入 / 支出显式信号
        let incomeHints = ["收到", "赚了", "进账", "入账", "工资", "奖金", "报销", "退款", "利息", "分红", "收入", "收款"]
        let isIncome = incomeHints.contains { trimmed.contains($0) } || trimmed.hasPrefix("+")
        if isIncome && draft.type != .income {
            draft.type = .income
            let inPool = categories.filter { $0.type == .income }
            if let named = inPool.first(where: { trimmed.contains($0.name) }) { draft.categoryId = named.id }
            else if let guess = QuickParser.guessCategoryId(trimmed, type: .income, categories: categories).nonEmpty { draft.categoryId = guess }
            else if let first = inPool.first { draft.categoryId = first.id }
        }
        if draft.type == .income, draft.categoryId == "other" || draft.categoryId.isEmpty {
            draft.categoryId = categories.first(where: { $0.type == .income && $0.id == "other_in" })?.id ?? (categories.first(where: { $0.type == .income })?.id ?? draft.categoryId)
        }

        // 3) 「N 天前」相对日期（同时支持 3天前 / 三天前）
        if let re = try? NSRegularExpression(pattern: "([0-9一二两三四五六七八九十]{1,3})\\s*天前") {
            let ns = normalized as NSString
            if let m = re.firstMatch(in: normalized, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1 {
                let rawDay = ns.substring(with: m.range(at: 1))
                let days = Int(rawDay) ?? Int(Self.chineseNumber(rawDay) ?? 0)
                if days > 0 {
                    draft.dateKey = DateKey.key(from: DateKey.addDays(-min(365, days), to: now))
                }
            }
        }

        // 4) 账户是否显式命中
        let accountExplicit = accounts.contains(where: { !$0.name.isEmpty && trimmed.contains($0.name) }) ||
            ["微信", "支付宝", "信用卡", "花呗", "银行卡", "现金", "vx", "zfb"].contains(where: { trimmed.lowercased().contains($0) })

        draft.note = draft.note.trimmingCharacters(in: .whitespacesAndNewlines)

        var conf = 0.55
        if draft.amount > 0 { conf += 0.2 }
        if explicit { conf += 0.1 }
        if accountExplicit { conf += 0.1 }
        if draft.dateKey != DateKey.todayKey(now: now) { conf += 0.05 }
        if draft.isValid { conf = min(1, conf) } else { conf = min(conf, 0.3) }

        let accountName = accounts.first(where: { $0.id == draft.accountId })?.name ?? draft.accountId
        let categoryName = categories.first(where: { $0.id == draft.categoryId })?.name ?? "未匹配分类"
        let typeText = draft.type == .income ? "收入" : "支出"
        let dateText = LedgerLocale.relativeDate(draft.dateKey, lang: AppLanguage.zh.rawValue, now: now)
        let exp = "\(typeText) · \(categoryName) · \(accountName) · \(dateText) · ¥\(TxDraft.text(from: draft.amount))"
        return SmartEntryDraft(raw: trimmed, draft: draft, explanation: exp, confidence: conf)
    }

    // MARK: 批量解析（分号 / 换行 / 句号分隔）

    static func splitSegments(_ text: String) -> [String] {
        text.components(separatedBy: CharacterSet(charactersIn: ";\n；。"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static func parseBatch(_ text: String, categories: [LedgerCategory], accounts: [LedgerAccount], lastAccountId: String?, now: Date = Date()) -> [SmartEntryDraft] {
        splitSegments(text).map { parseOne($0, categories: categories, accounts: accounts, lastAccountId: lastAccountId, now: now) }
    }

    /// 把 SmartEntryDraft 转成保存流水用的 TxDraft
    static func txDraft(from entry: SmartEntryDraft) -> TxDraft {
        TxDraft(id: nil, type: entry.draft.type, amountText: TxDraft.text(from: entry.draft.amount), categoryId: entry.draft.categoryId,
                accountId: entry.draft.accountId, toAccountId: "", date: DateKey.date(from: entry.draft.dateKey), note: entry.draft.note)
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
