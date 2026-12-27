import Foundation

// MARK: - v6.0 智能收单 4.0：小票 / 电子发票深度解析、多商品拆行、优惠退款与一键拆分多笔（纯 Foundation）

struct ReceiptItemV6: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var amount: Double
    var quantity: Double = 1
    var isDiscount: Bool = false
    var isRefund: Bool = false
}

struct ReceiptParsedV6: Equatable, Sendable {
    var merchant: String
    var dateKey: String
    var total: Double
    var items: [ReceiptItemV6]
    var discount: Double
    var refund: Double
    var tax: Double?
    var invoiceNumber: String?
    var suggestedCategoryId: String?
    var confidence: Double
    var warnings: [String]
    var rawText: String

    var itemsSubtotal: Double { Money.round2(items.filter { !$0.isDiscount && !$0.isRefund }.reduce(0) { $0 + $1.amount }) }
    var netTotal: Double { Money.round2(max(0, total - refund)) }
    var hasDiscount: Bool { discount > 0.005 }
    var hasRefund: Bool { refund > 0.005 }
    var isInvoice: Bool { invoiceNumber != nil || rawText.contains("发票") }
    var itemSummary: String {
        if items.isEmpty { return "未识别到商品明细，将按整单入账" }
        return "识别到 \(items.count) 件商品" + (hasDiscount ? " · 优惠 \(Money.symbol(discount))" : "") + (hasRefund ? " · 退款 \(Money.symbol(refund))" : "")
    }
}

enum SmartReceiptV6 {

    private static let totalKeywords = ["价税合计", "实付", "实收", "应付", "支付金额", "付款金额", "合计金额", "合计", "总计", "总额", "小计", "TOTAL"]
    private static let discountKeywords = ["优惠", "折扣", "立减", "满减", "抵扣", "红包", "代金券", "优惠券", "会员价", "抹零"]
    private static let refundKeywords = ["退款", "退货", "已退", "退回"]
    private static let skipKeywords = ["发票号码", "发票代码", "校验码", "开票日期", "销售方", "购买方", "纳税人", "地址", "电话", "收银", "单号", "会员", "积分", "欢迎", "谢谢", "找零", "支付方式", "交易时间", "订单号", "数量", "单价", "规格"]

    private static let amountRegex: NSRegularExpression = {
        try! NSRegularExpression(pattern: "-?[¥￥]?\\s*\\d[\\d,]*(?:\\.\\d{1,2})?")
    }()
    private static let dateRegex: NSRegularExpression = {
        try! NSRegularExpression(pattern: "(20\\d{2})\\s*[年./-]\\s*(\\d{1,2})\\s*[月./-]\\s*(\\d{1,2})\\s*日?")
    }()
    private static let shortDateRegex: NSRegularExpression = {
        try! NSRegularExpression(pattern: "(?<!\\d)(\\d{1,2})\\s*月\\s*(\\d{1,2})\\s*日")
    }()
    private static let invoiceRegex: NSRegularExpression = {
        try! NSRegularExpression(pattern: "(?:发票号码|发票号|号码)\\s*[:：]?\\s*([0-9A-Za-z]{6,24})")
    }()
    private static let qtyRegex: NSRegularExpression = {
        try! NSRegularExpression(pattern: "(?:[xX×*]\\s*(\\d+(?:\\.\\d+)?)|(\\d+(?:\\.\\d+)?)\\s*(?:份|件|个|瓶|盒|袋|包|杯|只|支|箱|斤|克|kg|g))")
    }()
    private static let leadingIndexRegex: NSRegularExpression = {
        try! NSRegularExpression(pattern: "^\\s*\\d{1,3}\\s*[.、)）]\\s*")
    }()

    static func parse(text: String, categories: [LedgerCategory], defaultDate: Date = Date()) -> ReceiptParsedV6 {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = raw.components(separatedBy: .newlines)
            .map { $0.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression) }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let fallbackKey = DateKey.key(from: defaultDate)
        var warnings: [String] = []

        let dateKey = extractDate(lines: lines, fallback: fallbackKey)
        if dateKey == fallbackKey && !lines.contains(where: { containsDate($0) }) { warnings.append("未识别到开票 / 消费日期，已用今天") }
        let merchant = extractMerchant(lines: lines)
        if merchant.isEmpty { warnings.append("未识别到商户名") }
        let invoiceNumber = extractInvoiceNumber(lines: lines)

        var items: [ReceiptItemV6] = []
        var discount = 0.0
        var refund = 0.0
        var explicitTotal: Double?
        var tax: Double?
        var runningIndex = 0

        for line in lines {
            let lowered = line.lowercased()
            if line.contains("税额") || lowered.contains(" tax") {
                if let v = lastAmount(in: line) { tax = abs(v) }
                continue
            }
            if line.contains("发票号码") || line.contains("发票代码") || line.contains("校验码") { continue }
            if line.contains("开票日期") || containsDate(line) && line.count <= 24 { continue }

            if let totalValue = amountAfterKeyword(line, keywords: totalKeywords + ["税合计"]) {
                if totalValue > 0 { explicitTotal = totalValue }
                continue
            }
            if discountKeywords.contains(where: { line.contains($0) }) {
                if let v = lastAmount(in: line) {
                    discount = Money.round2(discount + abs(v))
                    items.append(ReceiptItemV6(id: "d-\(runningIndex)", name: cleanItemName(line), amount: abs(v), quantity: 1, isDiscount: true))
                    runningIndex += 1
                }
                continue
            }
            if refundKeywords.contains(where: { line.contains($0) }) {
                if let v = lastAmount(in: line) {
                    refund = Money.round2(refund + abs(v))
                    items.append(ReceiptItemV6(id: "r-\(runningIndex)", name: cleanItemName(line), amount: abs(v), quantity: 1, isRefund: true))
                    runningIndex += 1
                }
                continue
            }
            if skipKeywords.contains(where: { line.contains($0) }) { continue }
            if line.range(of: "1[3-9]\\d{9}", options: .regularExpression) != nil { continue }
            if line.range(of: "^[¥￥]?\\s*\\d[\\d,]*(\\.\\d{1,2})?\\s*$", options: .regularExpression) != nil { continue }

            guard let amount = lastAmount(in: line), amount > 0, isLikelyItemAmount(line, amount: amount) else { continue }
            let name = cleanItemName(line)
            if name.isEmpty || name.count > 40 { continue }
            let qty = extractQuantity(line)
            items.append(ReceiptItemV6(id: "i-\(runningIndex)", name: name, amount: Money.round2(amount), quantity: qty))
            runningIndex += 1
        }

        let goods = items.filter { !$0.isDiscount && !$0.isRefund }
        let goodsSum = Money.round2(goods.reduce(0) { $0 + $1.amount })
        if discount == 0, explicitTotal != nil, goodsSum > 0, let t = explicitTotal, t < goodsSum - 0.005 {
            discount = Money.round2(goodsSum - t)
        }

        var total: Double
        if let t = explicitTotal, t > 0 {
            total = Money.round2(t)
        } else if goodsSum > 0 {
            total = Money.round2(max(0, goodsSum - discount))
            warnings.append("未识别到合计行，已按商品小计推算")
        } else {
            total = 0
            warnings.append("没有识别到有效金额")
        }

        let merchantForCategory = merchant + " " + goods.prefix(4).map(\.name).joined(separator: " ")
        let categoryId = guessCategoryId(text: merchantForCategory, categories: categories)
        if dateKey == fallbackKey && !lines.contains(where: { containsDate($0) }) || merchant.isEmpty || explicitTotal == nil {
            if explicitTotal == nil && goodsSum > 0 { warnings.append("合计金额为推算值，请入账前核对") }
        }
        let normalizedWarnings = Array(NSOrderedSet(array: warnings).compactMap { $0 as? String })

        var confidence = 0.30
        if explicitTotal != nil { confidence += 0.25 }
        if !goods.isEmpty { confidence += 0.20 }
        if !merchant.isEmpty { confidence += 0.12 }
        if lines.contains(where: { containsDate($0) }) { confidence += 0.08 }
        if !normalizedWarnings.isEmpty { confidence -= 0.05 }
        confidence = min(0.99, max(0.1, confidence))

        return ReceiptParsedV6(
            merchant: merchant.isEmpty ? "未识别商户" : merchant,
            dateKey: dateKey,
            total: total,
            items: items,
            discount: Money.round2(discount),
            refund: Money.round2(refund),
            tax: tax,
            invoiceNumber: invoiceNumber,
            suggestedCategoryId: categoryId,
            confidence: Money.round2(confidence),
            warnings: normalizedWarnings,
            rawText: raw
        )
    }

    /// 一张小票拆成多笔账单；优惠按商品金额比例分摊，差额补成「其他费用」，保证拆分后合计等于实付
    static func splitDrafts(_ receipt: ReceiptParsedV6, accountId: String, categories: [LedgerCategory]) -> [TxDraft] {
        let target = receipt.netTotal
        guard target > 0.005 else { return [] }
        let goods = receipt.items.filter { !$0.isDiscount && !$0.isRefund && $0.amount > 0 }
        let date = DateKey.date(from: receipt.dateKey)
        if goods.isEmpty {
            let cid = receipt.suggestedCategoryId ?? fallbackCategoryId(categories)
            return [TxDraft(id: nil, type: .expense, amountText: TxDraft.text(from: target),
                            categoryId: cid, accountId: accountId, toAccountId: "", date: date,
                            note: receipt.merchant)]
        }
        let goodsSum = Money.round2(goods.reduce(0) { $0 + $1.amount })
        let diff = Money.round2(target - goodsSum)
        if diff < -0.005 {
            let ratio = max(0, min(1, target / max(0.01, goodsSum)))
            var allocated: [Double] = goods.map { Money.round2($0.amount * ratio) }
            let allocatedSum = Money.round2(allocated.reduce(0, +))
            let remainder = Money.round2(target - allocatedSum)
            if let last = allocated.indices.last { allocated[last] = Money.round2(allocated[last] + remainder) }
            return zip(goods, allocated).compactMap { item, amount in
                guard amount > 0.005 else { return nil }
                let cid = guessCategoryId(text: item.name + " " + receipt.merchant, categories: categories) ?? receipt.suggestedCategoryId ?? fallbackCategoryId(categories)
                let note = receipt.merchant + " · " + item.name
                return TxDraft(id: nil, type: .expense, amountText: TxDraft.text(from: amount),
                               categoryId: cid, accountId: accountId, toAccountId: "", date: date, note: note)
            }
        }
        var drafts: [TxDraft] = goods.map { item in
            let cid = guessCategoryId(text: item.name + " " + receipt.merchant, categories: categories) ?? receipt.suggestedCategoryId ?? fallbackCategoryId(categories)
            let note = receipt.merchant + " · " + item.name
            return TxDraft(id: nil, type: .expense, amountText: TxDraft.text(from: item.amount),
                           categoryId: cid, accountId: accountId, toAccountId: "", date: date, note: note)
        }
        if diff > 0.005 {
            let cid = receipt.suggestedCategoryId ?? fallbackCategoryId(categories)
            drafts.append(TxDraft(id: nil, type: .expense, amountText: TxDraft.text(from: diff),
                                  categoryId: cid, accountId: accountId, toAccountId: "", date: date,
                                  note: receipt.merchant + " · 其他费用"))
        }
        return drafts
    }

    static func singleDraft(_ receipt: ReceiptParsedV6, accountId: String, categories: [LedgerCategory]) -> TxDraft? {
        let target = receipt.netTotal
        guard target > 0.005 else { return nil }
        return TxDraft(id: nil, type: .expense, amountText: TxDraft.text(from: target),
                       categoryId: receipt.suggestedCategoryId ?? fallbackCategoryId(categories),
                       accountId: accountId, toAccountId: "", date: DateKey.date(from: receipt.dateKey),
                       note: receipt.merchant)
    }

    static func guessCategoryId(text: String, categories: [LedgerCategory]) -> String? {
        let expenses = categories.filter { $0.type == .expense }
        guard !expenses.isEmpty else { return nil }
        let hint = AutoCategoryHints.hint(for: text)
        if let hint {
            if let exact = expenses.first(where: { $0.name == hint || $0.name.contains(hint) }) { return exact.id }
        }
        let rules: [([String], [String])] = [
            (["超市", "便利店", "牛奶", "面包", "水果", "蔬菜", "零食", "食品", "买菜"], ["餐饮", "食品", "购物"]),
            (["咖啡", "奶茶", "餐厅", "饭店", "快餐", "早餐", "午餐", "晚餐", "外卖", "火锅", "烧烤"], ["餐饮", "美食"]),
            (["地铁", "公交", "打车", "滴滴", "高铁", "火车", "机票", "停车", "加油", "充电"], ["交通", "出行"]),
            (["药", "医院", "诊所", "体检", "挂号"], ["医疗", "健康"]),
            (["电影", "游戏", "演出", "门票", "KTV", "会员"], ["娱乐", "休闲"]),
            (["房租", "物业", "水费", "电费", "燃气", "宽带", "话费"], ["居住", "住房", "通讯"]),
            (["书店", "课程", "培训", "学费", "文具", "打印"], ["学习", "教育"])
        ]
        let source = text + " " + (hint ?? "")
        for (keys, names) in rules where keys.contains(where: { source.contains($0) }) {
            for n in names {
                if let c = expenses.first(where: { $0.name.contains(n) }) { return c.id }
            }
        }
        return expenses.first(where: { $0.id == "other" })?.id
            ?? expenses.first(where: { $0.name.contains("其他") })?.id
            ?? expenses.first?.id
    }

    private static func fallbackCategoryId(_ categories: [LedgerCategory]) -> String {
        let expenses = categories.filter { $0.type == .expense }
        return expenses.first(where: { $0.id == "other" })?.id ?? expenses.first?.id ?? "other"
    }

    // MARK: 解析辅助

    private static func extractDate(lines: [String], fallback: String) -> String {
        for line in lines {
            let ns = line as NSString
            if let m = dateRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges >= 4 {
                let y = Int(ns.substring(with: m.range(at: 1))) ?? 0
                let mo = Int(ns.substring(with: m.range(at: 2))) ?? 0
                let d = Int(ns.substring(with: m.range(at: 3))) ?? 0
                let key = String(format: "%04d-%02d-%02d", y, mo, d)
                if DateKey.isValidKey(key) { return key }
            }
        }
        let fallbackYear = Int(fallback.prefix(4)) ?? 2026
        for line in lines {
            let ns = line as NSString
            if let m = shortDateRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges >= 3 {
                let mo = Int(ns.substring(with: m.range(at: 1))) ?? 0
                let d = Int(ns.substring(with: m.range(at: 2))) ?? 0
                let key = String(format: "%04d-%02d-%02d", fallbackYear, mo, d)
                if DateKey.isValidKey(key) { return key }
            }
        }
        return fallback
    }

    private static func containsDate(_ line: String) -> Bool {
        let ns = line as NSString
        let range = NSRange(location: 0, length: ns.length)
        return dateRegex.firstMatch(in: line, range: range) != nil || shortDateRegex.firstMatch(in: line, range: range) != nil
    }

    private static func extractMerchant(lines: [String]) -> String {
        let merchantHints = ["超市", "便利店", "餐厅", "餐饮", "饭店", "咖啡", "药房", "药店", "医院", "商行", "百货", "广场", "有限公司", "商店", "面馆", "奶茶", "烘焙", "水果", "生鲜", "书店", "加油站", "酒店", "影院", "麦当劳", "肯德基", "星巴克", "瑞幸", "蜜雪"]
        for line in lines.prefix(10) {
            if line.contains("发票") || line.contains("小票") || line.contains("收据") { continue }
            if containsDate(line) || amountOnly(line) { continue }
            if merchantHints.contains(where: { line.contains($0) }) {
                return cleanMerchant(line)
            }
        }
        for line in lines.prefix(6) {
            if line.contains("发票") || line.contains("小票") || line.contains("收据") || containsDate(line) || amountOnly(line) { continue }
            let stripped = line.trimmingCharacters(in: CharacterSet.decimalDigits.union(.punctuationCharacters).union(.symbols).union(.whitespacesAndNewlines))
            if stripped.count >= 2, stripped.rangeOfCharacter(from: .letters) != nil || stripped.rangeOfCharacter(from: CharacterSet(charactersIn: "店超市餐厅咖啡药")) != nil {
                return cleanMerchant(line)
            }
        }
        return ""
    }

    private static func cleanMerchant(_ raw: String) -> String {
        var s = raw
        if let r = s.range(of: "(?:销售方|商户名称|收款方|商户)\\s*[:：]?\\s*", options: .regularExpression) {
            s = String(s[r.upperBound...])
        }
        s = s.replacingOccurrences(of: "[¥￥]\\s*\\d[\\d,]*(\\.\\d{1,2})?", with: "", options: .regularExpression)
        s = s.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
        return String(s.prefix(20))
    }

    private static func extractInvoiceNumber(lines: [String]) -> String? {
        for line in lines {
            let ns = line as NSString
            if let m = invoiceRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1 {
                let s = ns.substring(with: m.range(at: 1))
                if s.count >= 6 { return s }
            }
        }
        return nil
    }

    private static func extractQuantity(_ line: String) -> Double {
        let ns = line as NSString
        guard let m = qtyRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { return 1 }
        if m.numberOfRanges > 1, m.range(at: 1).location != NSNotFound {
            return max(0.01, Double(ns.substring(with: m.range(at: 1))) ?? 1)
        }
        if m.numberOfRanges > 2, m.range(at: 2).location != NSNotFound {
            return max(0.01, Double(ns.substring(with: m.range(at: 2))) ?? 1)
        }
        return 1
    }

    private static func cleanItemName(_ raw: String) -> String {
        var s = raw
        let ns = s as NSString
        if let m = leadingIndexRegex.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) {
            s = (s as NSString).replacingCharacters(in: m.range, with: "")
        }
        s = s.replacingOccurrences(of: "[¥￥]\\s*\\d[\\d,]*(?:\\.\\d{1,2})?", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?<![A-Za-z0-9])\\d[\\d,]*(?:\\.\\d{1,2})?(?=\\s|$)", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?:[xX×*]\\s*\\d+(?:\\.\\d+)?|\\d+(?:\\.\\d+)?\\s*(?:份|件|个|瓶|盒|袋|包|杯|只|支|箱|斤|克))", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "[:：\\-—]", with: " ", options: .regularExpression)
        return s.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
    }

    private static func lastAmount(in line: String) -> Double? {
        let ns = line as NSString
        let matches = amountRegex.matches(in: line, range: NSRange(location: 0, length: ns.length))
        for m in matches.reversed() {
            let token = ns.substring(with: m.range)
            let cleaned = token.replacingOccurrences(of: "¥", with: "").replacingOccurrences(of: "￥", with: "")
                .replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")
            guard let v = Double(cleaned), v.isFinite, abs(v) < 100_000_000 else { continue }
            let digits = cleaned.filter { $0.isNumber }
            if !cleaned.contains("."), digits.count >= 7 { continue }
            if !cleaned.contains("."), let iv = Int(digits), (2020...2035).contains(iv), line.contains("年") { continue }
            return abs(v)
        }
        return nil
    }

    private static func amountAfterKeyword(_ line: String, keywords: [String]) -> Double? {
        guard keywords.contains(where: { line.contains($0) }) else { return nil }
        // 折扣 / 退款行不是应收合计
        if discountKeywords.contains(where: { line.contains($0) }) && !line.contains("合计") { return nil }
        if refundKeywords.contains(where: { line.contains($0) }) { return nil }
        if line.contains("税额") { return nil }
        return lastAmount(in: line)
    }

    private static func isLikelyItemAmount(_ line: String, amount: Double) -> Bool {
        let ns = line as NSString
        let matches = amountRegex.matches(in: line, range: NSRange(location: 0, length: ns.length))
        guard matches.count >= 2 || line.contains(".") || line.contains("¥") || line.contains("￥") || line.contains("元") else {
            // 单行只有整数金额且字数较长，可能是商品名里带规格数字，不算商品
            return false
        }
        let cleaned = cleanItemName(line)
        guard cleaned.count >= 1 else { return false }
        if cleaned.rangeOfCharacter(from: .letters) == nil && cleaned.rangeOfCharacter(from: CharacterSet(charactersIn: "店餐面奶茶果菜肉蛋米油")) == nil {
            return false
        }
        return amount >= 0.01
    }

    private static func amountOnly(_ line: String) -> Bool {
        line.range(of: "^[¥￥]?\\s*\\d[\\d,]*(\\.\\d{1,2})?\\s*元?$", options: .regularExpression) != nil
    }
}

