import Foundation

// MARK: - 自动记账 2.0：支付截图 OCR 文本 → 结构化账单（纯 Foundation，可单测）

enum PaymentSource: String, Codable, CaseIterable, Sendable {
    case wechat = "微信支付"
    case alipay = "支付宝"
    case unionpay = "云闪付"
    case applepay = "Apple Pay"
    case bank = "银行短信"
    case unknown = "通用票据"

    var icon: String {
        switch self {
        case .wechat: return "💬"
        case .alipay: return "🔵"
        case .unionpay: return "💳"
        case .applepay: return "🍎"
        case .bank: return "🏦"
        case .unknown: return "🧾"
        }
    }
}

struct PaymentSlip: Identifiable, Codable, Equatable, Sendable {
    var id: UUID = UUID()
    var source: PaymentSource
    var amount: Double
    var merchant: String
    var dateKey: String
    var kind: TxType
    var confidence: Double
    var fingerprint: String
    var rawText: String
    var categoryHint: String?

    var confidenceLabel: String {
        if confidence >= 0.85 { return "高置信" }
        if confidence >= 0.6 { return "可核对" }
        return "待确认"
    }
}

enum AutoCategoryHints {
    private static let rules: [([String], String)] = [
        (["餐", "饭", "面", "粉", "奶茶", "咖啡", "火锅", "烧烤", "外卖", "麦当劳", "肯德基", "星巴克", "瑞幸", "蜜雪", "美团", "饿了么"], "餐饮"),
        (["地铁", "公交", "打车", "滴滴", "高德", "铁路", "火车", "高铁", "机票", "航空", "停车", "加油", "充电", "共享单车"], "交通"),
        (["超市", "便利店", "盒马", "山姆", "沃尔玛", "永辉", "美宜佳", "7-11", "全家", "罗森", "淘宝", "京东", "拼多多", "抖音商城", "天猫"], "购物"),
        (["电影", "游戏", "视频", "音乐", "会员", "KTV", "演出", "门票", "景区", "乐园"], "娱乐"),
        (["房租", "物业", "水费", "电费", "燃气", "宽带", "话费", "中国移动", "中国联通", "中国电信"], "居住"),
        (["医院", "药", "诊所", "体检", "挂号", "医保"], "医疗"),
        (["书店", "图书", "课程", "学费", "培训", "文具", "打印"], "学习"),
        (["工资", "薪资", "奖金", "报销", "退款", "红包", "收款", "转入"], "收入")
    ]

    static func hint(for text: String) -> String? {
        let t = text.lowercased()
        for (keys, name) in rules where keys.contains(where: { t.contains($0.lowercased()) }) {
            return name
        }
        return nil
    }
}

enum PaymentSlipParser {
    // MARK: 文本预处理
    static func normalize(_ raw: String) -> String {
        var s = raw
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{3000}", with: " ")
            .replacingOccurrences(of: "：", with: ":")
            .replacingOccurrences(of: "，", with: ",")
            .replacingOccurrences(of: "￥", with: "¥")
        // 全角数字 / 小数点 → 半角
        let full = Array("０１２３４５６７８９．")
        let half = Array("0123456789.")
        var out = ""
        for ch in s {
            if let i = full.firstIndex(of: ch) { out.append(half[i]) } else { out.append(ch) }
        }
        s = out
        return s
    }

    static func lines(_ raw: String) -> [String] {
        normalize(raw)
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    // MARK: 主入口：支持一张截图多笔账单
    static func parse(text: String, defaultDate: Date = Date()) -> [PaymentSlip] {
        let normalized = normalize(text)
        guard normalized.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 else { return [] }
        let blocks = splitBlocks(normalized)
        var slips: [PaymentSlip] = []
        if blocks.count > 1 {
            for b in blocks {
                if let s = parseSingle(text: b, defaultDate: defaultDate) { slips.append(s) }
            }
        }
        if slips.isEmpty, let one = parseSingle(text: normalized, defaultDate: defaultDate) { slips.append(one) }
        // 指纹去重（同页重复内容只保留一条）
        var seen = Set<String>()
        return slips.filter { seen.insert($0.fingerprint).inserted }
    }

    /// 多笔凭证拆分：按分隔线 / 空行 / 新的支付抬头拆分
    static func splitBlocks(_ raw: String) -> [String] {
        let normalized = normalize(raw)
        // 1) 显式分隔线或空行
        let rawLines = normalized.components(separatedBy: .newlines)
        var groups: [String] = []
        var cur: [String] = []
        let headerPatterns = ["微信支付", "支付宝", "账单详情", "支付成功", "付款成功", "交易成功", "云闪付", "银行短信"]
        func flush() {
            let joined = cur.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty { groups.append(joined) }
            cur = []
        }
        for line in rawLines {
            let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.isEmpty || t.allSatisfy({ $0 == "-" || $0 == "=" || $0 == "—" }) {
                flush()
                continue
            }
            let isHeader = headerPatterns.contains { t == $0 || t.hasPrefix($0 + "账单") || t == $0 + "账单详情" }
            if isHeader && !cur.isEmpty {
                // 当前块已经有金额信息才切分，避免把“微信支付”标题和“账单详情”拆成两块
                let curText = cur.joined(separator: "\n")
                if hasAmountKeyword(curText) { flush() }
            }
            cur.append(t)
        }
        flush()
        // 只有一块时再尝试按金额关键字出现次数切（针对无空行拼接的多张凭证）
        if groups.count <= 1 {
            let all = normalized
            let pattern = "(?m)(?=(?:微信支付|支付宝|付款成功|支付成功|交易成功|云闪付)[^\\n]{0,12}\\n)"
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let ns = all as NSString
                var cuts: [Int] = []
                regex.enumerateMatches(in: all, range: NSRange(location: 0, length: ns.length)) { m, _, _ in
                    if let r = m?.range, r.location > 0 { cuts.append(r.location) }
                }
                if !cuts.isEmpty {
                    let sorted = Array(Set(cuts)).sorted()
                    var parts: [String] = []
                    var last = 0
                    for c in sorted {
                        if c > last { parts.append(ns.substring(with: NSRange(location: last, length: c - last))) }
                        last = c
                    }
                    if last < ns.length { parts.append(ns.substring(from: last)) }
                    let useful = parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { hasAmountKeyword($0) }
                    if useful.count > 1 { return useful }
                }
            }
        }
        return groups.filter { hasAmountKeyword($0) || groups.count == 1 }
    }

    private static func hasAmountKeyword(_ text: String) -> Bool {
        let keys = ["实付", "实际支付", "付款金额", "支付金额", "合计", "总计", "应付", "交易金额", "消费金额", "扣款金额", "金额"]
        return keys.contains { text.contains($0) }
    }

    // MARK: 单笔解析
    static func parseSingle(text raw: String, defaultDate: Date = Date()) -> PaymentSlip? {
        let text = normalize(raw)
        let rows = lines(text)
        guard !rows.isEmpty else { return nil }

        let source = detectSource(text)
        let kind = detectKind(text)
        let amountInfo = extractAmount(rows: rows, text: text)
        guard let amount = amountInfo.amount, amount > 0, amount < 100_000_000 else { return nil }

        let dateInfo = extractDate(rows: rows, text: text, defaultDate: defaultDate)
        let merchant = extractMerchant(rows: rows, text: text, source: source)
        let hint = AutoCategoryHints.hint(for: merchant + " " + text)

        var confidence = 0.32
        if amountInfo.fromKeyword { confidence += 0.26 }
        if dateInfo.explicit { confidence += 0.14 }
        if !merchant.isEmpty && merchant != source.rawValue + "消费" { confidence += 0.16 }
        if source != .unknown { confidence += 0.08 }
        if hint != nil { confidence += 0.04 }
        confidence = min(0.98, max(0.2, (confidence * 100).rounded() / 100))

        let fp = fingerprint(source: source, amount: amount, merchant: merchant, dateKey: dateInfo.key, kind: kind)
        return PaymentSlip(
            source: source, amount: amount, merchant: merchant, dateKey: dateInfo.key,
            kind: kind, confidence: confidence, fingerprint: fp, rawText: text, categoryHint: hint
        )
    }

    static func detectSource(_ text: String) -> PaymentSource {
        let t = text.lowercased()
        if t.contains("微信") || t.contains("wechat") || t.contains("财付通") { return .wechat }
        if t.contains("支付宝") || t.contains("alipay") || t.contains("蚂蚁") { return .alipay }
        if t.contains("云闪付") || t.contains("银联") { return .unionpay }
        if t.contains("apple pay") || t.contains("applepay") { return .applepay }
        if t.contains("银行") && (t.contains("短信") || t.contains("尾号") || t.contains("账户")) { return .bank }
        return .unknown
    }

    static func detectKind(_ text: String) -> TxType {
        let incomeKeys = ["退款", "收款", "到账", "收入", "转入", "返现", "报销", "红包已领取", "已收款"]
        let expenseKeys = ["实付", "付款", "支付成功", "消费", "支出", "扣款"]
        let hasIncome = incomeKeys.contains { text.contains($0) }
        let hasExpense = expenseKeys.contains { text.contains($0) }
        if hasIncome && !hasExpense { return .income }
        if text.contains("退款成功") || text.contains("已退款") || text.contains("退款到账") { return .income }
        if text.contains("收款到账") || text.contains("收款成功") { return .income }
        return .expense
    }

    // MARK: 金额
    private static let amountRegex = try! NSRegularExpression(pattern: "(-?)\\s*(?:¥|RMB|CNY)?\\s*(\\d{1,3}(?:,\\d{3})+|\\d+)(?:\\.(\\d{1,2}))?")
    static func amounts(inLine line: String) -> [(amount: Double, raw: String)] {
        let ns = line as NSString
        var out: [(Double, String)] = []
        amountRegex.enumerateMatches(in: line, range: NSRange(location: 0, length: ns.length)) { m, _, _ in
            guard let m = m else { return }
            guard let intRange = Range(m.range(at: 2), in: line) else { return }
            let intPart = line[intRange].replacingOccurrences(of: ",", with: "")
            var value = Double(intPart) ?? 0
            if m.range(at: 3).location != NSNotFound, let decRange = Range(m.range(at: 3), in: line) {
                let dec = line[decRange]
                value += (Double(dec) ?? 0) / (dec.count == 1 ? 10 : 100)
            }
            let rawRange = Range(m.range, in: line)
            let rawStr = rawRange.map { String(line[$0]) } ?? ""
            out.append((value, rawStr))
        }
        return out
    }

    static func extractAmount(rows: [String], text: String) -> (amount: Double?, fromKeyword: Bool) {
        let strongKeys = ["实付", "实际支付", "付款金额", "支付金额", "交易金额", "消费金额", "扣款金额", "合计", "总计", "应付金额", "应付"]
        let noiseKeys = ["优惠", "立减", "抵扣", "红包", "积分", "余额", "手续费", "原价", "商品总价", "订单金额", "退款金额"]
        // 1) 关键字行（优先取“实付/实际支付/付款金额”）
        for key in strongKeys {
            for line in rows where line.contains(key) {
                if noiseKeys.contains(where: { line.contains($0) }) && !line.contains("实付") { continue }
                // “实付 ¥12.50” 通常取最后一个/最显眼的金额；排除“实付金额”后面的说明
                let vals = amounts(inLine: line).filter { $0.amount > 0 && $0.amount < 1_000_000 }
                if let best = vals.last, plausible(best.amount, raw: best.raw) {
                    return (best.amount, true)
                }
            }
        }
        // 2) 带 ¥ 标记且不在噪音行的金额
        for line in rows {
            if noiseKeys.contains(where: { line.contains($0) }) { continue }
            let vals = amounts(inLine: line).filter { $0.raw.contains("¥") }
            if let best = vals.last, best.amount > 0, best.amount < 1_000_000 {
                return (best.amount, false)
            }
        }
        // 3) 整页扫描：优先带小数的金额
        let all = amounts(inLine: text.replacingOccurrences(of: "\n", with: " "))
            .filter { $0.amount > 0 && $0.amount < 1_000_000 && plausible($0.amount, raw: $0.raw) }
        if let dec = all.last(where: { $0.raw.contains(".") }) { return (dec.amount, false) }
        if let last = all.last { return (last.amount, false) }
        return (nil, false)
    }

    private static func plausible(_ amount: Double, raw: String) -> Bool {
        if amount <= 0 { return false }
        // 排除像年份、时间、卡号尾号、长串订单号
        let digits = raw.filter { $0.isNumber }
        if digits.count >= 9 && !raw.contains(".") { return false }
        if raw.contains(":") { return false }
        if (2000...2100).contains(Int(amount)) && !raw.contains(".") && !raw.contains("¥") { return false }
        return true
    }

    // MARK: 日期
    private static let dateRegex = try! NSRegularExpression(pattern: "(20\\d{2})\\s*[-/年.]\\s*(\\d{1,2})\\s*[-/月.]\\s*(\\d{1,2})")
    private static let shortDateRegex = try! NSRegularExpression(pattern: "(?<!\\d)(\\d{1,2})月(\\d{1,2})日")
    static func extractDate(rows: [String], text: String, defaultDate: Date) -> (key: String, explicit: Bool) {
        let ns = text as NSString
        for m in dateRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            guard m.numberOfRanges >= 4,
                  let yR = Range(m.range(at: 1), in: text),
                  let mR = Range(m.range(at: 2), in: text),
                  let dR = Range(m.range(at: 3), in: text) else { continue }
            let y = Int(text[yR]) ?? 0, mo = Int(text[mR]) ?? 0, d = Int(text[dR]) ?? 0
            let key = String(format: "%04d-%02d-%02d", y, mo, d)
            if DateKey.isValidKey(key) { return (key, true) }
        }
        let year = Int(DateKey.todayKey(now: defaultDate).prefix(4)) ?? 2026
        for m in shortDateRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            guard let mR = Range(m.range(at: 1), in: text), let dR = Range(m.range(at: 2), in: text),
                  let mo = Int(text[mR]), let d = Int(text[dR]) else { continue }
            let key = String(format: "%04d-%02d-%02d", year, mo, d)
            if DateKey.isValidKey(key) { return (key, true) }
        }
        return (DateKey.todayKey(now: defaultDate), false)
    }

    // MARK: 商户
    private static let merchantKeys = ["商户全称", "交易对象", "收款方", "付款给", "商户名称", "商户", "商品说明", "商品", "对方账户", "对方", "商家"]
    private static let skipLineKeys = ["微信支付", "支付宝", "账单详情", "支付成功", "付款成功", "交易成功", "交易单号", "商户单号", "订单号", "流水号", "支付方式", "付款方式", "收款方式", "支付时间", "交易时间", "创建时间", "付款时间", "到账时间", "当前状态", "交易状态", "备注", "余额", "银行卡", "零钱", "花呗", "优惠", "实付", "合计", "应付", "金额", "查看", "详情", "服务", "帮助", "客服", "更多", "完成", "返回", "云闪付", "Apple Pay"]
    static func extractMerchant(rows: [String], text: String, source: PaymentSource) -> String {
        // 1) 关键字行：“商户全称: 星巴克” / “收款方 星巴克”
        for key in merchantKeys {
            for line in rows where line.contains(key) {
                if key == "商品" && line.contains("商品总价") { continue }
                var value = line
                if let r = value.range(of: key) {
                    value = String(value[r.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: " :：\t-—"))
                }
                value = cleanMerchant(value)
                if isValidMerchant(value) { return value }
                // 值在下一行
                if let idx = rows.firstIndex(of: line), idx + 1 < rows.count {
                    let next = cleanMerchant(rows[idx + 1])
                    if isValidMerchant(next) { return next }
                }
            }
        }
        // 2) 首选：第一行不是标题的短文本（通常支付成功页最上方是商户名）
        for line in rows {
            let v = cleanMerchant(line)
            if isValidMerchant(v) && !isMetaLine(line) { return v }
        }
        return source.rawValue + (source == .unknown ? "票据" : "消费")
    }

    private static func cleanMerchant(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: "•·-—|:：,，。！![]【】()（）"))
        for suffix in ["的付款", "付款", "消费", "的交易", "账单"] {
            if s.hasSuffix(suffix) && s.count > suffix.count + 1 {
                s = String(s.dropLast(suffix.count))
            }
        }
        // 去掉尾部的金额片段
        if let r = s.range(of: #"\s*[-+]?\s*(?:¥|RMB|CNY)?\s*\d+(?:\.\d{1,2})?\s*$"#, options: .regularExpression) {
            s = String(s[..<r.lowerBound])
        }
        // 去掉“商户全称:”之类前缀
        for key in merchantKeys + ["名称", "户名"] {
            if let r = s.range(of: key + ":") {
                s = String(s[r.upperBound...])
            }
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isMetaLine(_ raw: String) -> Bool {
        let t = normalize(raw)
        if skipLineKeys.contains(where: { t.hasPrefix($0) || t == $0 }) { return true }
        if t.contains(":") && !t.contains("http") { // “支付时间: 12:30”
            let left = t.split(separator: ":").first.map(String.init) ?? ""
            if skipLineKeys.contains(where: { left.contains($0) }) { return true }
        }
        if dateRegex.firstMatch(in: t, range: NSRange(location: 0, length: (t as NSString).length)) != nil { return true }
        if shortDateRegex.firstMatch(in: t, range: NSRange(location: 0, length: (t as NSString).length)) != nil { return true }
        // 纯数字/金额/时间
        let stripped = t.replacingOccurrences(of: " ", with: "")
        if stripped.allSatisfy({ $0.isNumber || "¥.,:-/".contains($0) }) { return true }
        if hasAmountKeyword(t) { return true }
        if t.contains("¥") { return true }
        return false
    }

    private static func isValidMerchant(_ s: String) -> Bool {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count >= 2, t.count <= 28 else { return false }
        if skipLineKeys.contains(where: { t.hasPrefix($0) || t == $0 }) { return false }
        if isMetaLine(t) { return false }
        if hasAmountKeyword(t) { return false }
        if t.rangeOfCharacter(from: .decimalDigits) != nil && t.rangeOfCharacter(from: .letters) == nil && t.rangeOfCharacter(from: .init(charactersIn: "店馆超市公司餐厅药房")) == nil { return false }
        if t.contains("支付") && t.count <= 6 { return false }
        if t.contains("成功") && t.count <= 6 { return false }
        return true
    }

    // MARK: 指纹
    static func fingerprint(source: PaymentSource, amount: Double, merchant: String, dateKey: String, kind: TxType) -> String {
        let material = "\(source.rawValue)|\(kind.rawValue)|\(dateKey)|\(String(format: "%.2f", amount))|\(merchant)"
        var hash: UInt64 = 14695981039346656037
        for byte in material.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        return String(format: "%016llx", hash)
    }
}

// MARK: - 记账器：去重、草稿生成
enum AutoBookkeeper {
    /// 过滤掉与已有账单 / 本批重复的票据
    static func screen(slips: [PaymentSlip], existing: [Tx], categories: [LedgerCategory]) -> (fresh: [PaymentSlip], duplicates: [PaymentSlip]) {
        var seen = Set<String>()
        for tx in existing {
            let m = tx.note.trimmingCharacters(in: .whitespacesAndNewlines)
            seen.insert(PaymentSlipParser.fingerprint(source: sourceHint(tx.note), amount: tx.amount, merchant: m, dateKey: tx.date, kind: tx.type))
            // 宽松去重：同一天、同金额、同类型、备注互相包含
            seen.insert("loose|\(tx.date)|\(String(format: "%.2f", tx.amount))|\(tx.type.rawValue)|\(m.prefix(6))")
        }
        var fresh: [PaymentSlip] = []
        var dup: [PaymentSlip] = []
        var batchKeys = Set<String>()
        for slip in slips {
            let loose = "loose|\(slip.dateKey)|\(String(format: "%.2f", slip.amount))|\(slip.kind.rawValue)|\(slip.merchant.prefix(6))"
            if seen.contains(slip.fingerprint) || seen.contains(loose) || batchKeys.contains(slip.fingerprint) {
                dup.append(slip)
                continue
            }
            batchKeys.insert(slip.fingerprint)
            fresh.append(slip)
        }
        return (fresh, dup)
    }

    private static func sourceHint(_ note: String) -> PaymentSource {
        if note.contains("微信") { return .wechat }
        if note.contains("支付宝") { return .alipay }
        return .unknown
    }

    static func makeDrafts(slips: [PaymentSlip], categories: [LedgerCategory], accountId: String) -> [TxDraft] {
        slips.map { slip in
            let cat = QuickParser.guessCategoryId(slip.merchant + " " + slip.rawText, type: slip.kind, categories: categories)
            return TxDraft(
                id: nil, type: slip.kind, amountText: TxDraft.text(from: slip.amount),
                categoryId: cat, accountId: accountId, toAccountId: "",
                date: DateKey.date(from: slip.dateKey), note: slip.merchant
            )
        }
    }
}