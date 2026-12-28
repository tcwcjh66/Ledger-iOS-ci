import Foundation
#if canImport(Darwin)
import Darwin
#endif

// MARK: - v7.4 生活体验 × 质量收口引擎
// 纯 Foundation / 可在模拟器与单测直接运行：金额表达式、智能记账记忆、保存筛选、
// 可交互图表数据、规则 2.0、CSV 列映射导入、账单日历预测、续签管家、真机验收、
// 性能门禁、崩溃恢复演练与色盲友好调色板。

// MARK: 1. 金额表达式（12+8、35-6、12×3、100÷4）

struct LedgerExpressionResultV74: Equatable, Sendable {
    var value: Double
    var formatted: String
    var isComplete: Bool
    var error: String?
    var hasOperator: Bool
}

enum LedgerExpressionV74 {
    private static let maxLength = 36

    static func normalize(_ raw: String) -> String {
        var s = raw
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: "−", with: "-")
        s = s.replacingOccurrences(of: " ", with: "")
        s = s.replacingOccurrences(of: ",", with: "")
        s = s.replacingOccurrences(of: "，", with: "")
        return s
    }

    private static func isOperator(_ c: Character) -> Bool { c == "+" || c == "-" || c == "*" || c == "/" }
    private static func displayOperator(_ c: Character) -> Character {
        switch c {
        case "*": return "×"
        case "/": return "÷"
        default: return c
        }
    }

    /// 自定义键盘输入规则：保留最多 8 位整数 + 2 位小数；支持四则运算，运算符以 × ÷ 展示。
    static func append(_ key: String, to raw: String) -> String {
        if key == "AC" || key == "C" { return "" }
        if key == "⌫" {
            guard !raw.isEmpty else { return raw }
            var s = raw
            s.removeLast()
            return s
        }
        if key == "=" { return raw }
        if key.count == 1, let ch = key.first, "+-×÷*/−".contains(ch) {
            guard !raw.isEmpty else { return raw }
            let op = displayOperator(normalize(String(ch)).first ?? ch)
            if let last = raw.last, isOperator(last) || "+-×÷".contains(last) {
                if raw.count == 1 { return raw }
                var s = raw
                s.removeLast()
                s.append(op)
                return s
            }
            guard raw.count < maxLength else { return raw }
            if lastWasDot(raw) {
                var s = raw
                s.removeLast()
                s.append(op)
                return s
            }
            return raw + String(op)
        }
        if key == "." {
            guard raw.count < maxLength else { return raw }
            if raw.isEmpty { return "0." }
            if let last = raw.last, "+-×÷".contains(last) { return raw + "0." }
            let operand = currentOperand(raw)
            if operand.contains(".") { return raw }
            if operand.count >= 8 { return raw }
            return raw + "."
        }
        guard key.count == 1, let ch = key.first, ch >= "0", ch <= "9" else { return raw }
        guard raw.count < maxLength else { return raw }
        let operand = currentOperand(raw)
        if let dot = operand.firstIndex(of: ".") {
            let decimals = operand.distance(from: operand.index(after: dot), to: operand.endIndex)
            if decimals >= 2 { return raw }
            return raw + String(ch)
        }
        if operand == "0" {
            if raw.count == 1 { return String(ch) }
            return String(raw.dropLast()) + String(ch)
        }
        if operand.count >= 8 { return raw }
        return raw + String(ch)
    }

    private static func lastWasDot(_ raw: String) -> Bool { raw.last == "." }

    private static func currentOperand(_ raw: String) -> String {
        let normalized = raw.replacingOccurrences(of: "×", with: "*").replacingOccurrences(of: "÷", with: "/").replacingOccurrences(of: "−", with: "-")
        if let idx = normalized.lastIndex(where: { isOperator($0) }) {
            return String(normalized[normalized.index(after: idx)...])
        }
        return normalized
    }

    static func evaluate(_ raw: String) -> LedgerExpressionResultV74 {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return LedgerExpressionResultV74(value: 0, formatted: "0", isComplete: false, error: nil, hasOperator: false)
        }
        let normalized = normalize(trimmed)
        var parseString = normalized
        var complete = true
        while let last = parseString.last, isOperator(last) {
            parseString.removeLast()
            complete = false
        }
        let hasOperator = parseString.contains { isOperator($0) }
        guard !parseString.isEmpty else {
            return LedgerExpressionResultV74(value: 0, formatted: "0", isComplete: false, error: "incomplete", hasOperator: hasOperator)
        }
        var parser = Parser(chars: Array(parseString))
        guard let value = parser.parse(), parser.atEnd, value.isFinite else {
            return LedgerExpressionResultV74(value: 0, formatted: "0", isComplete: false, error: "invalid", hasOperator: hasOperator)
        }
        let rounded = Money.round2(value)
        let clamped = max(0, rounded)
        return LedgerExpressionResultV74(value: clamped, formatted: TxDraft.text(from: clamped), isComplete: complete, error: complete ? nil : "incomplete", hasOperator: hasOperator)
    }

    private struct Parser {
        let chars: [Character]
        var index = 0
        var atEnd: Bool { index >= chars.count }

        mutating func parse() -> Double? {
            guard var value = parseTerm() else { return nil }
            while let op = peekOperator(), op == "+" || op == "-" {
                index += 1
                guard let rhs = parseTerm() else { return nil }
                value = op == "+" ? value + rhs : value - rhs
            }
            return value
        }

        private mutating func parseTerm() -> Double? {
            guard var value = parseFactor() else { return nil }
            while let op = peekOperator(), op == "*" || op == "/" {
                index += 1
                guard let rhs = parseFactor() else { return nil }
                if op == "*" { value *= rhs }
                else {
                    guard rhs != 0 else { return nil }
                    value /= rhs
                }
            }
            return value
        }

        private mutating func parseFactor() -> Double? {
            guard index < chars.count else { return nil }
            let start = index
            var hasDigit = false
            var hasDot = false
            while index < chars.count {
                let c = chars[index]
                if c.isNumber {
                    hasDigit = true
                    index += 1
                } else if c == "." && !hasDot {
                    hasDot = true
                    index += 1
                } else { break }
            }
            guard hasDigit, index > start else { return nil }
            let text = String(chars[start..<index])
            guard let v = Double(text), v.isFinite else { return nil }
            return v
        }

        private func peekOperator() -> Character? {
            guard index < chars.count else { return nil }
            let c = chars[index]
            return (c == "+" || c == "-" || c == "*" || c == "/") ? c : nil
        }
    }
}

// MARK: 2. 智能记账记忆

struct SmartEntrySuggestionV74: Equatable, Sendable {
    var categoryId: String
    var accountId: String?
    var reason: String
    var score: Int
}

enum SmartEntryMemoryV74 {
    static func suggest(type: TxType, note: String, data: LedgerData, accountId: String? = nil) -> SmartEntrySuggestionV74? {
        guard type != .transfer else { return nil }
        let kind: CategoryKind = type == .income ? .income : .expense
        let valid = Set(data.categories.filter { $0.type == kind }.map(\.id))
        let txs = data.transactions.filter { $0.type == type && valid.contains($0.categoryId ?? "") }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if trimmed.count >= 1 {
            let exact = txs.filter { $0.note.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == trimmed }
            if let newest = exact.max(by: { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }), let cid = newest.categoryId {
                return SmartEntrySuggestionV74(categoryId: cid, accountId: accountId, reason: "sameNote", score: 100)
            }
            let fuzzy = txs.filter { t in
                let n = t.note.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard !n.isEmpty else { return false }
                return n.contains(trimmed) || trimmed.contains(n)
            }
            if !fuzzy.isEmpty {
                var scores: [String: (count: Int, latest: String, createdAt: Date)] = [:]
                for t in fuzzy {
                    guard let cid = t.categoryId else { continue }
                    var entry = scores[cid] ?? (0, "", .distantPast)
                    entry.count += 1
                    if (t.date, t.createdAt) > (entry.latest, entry.createdAt) {
                        entry.latest = t.date
                        entry.createdAt = t.createdAt
                    }
                    scores[cid] = entry
                }
                if let best = scores.max(by: { lhs, rhs in
                    if lhs.value.count != rhs.value.count { return lhs.value.count < rhs.value.count }
                    return (lhs.value.latest, lhs.value.createdAt) < (rhs.value.latest, rhs.value.createdAt)
                }) {
                    return SmartEntrySuggestionV74(categoryId: best.key, accountId: accountId, reason: "similarNote", score: 90)
                }
            }
        }

        let preferredAccount = accountId ?? data.settings.lastAccountId
        if let acc = preferredAccount {
            let scoped = txs.filter { $0.accountId == acc }
            if let newest = scoped.max(by: { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }), let cid = newest.categoryId {
                return SmartEntrySuggestionV74(categoryId: cid, accountId: acc, reason: "lastAccount", score: 60)
            }
        }
        if let newest = txs.max(by: { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) }), let cid = newest.categoryId {
            return SmartEntrySuggestionV74(categoryId: cid, accountId: preferredAccount, reason: "recent", score: 40)
        }
        return nil
    }

    static func lastUsedAccount(data: LedgerData) -> String? {
        if let id = data.settings.lastAccountId, data.spendableAccounts.contains(where: { $0.id == id }) { return id }
        return data.spendableAccounts.first?.id
    }

    static func lastUsedCategoryId(type: TxType, data: LedgerData) -> String? {
        guard type != .transfer else { return nil }
        let kind: CategoryKind = type == .income ? .income : .expense
        let valid = Set(data.categories.filter { $0.type == kind }.map(\.id))
        return data.transactions.filter { $0.type == type && valid.contains($0.categoryId ?? "") }
            .max(by: { ($0.date, $0.createdAt) < ($1.date, $1.createdAt) })?.categoryId
    }
}

// MARK: 3. 保存筛选与自然语言解析

struct SavedSearchV74: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var filter: SearchFilter
    var createdAt: Date
}

enum SavedSearchStoreV74 {
    static let key = "xm.v74.savedSearches"
    static let maxCount = 12

    static func load(from defaults: UserDefaults = .standard) -> [SavedSearchV74] {
        guard let raw = defaults.data(forKey: key) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([SavedSearchV74].self, from: raw)) ?? []
    }

    static func save(_ items: [SavedSearchV74], to defaults: UserDefaults = .standard) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let raw = try? encoder.encode(Array(items.prefix(maxCount))) {
            defaults.set(raw, forKey: key)
        }
    }

    @discardableResult
    static func add(name: String, filter: SearchFilter, to items: inout [SavedSearchV74], now: Date = Date()) -> SavedSearchV74? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !filter.isEmpty else { return nil }
        let clamped = String(trimmed.prefix(24))
        if let idx = items.firstIndex(where: { $0.name == clamped }) {
            items[idx].filter = filter
            items[idx].createdAt = now
            let updated = items.remove(at: idx)
            items.insert(updated, at: 0)
            return updated
        }
        let item = SavedSearchV74(id: "sf_" + UUID().uuidString.prefix(8).lowercased(), name: clamped, filter: filter, createdAt: now)
        items.insert(item, at: 0)
        if items.count > maxCount { items = Array(items.prefix(maxCount)) }
        return item
    }

    static func remove(id: String, from items: inout [SavedSearchV74]) {
        items.removeAll { $0.id == id }
    }

    static func summary(_ filter: SearchFilter) -> String {
        var parts: [String] = []
        if let t = filter.type { parts.append(t.title) }
        if let tag = filter.tag, !tag.isEmpty { parts.append("#\(tag)") }
        if let c = filter.categoryId, !c.isEmpty { parts.append(c) }
        if let a = filter.accountId, !a.isEmpty { parts.append(a) }
        if let mn = filter.minAmount, let mx = filter.maxAmount { parts.append("\(TxDraft.text(from: mn))-\(TxDraft.text(from: mx)) 元") }
        else if let mn = filter.minAmount { parts.append("≥ \(TxDraft.text(from: mn)) 元") }
        else if let mx = filter.maxAmount { parts.append("≤ \(TxDraft.text(from: mx)) 元") }
        if let f = filter.from, let t = filter.to { parts.append("\(f) ~ \(t)") }
        else if let f = filter.from { parts.append("从 \(f)") }
        else if let t = filter.to { parts.append("至 \(t)") }
        let q = filter.query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty { parts.append("“\(q)”") }
        return parts.isEmpty ? "全部流水" : parts.joined(separator: " · ")
    }
}

enum NaturalSearchParserV74 {
    static func parse(_ text: String, now: Date = Date()) -> SearchFilter {
        var filter = SearchFilter()
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return filter }
        let lower = raw.lowercased()
        let today = DateKey.todayKey(now: now)
        let curYM = DateKey.currentYM(now: now)

        if let tag = TagEngine.tags(in: raw).first { filter.tag = tag }

        if lower.contains("收入") || lower.contains("income") { filter.type = .income }
        else if lower.contains("转账") || lower.contains("transfer") { filter.type = .transfer }
        else if lower.contains("支出") || lower.contains("花费") || lower.contains("消费") || lower.contains("expense") { filter.type = .expense }

        if lower.contains("今天") || lower.contains("today") {
            filter.from = today; filter.to = today
        } else if lower.contains("昨天") || lower.contains("yesterday") {
            let y = DateKey.key(from: DateKey.addDays(-1, to: now))
            filter.from = y; filter.to = y
        } else if lower.contains("前天") {
            let y = DateKey.key(from: DateKey.addDays(-2, to: now))
            filter.from = y; filter.to = y
        } else if lower.contains("上个月") || lower.contains("上月") || lower.contains("last month") {
            let ym = DateKey.shiftMonth(curYM, by: -1)
            filter.from = ym + "-01"; filter.to = ym + String(format: "-%02d", DateKey.daysInMonth(ym))
        } else if lower.contains("本月") || lower.contains("这个月") || lower.contains("this month") {
            filter.from = curYM + "-01"; filter.to = today
        } else if lower.contains("今年") || lower.contains("this year") {
            filter.from = String(curYM.prefix(4)) + "-01-01"; filter.to = today
        } else if lower.contains("近7天") || lower.contains("最近7天") || lower.contains("last 7 days") {
            filter.from = DateKey.key(from: DateKey.addDays(-6, to: now)); filter.to = today
        } else if lower.contains("近30天") || lower.contains("最近30天") || lower.contains("last 30 days") {
            filter.from = DateKey.key(from: DateKey.addDays(-29, to: now)); filter.to = today
        }

        if let range = firstCapture(lower, pattern: "(\\d+(?:\\.\\d+)?)\\s*(?:元|块|rmb)?\\s*(?:到|至|-|~)\\s*(\\d+(?:\\.\\d+)?)") {
            if let a = Double(range.0), let b = Double(range.1) { filter.minAmount = min(a, b); filter.maxAmount = max(a, b) }
        } else {
            if let v = firstCapture(lower, pattern: "(?:大于|超过|高于|>|over)\\s*(?:¥|￥)?\\s*(\\d+(?:\\.\\d+)?)"), let d = Double(v.0) { filter.minAmount = d }
            if let v = firstCapture(lower, pattern: "(?:小于|低于|不到|<|under)\\s*(?:¥|￥)?\\s*(\\d+(?:\\.\\d+)?)"), let d = Double(v.0) { filter.maxAmount = d }
            if filter.minAmount == nil, let v = firstCapture(lower, pattern: "(\\d+(?:\\.\\d+)?)\\s*(?:元|块)?\\s*(?:以上|及以上|\\+)"), let d = Double(v.0) { filter.minAmount = d }
            if filter.maxAmount == nil, let v = firstCapture(lower, pattern: "(\\d+(?:\\.\\d+)?)\\s*(?:元|块)?\\s*(?:以下|以内)"), let d = Double(v.0) { filter.maxAmount = d }
        }

        let stopWords = ["支出", "收入", "转账", "花费", "消费", "expense", "income", "transfer", "今天", "昨天", "前天", "today", "yesterday",
                         "本月", "这个月", "this month", "上个月", "上月", "last month", "今年", "this year", "近7天", "最近7天", "近30天", "最近30天",
                         "last 7 days", "last 30 days", "大于", "超过", "高于", "小于", "低于", "不到", "以上", "以下", "以内", "元", "块", "over", "under"]
        var residual = lower
        residual = residual.replacingOccurrences(of: "#[^\\s#]+", with: " ", options: .regularExpression)
        residual = residual.replacingOccurrences(of: "(?:大于|超过|高于|小于|低于|不到|over|under)?\\s*(?:¥|￥)?\\s*\\d+(?:\\.\\d+)?\\s*(?:元|块|rmb)?\\s*(?:以上|及以上|以下|以内|到|至|-|~|\\+)?\\s*(?:¥|￥)?\\s*\\d*(?:\\.\\d+)?\\s*(?:元|块|rmb)?", with: " ", options: [.regularExpression, .caseInsensitive])
        for w in stopWords { residual = residual.replacingOccurrences(of: w, with: " ", options: .caseInsensitive) }
        let cleaned = residual.components(separatedBy: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)).filter { !$0.isEmpty }.joined(separator: " ")
        if !cleaned.isEmpty { filter.query = cleaned }
        return filter
    }

    private static func firstCapture(_ text: String, pattern: String) -> (String, String)? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = text as NSString
        guard let m = regex.firstMatch(in: text, options: [], range: NSRange(location: 0, length: ns.length)) else { return nil }
        let first = m.range(at: 1).location != NSNotFound ? ns.substring(with: m.range(at: 1)) : ""
        let second = m.numberOfRanges > 2 && m.range(at: 2).location != NSNotFound ? ns.substring(with: m.range(at: 2)) : ""
        return (first, second)
    }
}

// MARK: 4. 可交互图表数据

struct ChartDayPointV74: Identifiable, Equatable, Sendable {
    var id: String { dayKey }
    var dayKey: String
    var expense: Double
    var income: Double
    var net: Double
}

struct ChartCategorySliceV74: Identifiable, Equatable, Sendable {
    var id: String
    var categoryId: String?
    var name: String
    var icon: String
    var colorHex: String
    var amount: Double
    var share: Double
    var count: Int
}

struct ChartComparisonV74: Equatable, Sendable {
    var currentYM: String
    var previousYM: String
    var currentExpense: Double
    var previousExpense: Double
    var currentIncome: Double
    var previousIncome: Double
    var expenseChange: Double?
    var incomeChange: Double?
    var sameMonthLastYear: String
    var lastYearExpense: Double
    var lastYearIncome: Double
    var yoyExpenseChange: Double?
    var yoyIncomeChange: Double?
    var momLabel: String
    var yoyLabel: String
}

enum ChartEngineV74 {
    static func dailySeries(transactions: [Tx], from: String, to: String) -> [ChartDayPointV74] {
        guard DateKey.isValidKey(from), DateKey.isValidKey(to), from <= to else { return [] }
        var expenseByDay: [String: Double] = [:]
        var incomeByDay: [String: Double] = [:]
        for tx in transactions where tx.date >= from && tx.date <= to {
            if tx.type == .expense { expenseByDay[tx.date, default: 0] += tx.amount }
            else if tx.type == .income { incomeByDay[tx.date, default: 0] += tx.amount }
        }
        var out: [ChartDayPointV74] = []
        var cursor = DateKey.date(from: from)
        let limit = 370
        while out.count < limit {
            let key = DateKey.key(from: cursor)
            if key > to { break }
            let e = Money.round2(expenseByDay[key] ?? 0)
            let i = Money.round2(incomeByDay[key] ?? 0)
            out.append(ChartDayPointV74(dayKey: key, expense: e, income: i, net: Money.round2(i - e)))
            guard let next = DateKey.calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return out
    }

    static func categoryBreakdown(transactions: [Tx], from: String, to: String, type: TxType, data: LedgerData) -> [ChartCategorySliceV74] {
        let scoped = transactions.filter { $0.type == type && $0.date >= from && $0.date <= to }
        let total = scoped.reduce(0.0) { $0 + $1.amount }
        var groups: [String: (amount: Double, count: Int)] = [:]
        for tx in scoped {
            let key = tx.categoryId ?? "uncategorized"
            var g = groups[key] ?? (0, 0)
            g.amount += tx.amount
            g.count += 1
            groups[key] = g
        }
        return groups.map { key, value -> ChartCategorySliceV74 in
            let cat = data.category(key)
            return ChartCategorySliceV74(
                id: key,
                categoryId: cat?.id,
                name: cat?.name ?? "未分类",
                icon: cat?.icon ?? "✨",
                colorHex: cat?.colorHex ?? "#8E8E93",
                amount: Money.round2(value.amount),
                share: total > 0 ? value.amount / total : 0,
                count: value.count
            )
        }.sorted { lhs, rhs in
            if lhs.amount != rhs.amount { return lhs.amount > rhs.amount }
            return lhs.id < rhs.id
        }
    }

    static func comparison(transactions: [Tx], ym: String) -> ChartComparisonV74 {
        let prev = DateKey.shiftMonth(ym, by: -1)
        let lastYear = DateKey.shiftMonth(ym, by: -12)
        let cur = totals(transactions, ym: ym)
        let pm = totals(transactions, ym: prev)
        let ly = totals(transactions, ym: lastYear)
        return ChartComparisonV74(
            currentYM: ym, previousYM: prev,
            currentExpense: cur.expense, previousExpense: pm.expense,
            currentIncome: cur.income, previousIncome: pm.income,
            expenseChange: change(cur.expense, from: pm.expense),
            incomeChange: change(cur.income, from: pm.income),
            sameMonthLastYear: lastYear, lastYearExpense: ly.expense, lastYearIncome: ly.income,
            yoyExpenseChange: change(cur.expense, from: ly.expense),
            yoyIncomeChange: change(cur.income, from: ly.income),
            momLabel: "\(prev) → \(ym)", yoyLabel: "\(lastYear) → \(ym)"
        )
    }

    static func totals(_ transactions: [Tx], ym: String) -> (expense: Double, income: Double) {
        var e = 0.0, i = 0.0
        for tx in transactions where tx.ym == ym {
            if tx.type == .expense { e += tx.amount }
            else if tx.type == .income { i += tx.amount }
        }
        return (Money.round2(e), Money.round2(i))
    }

    static func change(_ current: Double, from previous: Double) -> Double? {
        guard previous > 0.0001 else { return nil }
        return (current - previous) / previous
    }

    static func transactions(on dayKey: String, in transactions: [Tx]) -> [Tx] {
        transactions.filter { $0.date == dayKey }.sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
    }
}

// MARK: 5. 规则引擎 2.0（多条件 / 正则 / 星期 / 优先级 / 沙盒预演）

struct SmartRuleV74: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var name: String
    var enabled: Bool = true
    var type: TxType = .expense
    var keywords: [String] = []
    var regex: String = ""
    var minAmount: Double? = nil
    var maxAmount: Double? = nil
    var accountId: String? = nil
    var weekdays: [Int] = []
    var targetCategoryId: String
    var priority: Int = 100
}

struct RuleApplicationV74: Identifiable, Equatable, Sendable {
    var id: String { txId + "|" + ruleId }
    var txId: String
    var ruleId: String
    var ruleName: String
    var fromCategoryId: String?
    var toCategoryId: String
    var amount: Double
    var date: String
    var note: String
}

enum SmartRuleEngineV74 {
    static func normalizedKeywords(_ raw: String) -> [String] {
        var seen = Set<String>()
        return raw.components(separatedBy: CharacterSet(charactersIn: ",，;；、\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    static func validateRegex(_ pattern: String) -> Bool {
        guard !pattern.isEmpty else { return true }
        return (try? NSRegularExpression(pattern: pattern)) != nil
    }

    static func match(rule: SmartRuleV74, tx: Tx) -> Bool {
        guard rule.enabled, tx.type == rule.type, !rule.targetCategoryId.isEmpty else { return false }
        if !rule.keywords.isEmpty {
            let note = tx.note.lowercased()
            guard rule.keywords.contains(where: { !$0.isEmpty && note.contains($0.lowercased()) }) else { return false }
        }
        if !rule.regex.isEmpty {
            guard validateRegex(rule.regex) else { return false }
            if tx.note.range(of: rule.regex, options: [.regularExpression, .caseInsensitive]) == nil { return false }
        }
        if let mn = rule.minAmount, tx.amount < mn { return false }
        if let mx = rule.maxAmount, tx.amount > mx { return false }
        if let acc = rule.accountId, !acc.isEmpty, tx.accountId != acc { return false }
        if !rule.weekdays.isEmpty, !rule.weekdays.contains(DateKey.weekdayIndex(tx.date)) { return false }
        return true
    }

    static func ordered(_ rules: [SmartRuleV74]) -> [SmartRuleV74] {
        rules.enumerated().sorted { lhs, rhs in
            if lhs.element.priority != rhs.element.priority { return lhs.element.priority < rhs.element.priority }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    static func firstMatch(rules: [SmartRuleV74], tx: Tx) -> SmartRuleV74? {
        ordered(rules).first { match(rule: $0, tx: tx) }
    }

    static func preview(rules: [SmartRuleV74], transactions: [Tx], categories: [LedgerCategory]) -> [RuleApplicationV74] {
        let valid = Set(categories.map(\.id))
        var out: [RuleApplicationV74] = []
        for tx in transactions.sorted(by: { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }) {
            guard let rule = firstMatch(rules: rules, tx: tx),
                  valid.contains(rule.targetCategoryId),
                  rule.targetCategoryId != tx.categoryId else { continue }
            out.append(RuleApplicationV74(txId: tx.id, ruleId: rule.id, ruleName: rule.name,
                                          fromCategoryId: tx.categoryId, toCategoryId: rule.targetCategoryId,
                                          amount: tx.amount, date: tx.date, note: tx.note))
        }
        return out
    }

    @discardableResult
    static func apply(rules: [SmartRuleV74], to data: inout LedgerData) -> [RuleApplicationV74] {
        let valid = Set(data.categories.map(\.id))
        var apps: [RuleApplicationV74] = []
        for idx in data.transactions.indices {
            let tx = data.transactions[idx]
            guard let rule = firstMatch(rules: rules, tx: tx),
                  valid.contains(rule.targetCategoryId),
                  rule.targetCategoryId != tx.categoryId else { continue }
            apps.append(RuleApplicationV74(txId: tx.id, ruleId: rule.id, ruleName: rule.name,
                                           fromCategoryId: tx.categoryId, toCategoryId: rule.targetCategoryId,
                                           amount: tx.amount, date: tx.date, note: tx.note))
            data.transactions[idx].categoryId = rule.targetCategoryId
        }
        return apps
    }

    static func makeTemplates(data: LedgerData) -> [SmartRuleV74] {
        func cat(_ names: [String], type: CategoryKind = .expense) -> String? {
            data.categories.first { c in c.type == type && names.contains(where: { c.name.contains($0) }) }?.id
        }
        var templates: [SmartRuleV74] = []
        if let food = cat(["餐饮", "food"]) {
            templates.append(SmartRuleV74(id: "tpl_food", name: "餐饮关键词自动归类", type: .expense,
                keywords: ["早餐", "午餐", "晚餐", "奶茶", "咖啡", "外卖", "食堂", "面馆"], targetCategoryId: food, priority: 10))
        }
        if let transport = cat(["交通", "transport"]) {
            templates.append(SmartRuleV74(id: "tpl_transport", name: "出行关键词自动归类", type: .expense,
                keywords: ["地铁", "公交", "打车", "滴滴", "高德", "高铁", "机票", "共享单车"], targetCategoryId: transport, priority: 20))
        }
        if let shopping = cat(["购物", "shopping"]) {
            templates.append(SmartRuleV74(id: "tpl_shopping", name: "网购关键词自动归类", type: .expense,
                keywords: ["淘宝", "京东", "拼多多", "天猫", "唯品会", "抖音商城"], targetCategoryId: shopping, priority: 30))
        }
        if let salary = cat(["工资", "salary"], type: .income) {
            templates.append(SmartRuleV74(id: "tpl_salary", name: "工资收入自动归类", type: .income,
                keywords: ["工资", "薪资", "奖金", "salary"], targetCategoryId: salary, priority: 10))
        }
        return templates
    }
}

enum SmartRuleStoreV74 {
    static let key = "xm.v74.smartRules"

    static func load(from defaults: UserDefaults = .standard) -> [SmartRuleV74] {
        guard let raw = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([SmartRuleV74].self, from: raw)) ?? []
    }

    static func save(_ rules: [SmartRuleV74], to defaults: UserDefaults = .standard) {
        if let raw = try? JSONEncoder().encode(rules) { defaults.set(raw, forKey: key) }
    }

    @discardableResult
    static func upsert(_ rule: SmartRuleV74, into rules: inout [SmartRuleV74]) -> SmartRuleV74 {
        var copy = rule
        if copy.id.isEmpty { copy.id = "rule_" + UUID().uuidString.prefix(8).lowercased() }
        if let idx = rules.firstIndex(where: { $0.id == copy.id }) { rules[idx] = copy }
        else { rules.append(copy) }
        return copy
    }

    static func remove(id: String, from rules: inout [SmartRuleV74]) {
        rules.removeAll { $0.id == id }
    }
}

// MARK: 6. 通用 CSV 列映射导入 / 重复识别

struct CSVColumnMappingV74: Equatable, Sendable {
    var date: Int
    var amount: Int
    var type: Int?
    var note: Int?
    var category: Int?
    var account: Int?
}

struct CSVImportRowV74: Identifiable, Equatable, Sendable {
    var id: String
    var line: Int
    var date: String
    var type: TxType
    var amount: Double
    var note: String
    var categoryId: String
    var accountId: String
    var duplicate: Bool
    var valid: Bool
    var reason: String
    var signature: String
}

struct CSVImportPreviewV74: Equatable, Sendable {
    var headers: [String]
    var mapping: CSVColumnMappingV74?
    var rows: [CSVImportRowV74]
    var validCount: Int
    var duplicateCount: Int
    var invalidCount: Int
    var error: String?

    var importable: [CSVImportRowV74] { rows.filter { $0.valid && !$0.duplicate } }
}

enum CSVImportV74 {
    static let maxRows = 3000

    static func parseRows(_ text: String) -> [[String]] {
        var source = text
        if source.hasPrefix("\u{FEFF}") { source.removeFirst() }
        let chars = Array(source)
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < chars.count, chars[i + 1] == "\"" {
                        field.append("\"")
                        i += 2
                        continue
                    }
                    inQuotes = false
                } else {
                    field.append(c)
                }
            } else if c == "\"" {
                inQuotes = true
            } else if c == "," {
                row.append(field)
                field = ""
            } else if c == "\n" || c == "\r" {
                if c == "\r", i + 1 < chars.count, chars[i + 1] == "\n" { i += 1 }
                row.append(field)
                field = ""
                if row.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) { rows.append(row) }
                row = []
            } else {
                field.append(c)
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            if row.contains(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) { rows.append(row) }
        }
        return rows
    }

    private static func findColumn(_ headers: [String], exact: [String], contains: [String], exclude: [String] = []) -> Int? {
        let lowered = headers.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        // 关键词优先：同一列族里先选更具体的表头（例如「商品」优先于「交易对方」、「收/支」优先于「交易类型」）
        for key in exact {
            if let i = lowered.firstIndex(of: key) { return i }
        }
        for key in contains {
            for (i, s) in lowered.enumerated() {
                if exclude.contains(where: { s.contains($0) }) { continue }
                if s.contains(key) { return i }
            }
        }
        return nil
    }

    static func detectMapping(headers: [String]) -> CSVColumnMappingV74? {
        let cleaned = headers.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let date = findColumn(cleaned, exact: ["交易时间", "交易日期", "付款时间", "记账日期", "日期", "date"], contains: ["交易时间", "交易日期", "付款时间", "记账日期", "日期", "date"]),
              let amount = findColumn(cleaned, exact: ["交易金额", "金额", "金额(元)", "金额（元）", "amount"], contains: ["交易金额", "金额", "amount"], exclude: ["收入", "支出类型", "收/支"])
        else { return nil }
        let type = findColumn(cleaned, exact: ["收/支", "收支", "交易类型", "类型", "type", "direction"], contains: ["收/支", "收支", "交易类型", "direction"])
        let note = findColumn(cleaned, exact: ["商品说明", "商品", "交易对方", "备注", "说明", "description", "note", "merchant", "memo"], contains: ["商品说明", "商品", "交易对方", "备注", "说明", "description", "note", "merchant", "memo"])
        let category = findColumn(cleaned, exact: ["交易分类", "分类", "category"], contains: ["交易分类", "分类", "category"])
        let account = findColumn(cleaned, exact: ["支付方式", "收/付款方式", "账户", "account"], contains: ["支付方式", "付款方式", "账户", "account"])
        return CSVColumnMappingV74(date: date, amount: amount, type: type, note: note, category: category, account: account)
    }

    static func parseDate(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        let datePart: String
        if let space = s.firstIndex(where: { $0 == " " || $0 == "T" }) { datePart = String(s[..<space]) }
        else { datePart = s }
        let normalized = datePart
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ".", with: "-")
            .replacingOccurrences(of: "年", with: "-")
            .replacingOccurrences(of: "月", with: "-")
            .replacingOccurrences(of: "日", with: "")
        let parts = normalized.split(separator: "-").map { Int($0) }
        guard parts.count == 3, let y = parts[0], let m = parts[1], let d = parts[2] else { return nil }
        let key = String(format: "%04d-%02d-%02d", y, m, d)
        return DateKey.isValidKey(key) ? key : nil
    }

    static func parseAmount(_ raw: String) -> Double? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        var negative = false
        if s.contains("(") && s.contains(")") { negative = true }
        s = s.replacingOccurrences(of: "¥", with: "").replacingOccurrences(of: "￥", with: "")
            .replacingOccurrences(of: "$", with: "").replacingOccurrences(of: "€", with: "").replacingOccurrences(of: "£", with: "")
            .replacingOccurrences(of: ",", with: "").replacingOccurrences(of: "，", with: "")
            .replacingOccurrences(of: "元", with: "").replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "(", with: "").replacingOccurrences(of: ")", with: "")
        if s.hasPrefix("-") { negative = true; s.removeFirst() }
        if s.hasPrefix("+") { s.removeFirst() }
        guard let v = Double(s), v.isFinite else { return nil }
        let rounded = Money.round2(abs(v))
        return negative ? -rounded : rounded
    }

    static func signature(date: String, type: TxType, amount: Double, note: String) -> String {
        let n = note.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return "\(date)|\(type.rawValue)|\(String(format: "%.2f", Money.round2(amount)))|\(n)"
    }

    static func preview(csv: String, data: LedgerData, now: Date = Date()) -> CSVImportPreviewV74 {
        let rows = parseRows(csv)
        guard !rows.isEmpty else {
            return CSVImportPreviewV74(headers: [], mapping: nil, rows: [], validCount: 0, duplicateCount: 0, invalidCount: 0, error: "empty")
        }
        var headerIndex = -1
        var bestScore = 0
        var bestMapping: CSVColumnMappingV74?
        for i in 0..<min(rows.count, 30) {
            let headers = rows[i].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            if let m = detectMapping(headers: headers) {
                let joined = headers.joined(separator: "|")
                var score = 10
                for kw in ["日期", "时间", "金额", "收/支", "收支", "商品", "备注", "分类", "交易对方", "支付方式"] where joined.contains(kw) { score += 1 }
                if score > bestScore { bestScore = score; headerIndex = i; bestMapping = m }
            }
        }
        guard headerIndex >= 0, let mapping = bestMapping else {
            return CSVImportPreviewV74(headers: rows.first ?? [], mapping: nil, rows: [], validCount: 0, duplicateCount: 0, invalidCount: 0, error: "mapping")
        }
        let headers = rows[headerIndex].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let existing = Set(data.transactions.map { signature(date: $0.date, type: $0.type, amount: $0.amount, note: $0.note) })
        var seen = Set<String>()
        var out: [CSVImportRowV74] = []
        var valid = 0, dup = 0, invalid = 0
        let defaultAccount = SmartEntryMemoryV74.lastUsedAccount(data: data) ?? data.spendableAccounts.first?.id ?? ""
        let defaultExpense = data.categories.first(where: { $0.type == .expense && $0.name.contains("其他") })?.id ?? data.categories.first(where: { $0.type == .expense })?.id ?? ""
        let defaultIncome = data.categories.first(where: { $0.type == .income && $0.name.contains("其他") })?.id ?? data.categories.first(where: { $0.type == .income })?.id ?? ""

        for rowIdx in (headerIndex + 1)..<rows.count {
            if out.count >= maxRows { break }
            let cols = rows[rowIdx]
            func col(_ idx: Int?) -> String {
                guard let idx, idx >= 0, idx < cols.count else { return "" }
                return cols[idx].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let line = rowIdx + 1
            let dateRaw = col(mapping.date)
            let amountRaw = col(mapping.amount)
            let typeRaw = col(mapping.type)
            let noteRaw = col(mapping.note)
            let categoryRaw = col(mapping.category)
            let accountRaw = col(mapping.account)
            if dateRaw.isEmpty && amountRaw.isEmpty && noteRaw.isEmpty { continue }
            guard let dateKey = parseDate(dateRaw) else {
                invalid += 1
                out.append(CSVImportRowV74(id: "line-\(line)", line: line, date: dateRaw, type: .expense, amount: 0, note: noteRaw, categoryId: "", accountId: "", duplicate: false, valid: false, reason: "date", signature: ""))
                continue
            }
            guard let parsedAmount = parseAmount(amountRaw) else {
                invalid += 1
                out.append(CSVImportRowV74(id: "line-\(line)", line: line, date: dateKey, type: .expense, amount: 0, note: noteRaw, categoryId: "", accountId: "", duplicate: false, valid: false, reason: "amount", signature: ""))
                continue
            }
            if typeRaw.contains("不计收支") || typeRaw.lowercased().contains("neutral") {
                invalid += 1
                out.append(CSVImportRowV74(id: "line-\(line)", line: line, date: dateKey, type: .expense, amount: abs(parsedAmount), note: noteRaw, categoryId: "", accountId: "", duplicate: false, valid: false, reason: "neutral", signature: ""))
                continue
            }
            var type: TxType = .expense
            let tr = typeRaw.lowercased()
            if tr.contains("收入") || tr.contains("income") || tr.contains("收款") { type = .income }
            else if tr.contains("支出") || tr.contains("expense") || tr.contains("付款") { type = .expense }
            else if parsedAmount < 0 { type = .expense }
            else if parsedAmount >= 0 && mapping.type == nil && (tr.contains("转入") || tr.contains("入账")) { type = .income }
            let amount = Money.round2(abs(parsedAmount))
            if amount <= 0 {
                invalid += 1
                out.append(CSVImportRowV74(id: "line-\(line)", line: line, date: dateKey, type: type, amount: 0, note: noteRaw, categoryId: "", accountId: "", duplicate: false, valid: false, reason: "amount", signature: ""))
                continue
            }

            // 分类匹配：优先分类列，其次备注中包含的分类名
            var categoryId = ""
            let pool = data.categories.filter { ($0.type == .expense ? CategoryKind.expense : CategoryKind.income) == (type == .income ? .income : .expense) }
            let probe = (categoryRaw + " " + noteRaw).lowercased()
            if let hit = pool.first(where: { !$0.name.isEmpty && probe.contains($0.name.lowercased()) }) { categoryId = hit.id }
            if categoryId.isEmpty {
                categoryId = type == .income ? defaultIncome : defaultExpense
            }
            // 账户匹配
            var accountId = ""
            if !accountRaw.isEmpty, let acc = data.spendableAccounts.first(where: { !accountRaw.isEmpty && ($0.name.contains(accountRaw) || accountRaw.contains($0.name)) }) {
                accountId = acc.id
            }
            if accountId.isEmpty { accountId = defaultAccount }

            let note = noteRaw.isEmpty ? (categoryRaw.isEmpty ? "CSV 导入" : categoryRaw) : noteRaw
            let sig = signature(date: dateKey, type: type, amount: amount, note: note)
            let isDup = existing.contains(sig) || seen.contains(sig)
            seen.insert(sig)
            if isDup { dup += 1 } else { valid += 1 }
            out.append(CSVImportRowV74(id: "line-\(line)", line: line, date: dateKey, type: type, amount: amount,
                                       note: note, categoryId: categoryId, accountId: accountId,
                                       duplicate: isDup, valid: true, reason: isDup ? "duplicate" : "", signature: sig))
        }
        return CSVImportPreviewV74(headers: headers, mapping: mapping, rows: out, validCount: valid, duplicateCount: dup, invalidCount: invalid, error: nil)
    }

    static func makeDrafts(from preview: CSVImportPreviewV74) -> [TxDraft] {
        preview.importable.map { row in
            TxDraft(id: nil, type: row.type, amountText: TxDraft.text(from: row.amount), categoryId: row.categoryId,
                    accountId: row.accountId, toAccountId: "", date: DateKey.date(from: row.date), note: row.note)
        }
    }
}

// MARK: 7. 账单日历与现金流预测 30 / 60 天

enum CashEventKindV74: String, Codable, Sendable {
    case recurring, installment, debt, baseline
}

struct CashEventV74: Identifiable, Equatable, Sendable {
    var id: String
    var dayKey: String
    var title: String
    var amount: Double       // 正数入账，负数支出
    var kind: CashEventKindV74
    var icon: String
}

struct CashDayV74: Identifiable, Equatable, Sendable {
    var id: String { dayKey }
    var dayKey: String
    var inflow: Double
    var outflow: Double
    var net: Double
    var balance: Double
    var events: [CashEventV74]
}

struct CashForecastV74: Equatable, Sendable {
    var startDay: String
    var endDay: String
    var days: Int
    var openingBalance: Double
    var events: [CashEventV74]
    var points: [CashDayV74]
    var endBalance: Double
    var minBalance: Double
    var minBalanceDay: String?
    var shortfallDay: String?
    var totalInflow: Double
    var totalOutflow: Double
    var baselineDaily: Double
}

enum CashForecastEngineV74 {
    static func liquidOpeningBalance(data: LedgerData) -> Double {
        let accounts = data.accounts.filter { $0.id != Vault.id && !$0.isCredit }
        return Money.round2(accounts.reduce(0.0) { $0 + LedgerMath.accountBalance($1, in: data.transactions) })
    }

    static func recentAverageDailyExpense(data: LedgerData, now: Date = Date()) -> Double {
        let today = DateKey.calendar.startOfDay(for: now)
        guard let start = DateKey.calendar.date(byAdding: .day, value: -29, to: today) else { return 0 }
        let startKey = DateKey.key(from: start)
        let endKey = DateKey.key(from: now)
        let total = data.transactions.filter { $0.type == .expense && $0.date >= startKey && $0.date <= endKey }.reduce(0.0) { $0 + $1.amount }
        return Money.round2(total / 30.0)
    }

    static func forecast(data: LedgerData, debts: [Debt] = [], installments: [InstallmentPlan] = [],
                          averageDailyExpense: Double? = nil, days: Int = 30, now: Date = Date()) -> CashForecastV74 {
        let horizon = max(1, min(180, days))
        let opening = liquidOpeningBalance(data: data)
        var dayKeys: [String] = []
        var cursor = now
        for _ in 0..<horizon {
            dayKeys.append(DateKey.key(from: cursor))
            cursor = DateKey.addDays(1, to: cursor)
        }
        let daySet = Set(dayKeys)
        var events: [CashEventV74] = []

        // 周期规则
        for rule in data.recurring where rule.enabled && rule.amount > 0 {
            for dayKey in dayKeys {
                let ym = String(dayKey.prefix(7))
                if rule.sinceYM > ym { continue }
                let dueDay = min(max(1, rule.day), DateKey.daysInMonth(ym))
                if DateKey.dayOfMonth(dayKey) != dueDay { continue }
                let signed = rule.type == .income ? rule.amount : -rule.amount
                let title = rule.note.isEmpty ? (data.category(rule.categoryId)?.name ?? "周期账单") : rule.note
                events.append(CashEventV74(id: "rec-\(rule.id)-\(dayKey)", dayKey: dayKey, title: title,
                                           amount: Money.round2(signed), kind: .recurring,
                                           icon: data.category(rule.categoryId)?.icon ?? "🔁"))
            }
        }
        // 分期
        for plan in installments where !plan.isFinished {
            let dueDayBase = min(max(1, DateKey.dayOfMonth(DateKey.key(from: plan.createdAt))), 28)
            for k in 0..<plan.remainingMonths {
                let ym = DateKey.shiftMonth(plan.startYM, by: plan.paidMonths + k)
                let d = min(dueDayBase, DateKey.daysInMonth(ym))
                let dayKey = ym + String(format: "-%02d", d)
                guard daySet.contains(dayKey) else { continue }
                events.append(CashEventV74(id: "inst-\(plan.id)-\(ym)", dayKey: dayKey, title: plan.name,
                                           amount: -plan.monthly, kind: .installment, icon: plan.icon))
            }
        }
        // 借入（我欠别人）到期还款
        for debt in debts where !debt.settled && debt.direction == .borrow {
            if let key = debt.dueDateKey, daySet.contains(key) {
                events.append(CashEventV74(id: "debt-\(debt.id)", dayKey: key, title: "还款 · \(debt.counterparty)",
                                           amount: -debt.remaining, kind: .debt, icon: "🤝"))
            }
        }
        // 日常开销基线（扣除周期支出后均摊）
        let baseline: Double
        if let given = averageDailyExpense {
            baseline = max(0, Money.round2(given))
        } else {
            let avg = recentAverageDailyExpense(data: data, now: now)
            let recMonthly = data.recurring.filter { $0.enabled && $0.type == .expense }.reduce(0.0) { $0 + $1.amount }
            baseline = max(0, Money.round2(avg - recMonthly / 30.0))
        }
        if baseline > 0.009 {
            for dayKey in dayKeys {
                events.append(CashEventV74(id: "base-\(dayKey)", dayKey: dayKey, title: "日常开销", amount: -baseline, kind: .baseline, icon: "🪙"))
            }
        }
        events.sort { lhs, rhs in
            if lhs.dayKey != rhs.dayKey { return lhs.dayKey < rhs.dayKey }
            if lhs.kind.rawValue != rhs.kind.rawValue { return lhs.kind.rawValue < rhs.kind.rawValue }
            return lhs.title < rhs.title
        }
        var points: [CashDayV74] = []
        var balance = opening
        var minBalance = opening
        var minDay: String? = dayKeys.first
        var shortfallDay: String? = nil
        var totalInflow = 0.0, totalOutflow = 0.0
        for dayKey in dayKeys {
            let todays = events.filter { $0.dayKey == dayKey }
            let inflow = Money.round2(todays.filter { $0.amount > 0 }.reduce(0.0) { $0 + $1.amount })
            let outflow = Money.round2(-todays.filter { $0.amount < 0 }.reduce(0.0) { $0 + $1.amount })
            let net = Money.round2(inflow - outflow)
            balance = Money.round2(balance + net)
            totalInflow += inflow
            totalOutflow += outflow
            if balance < minBalance { minBalance = balance; minDay = dayKey }
            if balance < 0 && shortfallDay == nil { shortfallDay = dayKey }
            points.append(CashDayV74(dayKey: dayKey, inflow: inflow, outflow: outflow, net: net, balance: balance, events: todays))
        }
        return CashForecastV74(startDay: dayKeys.first ?? DateKey.todayKey(now: now), endDay: dayKeys.last ?? DateKey.todayKey(now: now),
                               days: horizon, openingBalance: opening, events: events, points: points, endBalance: balance,
                               minBalance: Money.round2(minBalance), minBalanceDay: minDay, shortfallDay: shortfallDay,
                               totalInflow: Money.round2(totalInflow), totalOutflow: Money.round2(totalOutflow), baselineDaily: baseline)
    }
}

// MARK: 8. 免费签名 7 天续签管家 2.0

enum RenewalStateV74: String, Codable, Sendable {
    case notRegistered, active, dueSoon, expiringToday, expired
}

struct RenewalRecordV74: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var signedAt: Date
    var note: String
}

struct RenewalStatusV74: Equatable, Sendable {
    var state: RenewalStateV74
    var signedAt: Date?
    var expiresAt: Date?
    var daysLeft: Int?
    var hoursLeft: Double?
}

enum RenewalTrackerV74 {
    static let lifetimeDays = 7
    static let lifetimeSeconds: TimeInterval = 7 * 24 * 3600
    static let signedAtKey = "xm.v74.renewal.signedAt"
    static let historyKey = "xm.v74.renewal.history"
    static let reminderEnabledKey = "xm.v74.renewal.reminderEnabled"

    static func status(signedAt: Date?, now: Date = Date()) -> RenewalStatusV74 {
        guard let signedAt else {
            return RenewalStatusV74(state: .notRegistered, signedAt: nil, expiresAt: nil, daysLeft: nil, hoursLeft: nil)
        }
        let expires = signedAt.addingTimeInterval(lifetimeSeconds)
        let hours = expires.timeIntervalSince(now) / 3600.0
        let cal = DateKey.calendar
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: expires)).day ?? 0
        let state: RenewalStateV74
        if expires <= now { state = .expired }
        else if days <= 0 { state = .expiringToday }
        else if days <= 2 { state = .dueSoon }
        else { state = .active }
        return RenewalStatusV74(state: state, signedAt: signedAt, expiresAt: expires, daysLeft: days, hoursLeft: max(0, hours))
    }

    static func status(now: Date = Date(), defaults: UserDefaults = .standard) -> RenewalStatusV74 {
        status(signedAt: loadSignedAt(defaults: defaults), now: now)
    }

    static func reminderDates(signedAt: Date, calendar: Calendar = DateKey.calendar) -> [Date] {
        let expires = signedAt.addingTimeInterval(lifetimeSeconds)
        var out: [Date] = []
        for offset in [-2, -1, 0] {
            guard let day = calendar.date(byAdding: .day, value: offset, to: expires) else { continue }
            var comps = calendar.dateComponents([.year, .month, .day], from: day)
            comps.hour = 10
            comps.minute = 0
            comps.second = 0
            guard let fire = calendar.date(from: comps), fire > signedAt else { continue }
            out.append(fire)
        }
        return out
    }

    static func loadSignedAt(defaults: UserDefaults = .standard) -> Date? {
        defaults.object(forKey: signedAtKey) as? Date
    }

    static func loadHistory(defaults: UserDefaults = .standard) -> [RenewalRecordV74] {
        guard let raw = defaults.data(forKey: historyKey) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([RenewalRecordV74].self, from: raw)) ?? []
    }

    @discardableResult
    static func markRenewed(at date: Date = Date(), note: String = "", defaults: UserDefaults = .standard) -> RenewalStatusV74 {
        var history = loadHistory(defaults: defaults)
        let record = RenewalRecordV74(id: "ren-" + String(Int(date.timeIntervalSince1970)), signedAt: date, note: note)
        history.removeAll { $0.id == record.id }
        history.insert(record, at: 0)
        history = Array(history.prefix(20))
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let raw = try? encoder.encode(history) { defaults.set(raw, forKey: historyKey) }
        defaults.set(date, forKey: signedAtKey)
        return status(signedAt: date, now: date)
    }

    static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: signedAtKey)
        defaults.removeObject(forKey: historyKey)
    }
}

// MARK: 9. 真机验收中心（P0 清单 + 自动检查 + 可分享报告）

struct AcceptanceCheckV74: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var detail: String
    var passed: Bool
    var isManual: Bool
}

struct AcceptanceReportV74: Equatable, Sendable {
    var checks: [AcceptanceCheckV74]
    var passedCount: Int
    var totalCount: Int
    var manualRemaining: Int
    var readyForRelease: Bool
    var text: String
}

enum AcceptanceEngineV74 {
    static let manualItems: [(id: String, title: String, detail: String)] = [
        ("device_paired", "iPhone 连接并信任电脑", "数据线连接后解锁手机并点「信任」，Sideloadly 能识别设备"),
        ("install_ok", "Sideloadly 覆盖安装成功", "使用免费 Apple ID 签名安装，桌面图标与名称 Ledger 正常"),
        ("launch_ok", "冷启动不闪退", "从桌面点击图标可进入首页，无白屏或闪退"),
        ("clear_sample", "清空示例数据正常", "我的 → 清空全部后账单为 0，分类与账户保留"),
        ("add_expense", "记一笔与表达式正常", "用键盘输入 12+8 保存为 20，编辑删除后列表同步刷新"),
        ("import_backup", "导入与恢复备份正常", "导出备份后清空再导入，金额、分类与设置完整恢复"),
        ("widget_watch", "小组件与 Apple Watch 同步", "桌面小组件刷新，Watch App 可打开并读取快照"),
        ("renewal_ok", "7 天续签流程可执行", "续签后在续签管家标记已续签，记录保留且数据不丢")
    ]

    static func autoChecks(data: LedgerData, backupsCount: Int, now: Date = Date()) -> [AcceptanceCheckV74] {
        let health = DataHealthV73.audit(data, now: now)
        let hasData = !data.accounts.isEmpty && !data.categories.isEmpty
        return [
            AcceptanceCheckV74(id: "auto_schema", title: "数据结构版本正常", detail: "schema \(data.schemaVersion) / 当前 \(SyncBundle.currentSchemaVersion)", passed: hasData && data.schemaVersion >= SyncBundle.currentSchemaVersion, isManual: false),
            AcceptanceCheckV74(id: "auto_sample", title: "已脱离示例账本", detail: data.settings.isSample ? "当前仍是示例账本" : "正在使用真实账本", passed: !data.settings.isSample, isManual: false),
            AcceptanceCheckV74(id: "auto_health", title: "数据健康分达标", detail: "健康分 \(health.score) / 100", passed: health.score >= 80, isManual: false),
            AcceptanceCheckV74(id: "auto_backup", title: "已有可用本地备份", detail: backupsCount > 0 ? "已有 \(backupsCount) 份自动备份" : "尚未生成自动备份", passed: backupsCount > 0, isManual: false)
        ]
    }

    static func checks(data: LedgerData, backupsCount: Int, manualDone: Set<String>, now: Date = Date()) -> [AcceptanceCheckV74] {
        let manual = manualItems.map { AcceptanceCheckV74(id: $0.id, title: $0.title, detail: $0.detail, passed: manualDone.contains($0.id), isManual: true) }
        return autoChecks(data: data, backupsCount: backupsCount, now: now) + manual
    }

    static func report(data: LedgerData, backupsCount: Int, manualDone: Set<String>, appVersion: String, now: Date = Date()) -> AcceptanceReportV74 {
        let all = checks(data: data, backupsCount: backupsCount, manualDone: manualDone, now: now)
        let passed = all.filter(\.passed).count
        let manualRemaining = all.filter { $0.isManual && !$0.passed }.count
        let autoOK = all.filter { !$0.isManual }.allSatisfy(\.passed)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        var lines: [String] = [
            "Ledger v\(appVersion) 真机验收报告",
            "生成时间：\(formatter.string(from: now))",
            "通过：\(passed)/\(all.count) · 待真机确认：\(manualRemaining) 项",
            ""
        ]
        for c in all {
            lines.append("\(c.passed ? "[✓]" : "[ ]") \(c.isManual ? "真机" : "自动") · \(c.title) — \(c.detail)")
        }
        lines.append("")
        lines.append("说明：自动项由 App 本地检查；真机项需连接 iPhone 用 Sideloadly 安装后逐项确认。")
        return AcceptanceReportV74(checks: all, passedCount: passed, totalCount: all.count, manualRemaining: manualRemaining,
                                   readyForRelease: autoOK && manualRemaining == 0, text: lines.joined(separator: "\n"))
    }

    static func loadManualDone(defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: "xm.v74.acceptance.manual") ?? [])
    }

    static func saveManualDone(_ done: Set<String>, defaults: UserDefaults = .standard) {
        defaults.set(Array(done).sorted(), forKey: "xm.v74.acceptance.manual")
    }
}

// MARK: 10. 性能门禁 / 快照回归 / 崩溃恢复演练

struct CrashDrillResultV74: Equatable, Sendable {
    var backupBytes: Int
    var encodedOK: Bool
    var restoredMatches: Bool
    var truncatedRejected: Bool
    var fingerprint: String
    var passed: Bool
    var summary: String
}

struct PerformanceReportV74: Equatable, Sendable {
    var launchMs: Double
    var launchPassed: Bool
    var aggregateMs: Double
    var aggregatePassed: Bool
    var roundTripMs: Double
    var roundTripPassed: Bool
    var memoryMB: Double
    var memoryPassed: Bool
    var dataFingerprint: String
    var snapshotStable: Bool
    var overallPassed: Bool
    var summary: String
}

enum PerformanceGateV74 {
    static let launchBudgetMs = 2500.0
    static let aggregateBudgetMs = 3000.0
    static let roundTripBudgetMs = 1500.0
    static let memoryBudgetMB = 300.0

    static func currentMemoryMB() -> Double {
        #if canImport(Darwin)
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let result: kern_return_t = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), rebound, &count)
            }
        }
        if result == KERN_SUCCESS { return Double(info.resident_size) / 1024.0 / 1024.0 }
        #endif
        return 0
    }

    static func evaluate(data: LedgerData, launchMs: Double?, measuredMemoryMB: Double? = nil) -> PerformanceReportV74 {
        let launch = max(0, launchMs ?? 0)
        let bench = LedgerFastAggregate.benchmark(data: data, label: "v7.4 性能门禁", budgetMs: aggregateBudgetMs)
        let start = Date()
        var roundTripOK = false
        var decoded: LedgerData? = nil
        if let raw = try? BackupCodec.encodeJSON(data), let back = try? BackupCodec.decodeJSON(raw) {
            decoded = back
            roundTripOK = true
        }
        let roundTripMs = max(0, Date().timeIntervalSince(start) * 1000)
        let fp = DataHealthV73.fingerprint(data)
        let stable = decoded.map { DataHealthV73.fingerprint($0) == fp } ?? false
        let mem = measuredMemoryMB ?? currentMemoryMB()
        let launchOK = launchMs != nil && launch <= launchBudgetMs
        let aggregateOK = bench.elapsedMs <= aggregateBudgetMs
        let roundTripPassed = roundTripOK && roundTripMs <= roundTripBudgetMs
        let memoryOK = mem <= memoryBudgetMB
        let overall = launchOK && aggregateOK && roundTripPassed && memoryOK && stable
        let summary = "启动 \(String(format: "%.0f", launch)) ms / 聚合 \(String(format: "%.1f", bench.elapsedMs)) ms / 备份往返 \(String(format: "%.1f", roundTripMs)) ms / 内存 \(String(format: "%.1f", mem)) MB · \(overall ? "全部达标" : "有项目未达标")"
        return PerformanceReportV74(launchMs: launch, launchPassed: launchOK, aggregateMs: bench.elapsedMs, aggregatePassed: aggregateOK,
                                    roundTripMs: roundTripMs, roundTripPassed: roundTripPassed, memoryMB: mem, memoryPassed: memoryOK,
                                    dataFingerprint: fp, snapshotStable: stable, overallPassed: overall, summary: summary)
    }

    static func crashRecoveryDrill(data: LedgerData) -> CrashDrillResultV74 {
        let fp = DataHealthV73.fingerprint(data)
        guard let raw = try? BackupCodec.encodeJSON(data) else {
            return CrashDrillResultV74(backupBytes: 0, encodedOK: false, restoredMatches: false, truncatedRejected: false, fingerprint: fp, passed: false, summary: "备份编码失败")
        }
        let decoded = try? BackupCodec.decodeJSON(raw)
        let matches = decoded.map { DataHealthV73.fingerprint($0) == fp } ?? false
        let truncated = raw.prefix(max(1, raw.count / 2))
        let rejected = (try? BackupCodec.decodeJSON(Data(truncated))) == nil
        let passed = matches && rejected
        return CrashDrillResultV74(backupBytes: raw.count, encodedOK: true, restoredMatches: matches, truncatedRejected: rejected, fingerprint: fp, passed: passed,
                                   summary: "备份 \(raw.count) 字节 · 恢复一致 \(matches ? "是" : "否") · 截断损坏拒绝 \(rejected ? "是" : "否")")
    }
}

// MARK: 11. 无障碍色盲友好调色板与对比度审计

struct ContrastAuditV74: Equatable, Sendable {
    var ratio: Double
    var passesAA: Bool
    var passesAAA: Bool
    var grade: String
}

enum A11yPaletteV74 {
    struct Token: Identifiable, Equatable, Sendable {
        var id: String { name }
        var name: String
        var icon: String
        var standardHex: String
        var colorBlindHex: String
    }

    static let tokens: [Token] = [
        Token(name: "支出 / 餐饮", icon: "🍜", standardHex: "#FF9F0A", colorBlindHex: "#E69F00"),
        Token(name: "成功 / 收入", icon: "💰", standardHex: "#34C759", colorBlindHex: "#009E73"),
        Token(name: "警告 / 超支", icon: "⚠️", standardHex: "#FF453A", colorBlindHex: "#D55E00"),
        Token(name: "主色 / 交通", icon: "🚌", standardHex: "#0A7CFF", colorBlindHex: "#0072B2"),
        Token(name: "辅助 / 娱乐", icon: "🎮", standardHex: "#AF52DE", colorBlindHex: "#CC79A7"),
        Token(name: "信息 / 日用", icon: "🧴", standardHex: "#30B0C7", colorBlindHex: "#56B4E9")
    ]

    static func hex(for token: Token, colorBlind: Bool) -> String { colorBlind ? token.colorBlindHex : token.standardHex }

    static func parseHex(_ hex: String) -> (r: Double, g: Double, b: Double)? {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = Int(s, radix: 16) else { return nil }
        return (Double((v >> 16) & 0xFF) / 255.0, Double((v >> 8) & 0xFF) / 255.0, Double(v & 0xFF) / 255.0)
    }

    static func relativeLuminance(_ hex: String) -> Double {
        guard let c = parseHex(hex) else { return 0 }
        func channel(_ x: Double) -> Double { x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b)
    }

    static func contrastRatio(_ a: String, _ b: String) -> Double {
        let la = relativeLuminance(a), lb = relativeLuminance(b)
        let hi = max(la, lb), lo = min(la, lb)
        return (hi + 0.05) / (lo + 0.05)
    }

    static func auditText(on hex: String, background: String = "#FFFFFF") -> ContrastAuditV74 {
        let ratio = contrastRatio(hex, background)
        let grade: String
        if ratio >= 7 { grade = "AAA" }
        else if ratio >= 4.5 { grade = "AA" }
        else if ratio >= 3 { grade = "AA Large" }
        else { grade = "不足" }
        return ContrastAuditV74(ratio: ratio, passesAA: ratio >= 4.5, passesAAA: ratio >= 7, grade: grade)
    }

    /// 把浅色填充色加深到在白底上至少达到 4.5:1，用于正文文字与图表标签。
    static func readableOnWhite(_ hex: String) -> String {
        guard parseHex(hex) != nil else { return hex }
        if contrastRatio(hex, "#FFFFFF") >= 4.5 { return hex }
        guard let c = parseHex(hex) else { return hex }
        var factor = 1.0
        var candidate = hex
        while factor > 0.15 {
            factor -= 0.05
            let r = Int((c.r * factor * 255).rounded())
            let g = Int((c.g * factor * 255).rounded())
            let b = Int((c.b * factor * 255).rounded())
            candidate = String(format: "#%02X%02X%02X", max(0, r), max(0, g), max(0, b))
            if contrastRatio(candidate, "#FFFFFF") >= 4.5 { return candidate }
        }
        return "#1D3B66"
    }
}

// MARK: 12. v7.4 双语补充表

extension L10n {
    static let v74Table: [String: String] = [
        "体验与质量中心": "Experience & Quality Hub",
        "体验与质量": "Experience & Quality",
        "生活体验 × 质量收口": "Daily Experience × Quality Polish",
        "记一笔 2.0": "Quick Add 2.0",
        "保存筛选 2.0": "Saved Filters 2.0",
        "可交互图表": "Interactive Charts",
        "规则引擎 2.0": "Rules 2.0",
        "导入预览 2.0": "Import Preview 2.0",
        "账单日历预测": "Bill Calendar Forecast",
        "续签管家 2.0": "Renewal Manager 2.0",
        "真机验收中心": "Device Acceptance Center",
        "性能门禁": "Performance Gates",
        "色盲友好调色板": "Color-Blind Palette"
    ]

    static func t74(_ key: String, _ lang: String) -> String {
        guard lang == AppLanguage.en.rawValue else { return key }
        return v74Table[key] ?? table[key] ?? v73Table[key] ?? key
    }
}