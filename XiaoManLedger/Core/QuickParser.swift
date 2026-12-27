import Foundation

// MARK: - 一句话记账解析器（本地规则，不联网、不调用大模型；与网页版 1:1 移植）

struct QuickDraft: Equatable, Sendable {
    var type: TxType = .expense
    var amount: Double = 0
    var categoryId: String = ""
    var accountId: String = ""
    var dateKey: String = ""
    var note: String = ""
    var isValid: Bool { amount > 0 && !accountId.isEmpty && !categoryId.isEmpty }
}

enum QuickParser {

    private struct Rule {
        let id: String
        let pattern: String
    }

    private static let catRules: [Rule] = [
        Rule(id: "food", pattern: "奶茶|咖啡|瑞幸|蜜雪|星巴克|喜茶|果茶|饮品|饮料|可乐|矿泉水|早饭|早餐|午饭|午餐|晚饭|晚餐|夜宵|宵夜|吃饭|食堂|外卖|火锅|烧烤|麻辣烫|螺蛳粉|炸鸡|汉堡|面条|米粉|米线|快餐|聚餐|下午茶|零食|水果|饭"),
        Rule(id: "transport", pattern: "地铁|公交|打车|滴滴|出租车|网约车|高铁|火车|机票|加油|停车|单车|车费|路费"),
        Rule(id: "daily", pattern: "抽纸|纸巾|洗发水|沐浴露|牙膏|洗衣液|日用|垃圾袋|快递"),
        Rule(id: "study", pattern: "打印|买书|课程|文具|考试|报名|资料|网课|教材|书"),
        Rule(id: "medical", pattern: "药|医院|挂号|体检|看病|感冒|牙科"),
        Rule(id: "phone", pattern: "话费|流量|宽带|充话费"),
        Rule(id: "housing", pattern: "房租|水费|电费|物业|燃气|宿舍|住宿|水电"),
        Rule(id: "fun", pattern: "电影|游戏|会员|KTV|唱歌|剧本杀|演唱会|门票|娱乐|网吧|桌游"),
        Rule(id: "clothes", pattern: "衣服|鞋|裤子|外套|裙子|帽子|袜子|服饰"),
        Rule(id: "gift", pattern: "礼物|请客|人情|随礼|份子|发红包|红包"),
        Rule(id: "shopping", pattern: "淘宝|京东|拼多多|购物|网购|超市|商场|便利店|买了|买")
    ]

    private static let incomeRules: [Rule] = [
        Rule(id: "salary", pattern: "工资|发薪|薪水|薪资"),
        Rule(id: "allowance", pattern: "生活费"),
        Rule(id: "parttime", pattern: "兼职|外快|副业|劳务"),
        Rule(id: "invest", pattern: "理财|利息|收益|分红|基金|股票"),
        Rule(id: "redpacket", pattern: "收红包|领红包|抢红包|红包收入|收到.{0,2}红包|红包")
    ]

    private static let incomePattern = "工资|发薪|薪水|薪资|生活费|兼职|外快|副业|收入|进账|入账|理财|利息|收益|分红|收红包|领红包|抢红包|退款|报销"

    private static let aliasRules: [Rule] = [
        Rule(id: "wx", pattern: "微信|vx|wechat"),
        Rule(id: "alipay", pattern: "支付宝|zfb|余额宝"),
        Rule(id: "credit", pattern: "信用卡|花呗|白条"),
        Rule(id: "bank", pattern: "银行卡|储蓄卡|建行|工行|招行|中行|农行"),
        Rule(id: "cash", pattern: "现金|现钱")
    ]

    // MARK: 正则工具

    private static func rx(_ pattern: String, ignoreCase: Bool = false) -> NSRegularExpression {
        // 模式均为代码内常量，编译失败属于开发期错误
        (try? NSRegularExpression(pattern: pattern, options: ignoreCase ? [.caseInsensitive] : [])) ?? (try! NSRegularExpression(pattern: ""))
    }

    private static func contains(_ pattern: String, _ s: String, ignoreCase: Bool = false) -> Bool {
        rx(pattern, ignoreCase: ignoreCase).firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }

    private static func captures(_ pattern: String, _ s: String) -> [String] {
        let re = rx(pattern)
        guard let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return [] }
        return (1..<m.numberOfRanges).map { i in
            Range(m.range(at: i), in: s).map { String(s[$0]) } ?? ""
        }
    }

    private static func firstMatch(_ pattern: String, _ s: String, ignoreCase: Bool = false) -> String? {
        let re = rx(pattern, ignoreCase: ignoreCase)
        guard let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let r = Range(m.range, in: s) else { return nil }
        return String(s[r])
    }

    private static func replaceAll(_ pattern: String, in s: String, with tpl: String) -> String {
        rx(pattern).stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: tpl)
    }

    private static func replaceFirst(_ literal: String, in s: String, with tpl: String) -> String {
        guard let r = s.range(of: literal) else { return s }
        return s.replacingCharacters(in: r, with: tpl)
    }

    // MARK: 主解析

    static func parse(_ text: String, categories: [LedgerCategory], accounts: [LedgerAccount], lastAccountId: String?, now: Date = Date()) -> QuickDraft {
        let s = " " + text.trimmingCharacters(in: .whitespacesAndNewlines) + " "
        let todayKey = DateKey.key(from: now)
        var draft = QuickDraft(dateKey: todayKey)

        // 1. 日期
        if contains("大前天", s) { draft.dateKey = DateKey.key(from: DateKey.addDays(-3, to: now)) }
        else if contains("前天", s) { draft.dateKey = DateKey.key(from: DateKey.addDays(-2, to: now)) }
        else if contains("昨天|昨晚|昨日", s) { draft.dateKey = DateKey.key(from: DateKey.addDays(-1, to: now)) }
        let dm = captures("(\\d{1,2})月(\\d{1,2})[日号]", s)
        if dm.count == 2, let m = Int(dm[0]), let d = Int(dm[1]), (1...12).contains(m), (1...31).contains(d) {
            let y = DateKey.calendar.component(.year, from: now)
            let candidate = String(format: "%04d-%02d-%02d", y, m, d)
            if candidate <= todayKey, DateKey.date(from: candidate) <= DateKey.date(from: todayKey) { draft.dateKey = candidate }
        }
        var work = replaceAll("大前天|前天|昨天|昨晚|昨日|今天|今晚|(\\d{1,2})月(\\d{1,2})[日号]", in: s, with: " ")

        // 2. 金额
        var amount = 0.0
        var amountText: String?
        if let lit = firstMatch("(?:¥|￥)\\s*(\\d+(?:\\.\\d+)?)", work),
           let num = captures("(?:¥|￥)\\s*(\\d+(?:\\.\\d+)?)", lit).first {
            amount = Double(num) ?? 0; amountText = lit
        } else if let lit = firstMatch("(\\d+(?:\\.\\d+)?)\\s*(?:元|块钱|块|rmb)", work, ignoreCase: true),
                  let num = captures("(\\d+(?:\\.\\d+)?)", lit).first {
            amount = Double(num) ?? 0; amountText = lit
        } else {
            let re = rx("\\d+(?:\\.\\d+)?")
            let ns = work as NSString
            var best: Double = 0; var bestText: String?
            for m in re.matches(in: work, range: NSRange(location: 0, length: ns.length)) where m.numberOfRanges > 0 {
                let t = ns.substring(with: m.range)
                if let v = Double(t), v > best { best = v; bestText = t }
            }
            amount = best; amountText = bestText
        }
        if let t = amountText, !t.isEmpty { work = replaceFirst(t, in: work, with: " ") }
        draft.amount = Money.round2(amount.isFinite ? amount : 0)

        // 3. 收支类型 & 分类
        var type = TxType.expense
        var catId = ""
        let isIncomeWord = contains(incomePattern, work)
        if isIncomeWord, let rule = incomeRules.first(where: { contains($0.pattern, work, ignoreCase: true) }) {
            type = .income; catId = rule.id
        } else if let rule = catRules.first(where: { contains($0.pattern, work, ignoreCase: true) }) {
            catId = rule.id
        }
        draft.type = type
        if catId.isEmpty || !categories.contains(where: { $0.id == catId }) {
            if type == .income {
                catId = categories.contains { $0.id == "other_in" } ? "other_in" : (categories.first?.id ?? "")
            } else {
                catId = categories.contains { $0.id == "other" } ? "other" : (categories.first?.id ?? "")
            }
        }
        draft.categoryId = catId

        // 4. 账户
        let spendable = accounts.filter { $0.id != Vault.id }
        var matchedAccount: (id: String, matched: String)?
        if let acc = spendable.first(where: { !$0.name.isEmpty && work.contains($0.name) }) {
            matchedAccount = (acc.id, acc.name)
        } else {
            for alias in aliasRules where spendable.contains(where: { $0.id == alias.id }) {
                if let m = firstMatch(alias.pattern, work, ignoreCase: true) {
                    matchedAccount = (alias.id, m); break
                }
            }
        }
        if let acc = matchedAccount {
            draft.accountId = acc.id
            work = replaceFirst(acc.matched, in: work, with: " ")
        } else if let last = lastAccountId, spendable.contains(where: { $0.id == last }) {
            draft.accountId = last
        } else if type == .income, spendable.contains(where: { $0.id == "bank" }), contains("银行卡|卡", work) {
            draft.accountId = "bank"
            work = replaceAll("银行卡|卡", in: work, with: " ")
        }
        if draft.accountId.isEmpty, let first = spendable.first { draft.accountId = first.id }

        // 5. 备注
        var note = replaceAll("[，。,.!！?？:：;；~～\\-—]", in: work, with: " ")
        note = replaceAll("\\s+", in: note, with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = note.range(of: "^(在|用|花了|花|付了|付|给了|给|买|充了|充)\\s*", options: .regularExpression) {
            note.removeSubrange(r)
        }
        note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if note.count > 18 { note = String(note.prefix(18)) }
        draft.note = note
        return draft
    }

    // MARK: 供账单导入 / OCR 复用的分类推荐

    /// 按内置关键词规则猜一个分类 id；命中不了返回 ""（调用方再回退到“其他”）
    static func guessCategoryId(_ text: String, type: TxType, categories: [LedgerCategory]) -> String {
        let isIncome = type == .income
        let rules = isIncome ? incomeRules : catRules
        let pool = categories.filter { $0.type == (isIncome ? .income : .expense) }
        for r in rules {
            if contains(r.pattern, text), let c = pool.first(where: { $0.id == r.id }) { return c.id }
        }
        if isIncome, let c = pool.first(where: { $0.id == "other_in" }) { return c.id }
        if !isIncome, let c = pool.first(where: { $0.id == "other" }) { return c.id }
        return pool.first?.id ?? ""
    }
}
