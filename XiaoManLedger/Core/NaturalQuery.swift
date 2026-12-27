import Foundation

// MARK: - v3.7 自然语言查账（纯 Foundation 离线解析，不联网、不接 AI 也能用）

enum QueryScope: Equatable, Sendable {
    case today, yesterday, thisWeek, lastWeek, thisMonth, lastMonth, thisYear, lastDays(Int), all

    var title: String {
        switch self {
        case .today: return "今天"
        case .yesterday: return "昨天"
        case .thisWeek: return "本周"
        case .lastWeek: return "上周"
        case .thisMonth: return "本月"
        case .lastMonth: return "上月"
        case .thisYear: return "今年"
        case .lastDays(let n): return "最近 \(n) 天"
        case .all: return "全部时间"
        }
    }
}

enum QueryKind: Equatable, Sendable {
    case total(type: TxType)      // 某时间段的支出 / 收入
    case categoryTotal(type: TxType, categoryId: String, categoryName: String)
    case topCategory              // 花得最多的分类
    case largestExpense           // 最大一笔支出
    case count(type: TxType)      // 笔数
    case balance                  // 结余 = 收入 - 支出
    case budgetLeft               // 本月预算剩余
    case netWorth                 // 净资产（含投资）
    case keyword(keyword: String) // 备注关键词搜索
    case help
}

struct QueryRequest: Equatable, Sendable {
    var scope: QueryScope
    var kind: QueryKind
    var raw: String
}

struct QueryAnswer: Equatable, Sendable {
    var text: String
    var amount: Double?
    var scopeTitle: String
    var matchedCount: Int
    var suggestions: [String]
}

enum NaturalQueryEngine {

    static let sampleQueries: [String] = [
        "今天花了多少",
        "本月餐饮花了多少",
        "这个月预算还剩多少",
        "今年花得最多的分类",
        "本月最大一笔支出",
        "本月收入多少",
        "这个月几笔支出",
        "我的净资产是多少",
        "搜索 瑞幸"
    ]

    // MARK: 解析

    static func parse(_ raw: String, categories: [LedgerCategory], now: Date = Date()) -> QueryRequest {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        let scope = parseScope(lower, now: now)

        if text.isEmpty { return QueryRequest(scope: scope, kind: .help, raw: text) }
        if lower.contains("帮助") || lower == "help" || lower == "?" { return QueryRequest(scope: scope, kind: .help, raw: text) }
        if lower.contains("净资产") || lower.contains("总资产") || lower.contains("身价") {
            return QueryRequest(scope: .all, kind: .netWorth, raw: text)
        }
        if lower.contains("预算") && (lower.contains("剩") || lower.contains("余") || lower.contains("还有") || lower.contains("多少")) {
            return QueryRequest(scope: .thisMonth, kind: .budgetLeft, raw: text)
        }
        if let kw = extractKeyword(text) {
            return QueryRequest(scope: scope, kind: .keyword(keyword: kw), raw: text)
        }
        let type: TxType = lower.contains("收入") || lower.contains("赚") || lower.contains("进账") ? .income : .expense
        if lower.contains("几笔") || lower.contains("多少笔") || lower.contains("笔数") || lower.contains("次数") {
            return QueryRequest(scope: scope, kind: .count(type: type), raw: text)
        }
        if lower.contains("结余") || lower.contains("攒") || lower.contains("存下") || lower.contains("净赚") {
            return QueryRequest(scope: scope, kind: .balance, raw: text)
        }
        if lower.contains("最多") || lower.contains("哪类") || lower.contains("哪个分类") || lower.contains("分类排行") || lower.contains("花在") || lower.contains("消费排行") {
            return QueryRequest(scope: scope, kind: .topCategory, raw: text)
        }
        if lower.contains("最大") || lower.contains("最贵") || lower.contains("最高") || lower.contains("最狠") {
            return QueryRequest(scope: scope, kind: .largestExpense, raw: text)
        }
        // 分类命中：优先匹配更长的分类名，避免“餐”误命中
        let catType: CategoryKind = type == .income ? .income : .expense
        let candidates = categories.filter { $0.type == catType && !$0.name.isEmpty }.sorted { $0.name.count > $1.name.count }
        for c in candidates where text.contains(c.name) {
            return QueryRequest(scope: scope, kind: .categoryTotal(type: type, categoryId: c.id, categoryName: c.name), raw: text)
        }
        return QueryRequest(scope: scope, kind: .total(type: type), raw: text)
    }

    static func parseScope(_ lower: String, now: Date = Date()) -> QueryScope {
        if lower.contains("去年") { return .lastDays(365) }
        if lower.contains("今年") || lower.contains("本年") || lower.contains("年度") { return .thisYear }
        if lower.contains("上个月") || lower.contains("上月") { return .lastMonth }
        if lower.contains("这个月") || lower.contains("本月") || lower.contains("这月") { return .thisMonth }
        if lower.contains("上周") || lower.contains("上个星期") { return .lastWeek }
        if lower.contains("这周") || lower.contains("本周") || lower.contains("这个星期") { return .thisWeek }
        if lower.contains("昨天") || lower.contains("昨日") { return .yesterday }
        if lower.contains("今天") || lower.contains("今日") { return .today }
        if let n = extractRecentDays(lower) { return .lastDays(n) }
        if lower.contains("全部") || lower.contains("所有") || lower.contains("一共") || lower.contains("总共") || lower.contains("累计") { return .all }
        return .thisMonth
    }

    private static func extractRecentDays(_ s: String) -> Int? {
        // 匹配 “最近7天 / 近 30 天 / 最近一周”
        let chars = Array(s)
        for (i, ch) in chars.enumerated() where ch == "近" {
            var j = i + 1
            var digits = ""
            while j < chars.count, chars[j].isNumber { digits.append(chars[j]); j += 1 }
            if let n = Int(digits), n > 0, n <= 3650 { return n }
            let tail = String(chars[min(j, chars.count - 1)...])
            if tail.contains("一周") || tail.contains("星期") { return 7 }
            if tail.contains("半月") { return 15 }
            if tail.contains("一个月") || tail.contains("一月") { return 30 }
        }
        return nil
    }

    private static func extractKeyword(_ text: String) -> String? {
        for leader in ["搜索", "搜一下", "查一下", "找一下", "搜", "查", "找"] {
            if let r = text.range(of: leader) {
                let tail = String(text[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                let cleaned = tail.trimmingCharacters(in: CharacterSet(charactersIn: "，。,.!！?？:：\"“”'’"))
                if cleaned.count >= 1, cleaned.count <= 20 { return cleaned }
            }
        }
        return nil
    }

    // MARK: 回答

    static func answer(_ raw: String, data: LedgerData, investments: [InvestmentHolding] = [],
                       debts: [Debt] = [], now: Date = Date()) -> QueryAnswer {
        let req = parse(raw, categories: data.categories, now: now)
        let scopeTitle = req.scope.title
        let filtered = filter(txs: data.transactions, scope: req.scope, now: now)

        switch req.kind {
        case .help:
            return QueryAnswer(text: "我可以查：今天/本周/本月/今年花了多少、某个分类花了多少、花得最多的分类、最大一笔、几笔支出、收入、结余、预算还剩多少、净资产，以及“搜索 瑞幸”按备注找账。",
                               amount: nil, scopeTitle: "帮助", matchedCount: 0, suggestions: sampleQueries)

        case .total(let type):
            let list = filtered.filter { $0.type == type && $0.goalId == nil }
            let sum = Money.round2(list.reduce(0) { $0 + $1.amount })
            let label = type == .expense ? "支出" : "收入"
            let avg = list.isEmpty ? 0 : sum / Double(list.count)
            let extra = list.isEmpty ? "" : "，共 \(list.count) 笔，笔均 \(Money.symbol(avg))"
            return QueryAnswer(text: "\(scopeTitle)\(label)共 \(Money.symbol(sum))\(extra)。", amount: sum,
                               scopeTitle: scopeTitle, matchedCount: list.count, suggestions: followUps(scopeTitle))

        case .categoryTotal(let type, let categoryId, let categoryName):
            let list = filtered.filter { $0.type == type && $0.categoryId == categoryId && $0.goalId == nil }
            let sum = Money.round2(list.reduce(0) { $0 + $1.amount })
            let label = type == .expense ? "支出" : "收入"
            let share = total(for: type, in: filtered)
            let ratio = share > 0 ? String(format: "，占\(label)的 %.0f%%", sum / share * 100) : ""
            let empty = list.isEmpty ? "（这段时间还没有记录）" : ""
            return QueryAnswer(text: "\(scopeTitle)「\(categoryName)」\(label) \(Money.symbol(sum))，共 \(list.count) 笔\(ratio)\(empty)。",
                               amount: sum, scopeTitle: scopeTitle, matchedCount: list.count,
                               suggestions: ["\(scopeTitle)花得最多的分类", "\(scopeTitle)总支出多少", "看\(scopeTitle)报表"])

        case .topCategory:
            let list = filtered.filter { $0.type == .expense && $0.goalId == nil }
            var byCat: [String: (sum: Double, count: Int)] = [:]
            for tx in list {
                let key = tx.categoryId ?? "none"
                byCat[key, default: (0, 0)].sum += tx.amount
                byCat[key, default: (0, 0)].count += 1
            }
            guard let top = byCat.max(by: { $0.value.sum < $1.value.sum }) else {
                return QueryAnswer(text: "\(scopeTitle)还没有支出记录，先记一笔吧 ✍️", amount: nil, scopeTitle: scopeTitle, matchedCount: 0, suggestions: sampleQueries)
            }
            let name = data.categoryName(top.key == "none" ? nil : top.key)
            let icon = data.category(top.key == "none" ? nil : top.key)?.icon ?? "🧾"
            let totalExpense = total(for: .expense, in: filtered)
            let pct = totalExpense > 0 ? top.value.sum / totalExpense * 100 : 0
            let second = byCat.filter { $0.key != top.key }.max { $0.value.sum < $1.value.sum }
            let runner = second.map { "，第二名是「\(data.categoryName($0.key == "none" ? nil : $0.key))」\(Money.symbol($0.value.sum))" } ?? ""
            return QueryAnswer(text: "\(scopeTitle)花得最多的是 \(icon)「\(name)」：\(Money.symbol(Money.round2(top.value.sum)))，\(top.value.count) 笔，占 \(String(format: "%.0f%%", pct))\(runner)。",
                               amount: Money.round2(top.value.sum), scopeTitle: scopeTitle, matchedCount: top.value.count,
                               suggestions: ["\(scopeTitle)\(name)花了多少", "\(scopeTitle)最大一笔支出", "\(scopeTitle)预算还剩多少"])

        case .largestExpense:
            let list = filtered.filter { $0.type == .expense && $0.goalId == nil }
            guard let top = list.max(by: { $0.amount < $1.amount }) else {
                return QueryAnswer(text: "\(scopeTitle)还没有支出记录。", amount: nil, scopeTitle: scopeTitle, matchedCount: 0, suggestions: sampleQueries)
            }
            let cat = data.categoryName(top.categoryId)
            let note = top.note.trimmingCharacters(in: .whitespacesAndNewlines)
            let noteText = note.isEmpty ? "" : "「\(note)」"
            return QueryAnswer(text: "\(scopeTitle)最大一笔支出是 \(Money.symbol(top.amount))：\(cat)\(noteText)，发生在 \(top.date)。",
                               amount: top.amount, scopeTitle: scopeTitle, matchedCount: 1,
                               suggestions: ["\(scopeTitle)\(cat)花了多少", "\(scopeTitle)总支出多少"])

        case .count(let type):
            let list = filtered.filter { $0.type == type && $0.goalId == nil }
            let label = type == .expense ? "支出" : "收入"
            let avg = list.isEmpty ? 0 : list.reduce(0) { $0 + $1.amount } / Double(list.count)
            let avgText = list.isEmpty ? "" : "，合计 \(Money.symbol(Money.round2(list.reduce(0) { $0 + $1.amount })))，笔均 \(Money.symbol(Money.round2(avg)))"
            return QueryAnswer(text: "\(scopeTitle)共 \(list.count) 笔\(label)\(avgText)。", amount: Double(list.count),
                               scopeTitle: scopeTitle, matchedCount: list.count,
                               suggestions: ["\(scopeTitle)支出多少", "\(scopeTitle)收入多少"])

        case .balance:
            let inc = total(for: .income, in: filtered)
            let exp = total(for: .expense, in: filtered)
            let net = Money.round2(inc - exp)
            let word = net >= 0 ? "结余" : "超支"
            return QueryAnswer(text: "\(scopeTitle)收入 \(Money.symbol(inc))，支出 \(Money.symbol(exp))，\(word) \(Money.symbol(abs(net)))。",
                               amount: net, scopeTitle: scopeTitle, matchedCount: filtered.count,
                               suggestions: ["\(scopeTitle)收入多少", "\(scopeTitle)支出多少"])

        case .budgetLeft:
            let budget = data.settings.totalBudget
            let spent = Money.round2(data.transactions.filter { $0.type == .expense && $0.goalId == nil && $0.date.hasPrefix(DateKey.currentYM(now: now)) }.reduce(0) { $0 + $1.amount })
            let left = Money.round2(budget - spent)
            let ratio = budget > 0 ? spent / budget : 0
            let state = left >= 0 ? "还可花 \(Money.symbol(left))" : "已超支 \(Money.symbol(-left))"
            return QueryAnswer(text: "本月预算 \(Money.symbol(budget))，已花 \(Money.symbol(spent))（\(String(format: "%.0f%%", ratio * 100))），\(state)。",
                               amount: left, scopeTitle: "本月", matchedCount: 1,
                               suggestions: ["本月支出多少", "本月花得最多的分类", "本月最大一笔支出"])

        case .netWorth:
            let nw = LedgerMath.netWorth(accounts: data.accounts, txs: data.transactions)
            let inv = investments.filter { $0.kind != .deposit || true }
            let invValue = InvestmentEngine.summary(inv, now: now).marketValue
            let receivable = Money.round2(debts.filter { $0.direction == .lend && !$0.settled }.reduce(0) { $0 + $1.remaining })
            let payable = Money.round2(debts.filter { $0.direction == .borrow && !$0.settled }.reduce(0) { $0 + $1.remaining })
            let net = Money.round2(nw.net + invValue + receivable - payable)
            return QueryAnswer(text: "当前净资产约 \(Money.symbol(net))：账户净资产 \(Money.symbol(nw.net))，投资市值 \(Money.symbol(invValue))，应收 \(Money.symbol(receivable))，待还 \(Money.symbol(payable))。",
                               amount: net, scopeTitle: "全部时间", matchedCount: data.transactions.count,
                               suggestions: ["本月支出多少", "本月预算还剩多少", "今年花得最多的分类"])

        case .keyword(let keyword):
            let key = keyword.lowercased()
            let list = filtered.filter { $0.type == .expense && $0.goalId == nil && ($0.note.lowercased().contains(key) || data.categoryName($0.categoryId).lowercased().contains(key)) }
            let sum = Money.round2(list.reduce(0) { $0 + $1.amount })
            guard !list.isEmpty else {
                return QueryAnswer(text: "\(scopeTitle)没有找到包含「\(keyword)」的支出，换个关键词或说“全部时间搜索 \(keyword)”试试。",
                                   amount: 0, scopeTitle: scopeTitle, matchedCount: 0, suggestions: ["全部时间搜索 \(keyword)", "本月支出多少"])
            }
            let latest = list.sorted { $0.date > $1.date }.prefix(3).map { "\($0.date.suffix(5)) \(Money.symbol($0.amount))" }.joined(separator: "、")
            return QueryAnswer(text: "\(scopeTitle)包含「\(keyword)」的支出共 \(list.count) 笔，合计 \(Money.symbol(sum))；最近：\(latest)。",
                               amount: sum, scopeTitle: scopeTitle, matchedCount: list.count,
                               suggestions: ["全部时间搜索 \(keyword)", "\(scopeTitle)总支出多少"])
        }
    }

    private static func followUps(_ scope: String) -> [String] {
        ["\(scope)花得最多的分类", "\(scope)最大一笔支出", "\(scope)预算还剩多少"]
    }

    private static func total(for type: TxType, in txs: [Tx]) -> Double {
        Money.round2(txs.filter { $0.type == type && $0.goalId == nil }.reduce(0) { $0 + $1.amount })
    }

    // MARK: 时间范围

    static func filter(txs: [Tx], scope: QueryScope, now: Date = Date()) -> [Tx] {
        guard let range = range(for: scope, now: now) else { return txs }
        return txs.filter { $0.date >= range.start && $0.date <= range.end }
    }

    static func range(for scope: QueryScope, now: Date = Date()) -> (start: String, end: String)? {
        let cal = DateKey.calendar
        let today = cal.startOfDay(for: now)
        func key(_ d: Date) -> String { DateKey.key(from: d) }
        func add(_ d: Date, _ days: Int) -> Date { cal.date(byAdding: .day, value: days, to: d) ?? d }
        switch scope {
        case .today:
            return (key(today), key(today))
        case .yesterday:
            let y = add(today, -1)
            return (key(y), key(y))
        case .thisWeek:
            let wd = cal.component(.weekday, from: today) // 1 = Sunday
            let offset = (wd + 5) % 7 // Monday = 0
            let start = add(today, -offset)
            return (key(start), key(today))
        case .lastWeek:
            let wd = cal.component(.weekday, from: today)
            let offset = (wd + 5) % 7
            let thisStart = add(today, -offset)
            return (key(add(thisStart, -7)), key(add(thisStart, -1)))
        case .thisMonth:
            let comps = cal.dateComponents([.year, .month], from: today)
            let start = cal.date(from: comps) ?? today
            return (key(start), key(today))
        case .lastMonth:
            let comps = cal.dateComponents([.year, .month], from: today)
            guard let startThis = cal.date(from: comps),
                  let startLast = cal.date(byAdding: .month, value: -1, to: startThis),
                  let endLast = cal.date(byAdding: .day, value: -1, to: startThis) else { return nil }
            return (key(startLast), key(endLast))
        case .thisYear:
            let comps = DateComponents(year: cal.component(.year, from: today), month: 1, day: 1)
            let start = cal.date(from: comps) ?? today
            return (key(start), key(today))
        case .lastDays(let n):
            let count = max(1, n)
            return (key(add(today, -(count - 1))), key(today))
        case .all:
            return nil
        }
    }
}
