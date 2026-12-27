import Foundation

// MARK: - 账单导入：微信支付 / 支付宝 CSV 账单解析（纯本地、纯字符串，不联网）

enum StatementSource: String, CaseIterable, Identifiable, Sendable {
    case wechat = "微信支付"
    case alipay = "支付宝"
    var id: String { rawValue }
    var icon: String { self == .wechat ? "💬" : "🔵" }
    var fileHint: String {
        switch self {
        case .wechat: return "微信 → 我 → 服务 → 钱包 → 账单 → 常见问题 → 下载账单 → 用于个人对账"
        case .alipay: return "支付宝 → 我的 → 账单 → 右上角 ··· → 开具交易流水证明 → 用于个人对账"
        }
    }
}

/// 从账单里解析出来的一条待导入记录
struct ImportedTx: Identifiable, Hashable, Sendable {
    var id = UUID()
    var dateKey: String
    var type: TxType
    var amount: Double
    var counterparty: String
    var note: String
    var payMethod: String
    var source: StatementSource
}

enum StatementError: LocalizedError {
    case empty
    case unrecognized
    case noRows

    var errorDescription: String? {
        switch self {
        case .empty: return "文件是空的，换一个账单文件试试"
        case .unrecognized: return "没有识别出微信或支付宝的账单格式，请上传官方导出的 CSV 文件"
        case .noRows: return "账单里没有可导入的收支记录（可能都已经被退款或关闭）"
        }
    }
}

enum StatementParser {

    // MARK: 编码识别（微信导出的 CSV 多为 UTF-8 带 BOM，老版本可能是 GB18030）

    static func decode(_ data: Data) -> String {
        if let s = String(data: data, encoding: .utf8) { return s }
        if let s = String(data: data, encoding: .utf16) { return s }
        // GB18030 的 NSStringEncoding 原始值（iOS / macOS Foundation 支持）
        let gb = String.Encoding(rawValue: 0x80000632)
        if let s = String(data: data, encoding: gb) { return s }
        return String(decoding: data, as: UTF8.self)
    }

    static func detect(_ text: String) -> StatementSource? {
        if text.contains("微信支付账单明细") || text.contains("微信支付") && text.contains("交易时间") { return .wechat }
        if text.contains("支付宝") || text.contains("交易创建时间") { return .alipay }
        if text.contains("收/支") && text.contains("交易对方") { return .wechat }
        return nil
    }

    static func parse(_ rawText: String) throws -> (source: StatementSource, records: [ImportedTx]) {
        let text = rawText.replacingOccurrences(of: "\u{FEFF}", with: "")
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw StatementError.empty }
        guard let source = detect(text) else { throw StatementError.unrecognized }

        let lines = text.components(separatedBy: CharacterSet.newlines)
        let rows = lines.map { cleanLine($0) }.filter { !$0.isEmpty }
        let records: [ImportedTx]
        switch source {
        case .wechat: records = parseWeChat(rows)
        case .alipay: records = parseAlipay(rows)
        }
        guard !records.isEmpty else { throw StatementError.noRows }
        return (source, records)
    }

    /// 兼容带引号字段的 CSV 行拆分（RFC 4180）
    static func splitCSV(_ line: String) -> [String] {
        var out: [String] = []
        var cur = ""
        var inQuotes = false
        let chars = Array(line)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "\"" {
                if inQuotes, i + 1 < chars.count, chars[i + 1] == "\"" {
                    cur.append("\""); i += 2; continue
                }
                inQuotes.toggle()
            } else if (c == "," || c == "\t") && !inQuotes {
                out.append(cur); cur = ""
            } else {
                cur.append(c)
            }
            i += 1
        }
        out.append(cur)
        return out.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    private static func cleanLine(_ raw: String) -> String {
        var s = raw
        while s.hasPrefix("\t") || s.hasPrefix(" ") { s.removeFirst() }
        return s
    }

    private static func headerIndex(_ headers: [String], _ names: [String]) -> Int? {
        for n in names {
            if let i = headers.firstIndex(where: { $0 == n }) { return i }
            if let i = headers.firstIndex(where: { $0.contains(n) }) { return i }
        }
        return nil
    }

    private static func normalizeDate(_ s: String) -> String? {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard t.count >= 10 else { return nil }
        let head = String(t.prefix(10)).replacingOccurrences(of: "/", with: "-")
        let parts = head.split(separator: "-")
        guard parts.count == 3, parts[0].count == 4, let m = Int(parts[1]), let d = Int(parts[2]) else { return nil }
        return String(format: "%04d-%02d-%02d", Int(parts[0]) ?? 0, m, d)
    }

    private static func parseAmount(_ s: String) -> Double? {
        let cleaned = s.replacingOccurrences(of: "¥", with: "")
            .replacingOccurrences(of: "￥", with: "")
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "元", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard let v = Double(cleaned), v > 0 else { return nil }
        return Money.round2(v)
    }

    // MARK: 微信支付

    private static func parseWeChat(_ rows: [String]) -> [ImportedTx] {
        guard let hi = rows.firstIndex(where: { $0.contains("交易时间") && ($0.contains("交易类型") || $0.contains("收/支")) }) else { return [] }
        let headers = splitCSV(rows[hi])
        guard let iDate = headerIndex(headers, ["交易时间"]),
              let iType = headerIndex(headers, ["收/支"]),
              let iAmount = headerIndex(headers, ["金额(元)", "金额（元）", "金额"]),
              let iCounter = headerIndex(headers, ["交易对方"]) else { return [] }
        let iGoods = headerIndex(headers, ["商品", "商品说明"]) ?? (iCounter + 1)
        let iTrade = headerIndex(headers, ["交易类型"]) ?? -1
        let iPay = headerIndex(headers, ["支付方式", "收/付款方式"]) ?? -1
        let iStatus = headerIndex(headers, ["当前状态", "交易状态"]) ?? -1
        let iNote = headerIndex(headers, ["备注"]) ?? -1

        var out: [ImportedTx] = []
        for row in rows[(hi + 1)...] {
            let cols = splitCSV(row)
            guard cols.count > max(iDate, max(iType, iAmount)), cols.count > iCounter else { continue }
            let kind = cols[iType]
            guard kind == "收入" || kind == "支出" else { continue }   // 跳过“/”不计收支
            if iStatus >= 0, iStatus < cols.count {
                let st = cols[iStatus]
                if st.contains("退款") || st.contains("已关闭") || st.contains("失败") { continue }
            }
            guard let dateKey = normalizeDate(cols[iDate]), let amount = parseAmount(cols[iAmount]) else { continue }
            let counter = cols[iCounter]
            var goods = iGoods < cols.count ? cols[iGoods] : ""
            if goods.isEmpty || goods == "/", iTrade >= 0, iTrade < cols.count, cols[iTrade] != "/" {
                goods = cols[iTrade]          // 红包、转账等没有商品名，用交易类型兜底
            }
            let pay = iPay >= 0 && iPay < cols.count ? cols[iPay] : ""
            let mem = iNote >= 0 && iNote < cols.count ? cols[iNote] : ""
            let note = [goods, mem].filter { !$0.isEmpty && $0 != "/" }.joined(separator: " · ")
            out.append(ImportedTx(dateKey: dateKey, type: kind == "收入" ? .income : .expense,
                                  amount: amount, counterparty: counter == "/" ? "" : counter,
                                  note: note, payMethod: pay, source: .wechat))
        }
        return out
    }

    // MARK: 支付宝

    private static func parseAlipay(_ rows: [String]) -> [ImportedTx] {
        guard let hi = rows.firstIndex(where: { $0.contains("交易创建时间") && $0.contains("交易对方") }) else { return [] }
        let headers = splitCSV(rows[hi])
        guard let iDate = headerIndex(headers, ["交易创建时间", "付款时间"]),
              let iType = headerIndex(headers, ["收/支"]),
              let iAmount = headerIndex(headers, ["金额（元）", "金额(元)", "金额"]),
              let iCounter = headerIndex(headers, ["交易对方"]) else { return [] }
        let iGoods = headerIndex(headers, ["商品名称", "商品说明"]) ?? (iCounter + 1)
        let iStatus = headerIndex(headers, ["交易状态", "当前状态"]) ?? -1
        let iPay = headerIndex(headers, ["付款方式", "支付方式", "收/付款方式"]) ?? -1
        let iNote = headerIndex(headers, ["备注"]) ?? -1

        var out: [ImportedTx] = []
        for row in rows[(hi + 1)...] {
            let cols = splitCSV(row)
            guard cols.count > max(iDate, max(iType, iAmount)), cols.count > iCounter else { continue }
            let kind = cols[iType]
            guard kind == "支出" || kind == "收入" else { continue }
            if iStatus >= 0, iStatus < cols.count {
                let st = cols[iStatus]
                if st.contains("关闭") || st.contains("失败") || st.contains("撤销") || st.contains("退款") { continue }
            }
            guard let dateKey = normalizeDate(cols[iDate]), let amount = parseAmount(cols[iAmount]) else { continue }
            let counter = cols[iCounter]
            let goods = iGoods < cols.count ? cols[iGoods] : ""
            let pay = iPay >= 0 && iPay < cols.count ? cols[iPay] : "支付宝"
            let mem = iNote >= 0 && iNote < cols.count ? cols[iNote] : ""
            let note = [goods, mem].filter { !$0.isEmpty && $0 != "/" }.joined(separator: " · ")
            out.append(ImportedTx(dateKey: dateKey, type: kind == "收入" ? .income : .expense,
                                  amount: amount, counterparty: counter == "/" ? "" : counter,
                                  note: note, payMethod: pay.isEmpty ? "支付宝" : pay, source: .alipay))
        }
        return out
    }
}

// MARK: - 把解析结果映射成可入账的草稿（账户 / 分类自动匹配）

enum StatementImporter {

    static func accountId(for record: ImportedTx, data: LedgerData) -> String {
        let pay = record.payMethod
        let ids = Set(data.spendableAccounts.map { $0.id })
        func pick(_ id: String) -> String? { ids.contains(id) ? id : nil }
        if pay.contains("微信") || pay.contains("零钱") { if let a = pick("wx") { return a } }
        if pay.contains("支付宝") || pay.contains("余额宝") { if let a = pick("alipay") { return a } }
        if pay.contains("花呗") || pay.contains("白条") || pay.contains("信用卡") { if let a = pick("credit") { return a } }
        if pay.contains("银行") || pay.contains("储蓄") || pay.contains("借记") { if let a = pick("bank") { return a } }
        if pay.contains("现金") { if let a = pick("cash") { return a } }
        let fallbackOrder = record.source == .wechat ? ["wx", "alipay", "bank", "cash", "credit"] : ["alipay", "wx", "bank", "cash", "credit"]
        for id in fallbackOrder { if let a = pick(id) { return a } }
        return data.spendableAccounts.first?.id ?? ""
    }

    static func categoryId(for record: ImportedTx, categories: [LedgerCategory]) -> String {
        let kind: CategoryKind = record.type == .income ? .income : .expense
        let pool = categories.filter { $0.type == kind }
        let text = [record.note, record.counterparty].joined(separator: " ")
        let guessed = QuickParser.guessCategoryId(text, type: record.type == .income ? .income : .expense, categories: pool)
        if !guessed.isEmpty { return guessed }
        let fallbackId = kind == .income ? "other_in" : "other"
        if pool.contains(where: { $0.id == fallbackId }) { return fallbackId }
        return pool.first?.id ?? ""
    }

    static func draft(for record: ImportedTx, data: LedgerData) -> TxDraft {
        let acc = accountId(for: record, data: data)
        let cat = categoryId(for: record, categories: data.categories)
        let titleParts = [record.counterparty, record.note].filter { !$0.isEmpty }
        var title = titleParts.joined(separator: " · ")
        if title.count > 42 { title = String(title.prefix(42)) + "…" }
        return TxDraft(
            id: nil,
            type: record.type,
            amountText: TxDraft.text(from: record.amount),
            categoryId: cat,
            accountId: acc,
            toAccountId: "",
            date: DateKey.date(from: record.dateKey),
            note: title
        )
    }

    static func drafts(for records: [ImportedTx], data: LedgerData) -> [TxDraft] {
        records.map { draft(for: $0, data: data) }
    }

    /// 与现有账本去重（同一天 + 同类型 + 同金额 + 同备注）并去掉本批内部重复
    static func forImport(records: [ImportedTx], data: LedgerData) -> [ImportedTx] {
        var seen = Set<String>()
        for t in data.transactions {
            seen.insert("\(t.date)|\(t.type.rawValue)|\(String(format: "%.2f", t.amount))|\(t.note)")
        }
        var out: [ImportedTx] = []
        for r in records {
            let d = draft(for: r, data: data)
            let key = "\(DateKey.key(from: d.date))|\(d.type.rawValue)|\(String(format: "%.2f", d.amount))|\(d.note)"
            if seen.contains(key) { continue }
            seen.insert(key)
            out.append(r)
        }
        return out
    }
}

// MARK: - 小票 / 支付截图 OCR 文本 → 候选支出（识别由 ReceiptOCRService 调用 Vision 完成，这里只做纯文本解析）

enum ReceiptTextParser {

    /// 从 OCR 识别出的多行文字里挑出最可能的金额行，生成一条或多条待确认支出
    static func parse(lines: [String], dateKey: String) -> [ImportedTx] {
        let cleaned = lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { return [] }

        // 1) 优先找“实付 / 合计 / 总计 / 应付 / 支付金额”这些关键字所在行的金额
        let keyPattern = "(?:实付|实收|合计|总计|应付|支付金额|付款金额|小计|金额)[^0-9¥￥]{0,6}[¥￥]?\\s*([0-9]+(?:\\.[0-9]{1,2})?)"
        if let re = try? NSRegularExpression(pattern: keyPattern) {
            var hits: [Double] = []
            for line in cleaned {
                let ns = line as NSString
                if let m = re.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1 {
                    let numStr = ns.substring(with: m.range(at: 1))
                    if let v = Double(numStr), v > 0, v < 1_000_000 { hits.append(Money.round2(v)) }
                }
            }
            if let best = hits.last {
                let merchant = guessMerchant(cleaned)
                return [ImportedTx(dateKey: dateKey, type: .expense, amount: best, counterparty: merchant,
                                   note: merchant.isEmpty ? "拍照识别" : merchant, payMethod: "", source: .wechat)]
            }
        }

        // 2) 退化：所有带 ¥ / 元 的金额行，最多取 8 条
        let amountPattern = "[¥￥]\\s*([0-9]+(?:\\.[0-9]{1,2})?)|([0-9]+(?:\\.[0-9]{1,2})?)\\s*元"
        guard let re2 = try? NSRegularExpression(pattern: amountPattern) else { return [] }
        let merchant = guessMerchant(cleaned)
        var out: [ImportedTx] = []
        for line in cleaned {
            let ns = line as NSString
            guard let m = re2.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { continue }
            let r = m.range(at: 1).location != NSNotFound ? m.range(at: 1) : m.range(at: 2)
            let numStr = ns.substring(with: r)
            guard let v = Double(numStr), v > 0, v < 100_000 else { continue }
            out.append(ImportedTx(dateKey: dateKey, type: .expense, amount: Money.round2(v),
                                  counterparty: merchant, note: String(line.prefix(30)), payMethod: "", source: .wechat))
            if out.count >= 8 { break }
        }
        return out
    }

    private static func guessMerchant(_ lines: [String]) -> String {
        // 通常第一两行是商户名 / 店名；跳过纯数字、日期、金额行
        for line in lines.prefix(4) {
            if line.contains("¥") || line.contains("￥") { continue }
            if line.rangeOfCharacter(from: CharacterSet.decimalDigits.inverted) == nil { continue }
            if line.contains("支付凭证") || line.contains("账单详情") || line.contains("交易成功") { continue }
            if line.count <= 24 { return line }
        }
        return ""
    }
}