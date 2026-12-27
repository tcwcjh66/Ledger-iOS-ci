import Foundation

// MARK: - v5.0 自动记账 3.0：微信 / 支付宝 / 银行流水 CSV·TSV 智能解析 + 订阅识别

struct StatementImportRow: Identifiable, Equatable, Sendable {
    var id: String
    var dateKey: String
    var amount: Double
    var type: TxType
    var merchant: String
    var note: String
    var categoryId: String
    var rawLine: String
}

struct StatementParseResult: Equatable, Sendable {
    var rows: [StatementImportRow]
    var skipped: Int
    var formatLabel: String
    var warnings: [String]

    var totalExpense: Double { rows.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount } }
    var totalIncome: Double { rows.filter { $0.type == .income }.reduce(0) { $0 + $1.amount } }
}

struct SubscriptionCandidate: Identifiable, Equatable, Sendable {
    var id: String { name + "|" + categoryId }
    var name: String
    var count: Int
    var averageAmount: Double
    var categoryId: String
    var lastDateKey: String
    var suggestedDay: Int
}

enum StatementAutoImportV5 {

    static let supportedHint = "支持：微信支付账单 CSV、支付宝账单 CSV、银行流水 CSV/TSV、通用「日期 + 金额」表格。表头必须包含「交易时间/日期」和「金额（元）」。"

    // MARK: 主入口

    static func parse(text raw: String, categories: [LedgerCategory], defaultDate: Date = Date()) -> StatementParseResult {
        var clean = raw.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        if clean.hasPrefix("\u{FEFF}") { clean.removeFirst() }
        let lines = clean.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !lines.isEmpty else {
            return StatementParseResult(rows: [], skipped: 0, formatLabel: "空文件", warnings: ["没有读到任何内容，请确认复制了完整的账单文本。"])
        }

        // 找到表头
        let headerIdx = lines.firstIndex { line in
            let l = line.lowercased()
            let hasAmount = l.contains("金额") || l.contains("amount") || l.contains("支出") || l.contains("收入")
            let hasDate = l.contains("时间") || l.contains("日期") || l.contains("date")
            return hasAmount && hasDate
        }

        if let hIdx = headerIdx {
            return parseWithHeader(lines: lines, headerIndex: hIdx, categories: categories, defaultDate: defaultDate)
        }
        return parseHeaderless(lines: lines, categories: categories, defaultDate: defaultDate)
    }

    // MARK: 带表头解析

    private static func parseWithHeader(lines: [String], headerIndex: Int, categories: [LedgerCategory], defaultDate: Date) -> StatementParseResult {
        let headerLine = lines[headerIndex]
        let isTSV = headerLine.contains("\t")
        let headerCells: [String]
        if isTSV {
            headerCells = headerLine.components(separatedBy: "\t").map { normalizeHeader($0) }
        } else {
            headerCells = MigrationEngine.parseCSV(headerLine).first?.map { normalizeHeader($0) } ?? []
        }
        let headerLower = headerCells.joined(separator: "|").lowercased()
        let formatLabel: String
        if headerLower.contains("微信") || headerLower.contains("交易类型") && headerLower.contains("当前状态") {
            formatLabel = "微信支付账单"
        } else if headerLower.contains("交易号") || headerLower.contains("交易创建时间") || headerLower.contains("商家订单号") {
            formatLabel = "支付宝账单"
        } else if headerLower.contains("对方户名") || headerLower.contains("账户余额") || headerLower.contains("摘要") || headerLower.contains("借贷") {
            formatLabel = "银行流水"
        } else {
            formatLabel = "通用账单"
        }

        // 列定位
        let dateIdx = firstIndex(headerCells, exact: ["交易时间", "付款时间", "交易创建时间", "记账日期", "交易日期", "日期", "时间"])
            ?? headerCells.firstIndex { $0.contains("时间") || $0.contains("日期") }
        let amountIdx = headerCells.firstIndex { $0.contains("金额") && !$0.contains("退款") }
        let incomeCol = headerCells.firstIndex { $0 == "收入" || $0 == "收入金额" || $0 == "贷方发生额" || $0 == "收入(元)" }
        let expenseCol = headerCells.firstIndex { $0 == "支出" || $0 == "支出金额" || $0 == "借方发生额" || $0 == "支出(元)" }
        let typeIdx = headerCells.firstIndex { $0.contains("收/支") || $0.contains("收支") || $0 == "借贷" || $0 == "借贷标志" }
        let merchantIdx = firstIndex(headerCells, exact: ["交易对方", "对方户名", "商户名称", "收款方", "付款方", "对方名称", "商户"])
            ?? headerCells.firstIndex { $0.contains("对方") || $0.contains("商户") || $0.contains("户名") }
        let productIdx = firstIndex(headerCells, exact: ["商品", "商品说明", "商品名称", "摘要", "用途", "备注"])
            ?? headerCells.firstIndex { $0.contains("商品") || $0.contains("摘要") || $0.contains("备注") || $0.contains("用途") }
        let statusIdx = headerCells.firstIndex { $0.contains("状态") }

        guard dateIdx != nil else {
            return StatementParseResult(rows: [], skipped: 0, formatLabel: formatLabel, warnings: ["没有识别到日期列，请保留「交易时间」或「日期」表头。"])
        }
        guard amountIdx != nil || incomeCol != nil || expenseCol != nil else {
            return StatementParseResult(rows: [], skipped: 0, formatLabel: formatLabel, warnings: ["没有识别到金额列，请保留「金额」或「支出/收入」列。"])
        }

        var rows: [StatementImportRow] = []
        var skipped = 0
        var warnings: [String] = []
        var seen = Set<String>()

        for line in lines[(headerIndex + 1)...] {
            if line.contains("合计") || line.contains("总计") || line.contains("汇总") { continue }
            let cells: [String]
            if isTSV {
                cells = line.components(separatedBy: "\t").map { $0.trimmingCharacters(in: .whitespaces) }
            } else {
                let parsed = MigrationEngine.parseCSV(line).first ?? []
                cells = parsed.isEmpty ? line.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) } : parsed
            }
            guard cells.count >= 2 else { skipped += 1; continue }
            func cell(_ idx: Int?) -> String {
                guard let idx, idx >= 0, idx < cells.count else { return "" }
                return cells[idx].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let status = cell(statusIdx)
            if status.contains("退款") || status.contains("已撤销") || status.contains("交易关闭") { skipped += 1; continue }

            let rawDate = cell(dateIdx)
            guard let dateKey = normalizeDate(rawDate, fallback: defaultDate) else { skipped += 1; continue }

            // 金额与收支方向
            var amount: Double = 0
            var type: TxType = .expense
            if incomeCol != nil || expenseCol != nil, amountIdx == nil {
                let inc = parseAmount(cell(incomeCol)) ?? 0
                let exp = parseAmount(cell(expenseCol)) ?? 0
                if exp > 0 { amount = exp; type = .expense }
                else if inc > 0 { amount = inc; type = .income }
                else { skipped += 1; continue }
            } else {
                guard let rawAmount = parseSignedAmount(cell(amountIdx)) else { skipped += 1; continue }
                amount = abs(rawAmount)
                let rawType = cell(typeIdx)
                if rawType.contains("收入") || rawType == "贷" || rawType == "贷方" {
                    type = .income
                } else if rawType.contains("支出") || rawType == "借" || rawType == "借方" {
                    type = .expense
                } else if rawType.contains("不计收支") || rawType.contains("中性") {
                    skipped += 1; continue
                } else if rawType.isEmpty {
                    if rawAmount < 0 { type = .expense }
                    else if headerLower.contains("收入") && !headerLower.contains("支出") { type = .income }
                    else if rawDate.contains("收入") { type = .income }
                    else { type = .expense }
                } else {
                    type = .expense
                }
                if rawAmount < 0 { type = .expense }
            }
            if amount <= 0 { skipped += 1; continue }

            var merchant = cell(merchantIdx)
            let product = cell(productIdx)
            if merchant.isEmpty { merchant = product.isEmpty ? "账单导入" : product }
            let noteParts = [merchant, product].filter { !$0.isEmpty && $0 != "无" && $0 != "/" }
            let note = String(Set(noteParts).joined(separator: " · ").prefix(48))
            let dedupeKey = "\(dateKey)|\(String(format: "%.2f", amount))|\(type.rawValue)|\(merchant)"
            if seen.contains(dedupeKey) { skipped += 1; continue }
            seen.insert(dedupeKey)

            let catId = QuickParser.guessCategoryId(merchant + " " + product, type: type, categories: categories)
            rows.append(StatementImportRow(id: UUID().uuidString, dateKey: dateKey, amount: Money.round2(amount), type: type,
                                           merchant: merchant, note: note, categoryId: catId, rawLine: line))
        }
        if rows.isEmpty { warnings.append("表头识别成功，但没有解析出有效交易。请检查日期格式（如 2026-11-01 12:30:00）和金额列。") }
        return StatementParseResult(rows: rows, skipped: skipped, formatLabel: formatLabel, warnings: warnings)
    }

    // MARK: 无表头兜底

    private static func parseHeaderless(lines: [String], categories: [LedgerCategory], defaultDate: Date) -> StatementParseResult {
        var rows: [StatementImportRow] = []
        var skipped = 0
        var seen = Set<String>()
        let dateRegex = try? NSRegularExpression(pattern: "\\d{4}[-/.年]\\d{1,2}[-/.月]\\d{1,2}")
        let amountRegex = try? NSRegularExpression(pattern: "-?\\d+(?:\\.\\d{1,2})?")
        for line in lines {
            let ns = line as NSString
            let full = NSRange(location: 0, length: ns.length)
            guard let dm = dateRegex?.firstMatch(in: line, range: full) else { skipped += 1; continue }
            let rawDate = ns.substring(with: dm.range)
            guard let dateKey = normalizeDate(rawDate, fallback: defaultDate) else { skipped += 1; continue }
            let restRange = NSRange(location: dm.range.location + dm.range.length, length: max(0, full.length - dm.range.location - dm.range.length))
            let rest = ns.substring(with: restRange)
            let matches = amountRegex?.matches(in: rest, range: NSRange(location: 0, length: (rest as NSString).length)) ?? []
            guard let last = matches.last else { skipped += 1; continue }
            guard let signed = parseSignedAmount((rest as NSString).substring(with: last.range)) else { skipped += 1; continue }
            let amount = abs(signed)
            if amount <= 0 { skipped += 1; continue }
            let type: TxType = signed < 0 ? .expense : .expense
            let merchantPart = rest.replacingOccurrences(of: (rest as NSString).substring(with: last.range), with: " ")
                .trimmingCharacters(in: CharacterSet(charactersIn: " \t,，|;；-"))
            let merchant = merchantPart.isEmpty ? "账单导入" : String(merchantPart.prefix(24))
            let key = "\(dateKey)|\(String(format: "%.2f", amount))|\(merchant)"
            if seen.contains(key) { skipped += 1; continue }
            seen.insert(key)
            let catId = QuickParser.guessCategoryId(merchant, type: type, categories: categories)
            rows.append(StatementImportRow(id: UUID().uuidString, dateKey: dateKey, amount: Money.round2(amount), type: type,
                                           merchant: merchant, note: merchant, categoryId: catId, rawLine: line))
        }
        let warning: [String] = rows.isEmpty ? ["没有识别到表头，也没有找到「日期 + 金额」格式的流水。请使用带表头的 CSV 文本。"] : ["未检测到表头，已按「日期 + 金额」通用格式解析。"]
        return StatementParseResult(rows: rows, skipped: skipped, formatLabel: "通用文本（无表头）", warnings: warning)
    }

    // MARK: 订阅识别

    static func subscriptionCandidates(rows: [StatementImportRow]) -> [SubscriptionCandidate] {
        let expenses = rows.filter { $0.type == .expense }
        var grouped: [String: [StatementImportRow]] = [:]
        for row in expenses {
            let key = normalizeMerchant(row.merchant)
            guard key.count >= 2 else { continue }
            grouped[key, default: []].append(row)
        }
        var out: [SubscriptionCandidate] = []
        for (name, list) in grouped {
            let months = Set(list.map { String($0.dateKey.prefix(7)) })
            guard list.count >= 2, months.count >= 2 else { continue }
            let amounts = list.map { $0.amount }
            let avg = amounts.reduce(0, +) / Double(amounts.count)
            let maxA = amounts.max() ?? 0
            let minA = amounts.min() ?? 0
            guard minA > 0, maxA / minA <= 1.35 else { continue }
            guard avg >= 3 else { continue }
            let last = list.map { $0.dateKey }.sorted().last ?? ""
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
            let day = Int(last.suffix(2)) ?? 1
            out.append(SubscriptionCandidate(name: name, count: list.count, averageAmount: Money.round2(avg),
                                             categoryId: list.last?.categoryId ?? "", lastDateKey: last,
                                             suggestedDay: min(28, max(1, day))))
        }
        return out.sorted { ($0.count, $0.averageAmount) > ($1.count, $1.averageAmount) }
    }

    // MARK: 生成草稿

    static func makeDrafts(rows: [StatementImportRow], accountId: String) -> [TxDraft] {
        rows.map { row in
            TxDraft(id: nil, type: row.type, amountText: TxDraft.text(from: row.amount), categoryId: row.categoryId,
                    accountId: accountId, toAccountId: "", date: DateKey.date(from: row.dateKey) ?? Date(), note: row.note)
        }
    }

    // MARK: 工具

    private static func normalizeHeader(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\"", with: "")
            .replacingOccurrences(of: "（", with: "(")
            .replacingOccurrences(of: "）", with: ")")
            .replacingOccurrences(of: " ", with: "")
    }

    private static func firstIndex(_ headers: [String], exact: [String]) -> Int? {
        for target in exact {
            if let idx = headers.firstIndex(where: { $0 == target || $0.contains(target) }) { return idx }
        }
        return nil
    }

    private static func parseAmount(_ raw: String) -> Double? {
        let cleaned = raw.replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "¥", with: "")
            .replacingOccurrences(of: "￥", with: "")
            .replacingOccurrences(of: "元", with: "")
            .replacingOccurrences(of: " ", with: "")
        return Double(cleaned)
    }

    private static func parseSignedAmount(_ raw: String) -> Double? {
        let cleaned = raw.replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "¥", with: "")
            .replacingOccurrences(of: "￥", with: "")
            .replacingOccurrences(of: "元", with: "")
            .replacingOccurrences(of: " ", with: "")
        if let v = Double(cleaned) { return v }
        // 括号负数（会计格式）
        if cleaned.hasPrefix("("), cleaned.hasSuffix(")") {
            return Double(cleaned.dropFirst().dropLast()).map { -$0 }
        }
        return nil
    }

    static func normalizeDate(_ raw: String, fallback: Date) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count >= 10 {
            let candidate = String(trimmed.prefix(10)).replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ".", with: "-")
            if DateKey.isValidKey(candidate) { return candidate }
        }
        let digits = trimmed.filter { $0.isNumber }
        if digits.count >= 8 {
            let y = String(digits.prefix(4))
            let m = String(digits.dropFirst(4).prefix(2))
            let d = String(digits.dropFirst(6).prefix(2))
            let key = "\(y)-\(m.paddingLeft(to: 2, with: "0"))-\(d.paddingLeft(to: 2, with: "0"))"
            if DateKey.isValidKey(key) { return key }
            let y2 = String(digits.prefix(4))
            let rawM = Int(digits.dropFirst(4).prefix(2)) ?? 0
            if rawM > 0, digits.count >= 7 {
                // 形如 2026111（7 位）：年 + 月 + 日
                let m2 = String(digits.dropFirst(4).prefix(1))
                let d2 = String(digits.dropFirst(5).prefix(2))
                let key2 = "\(y2)-\(m2.paddingLeft(to: 2, with: "0"))-\(d2.paddingLeft(to: 2, with: "0"))"
                if DateKey.isValidKey(key2) { return key2 }
            }
        }
        if let regex = try? NSRegularExpression(pattern: "(\\d{4})[^0-9]+(\\d{1,2})[^0-9]+(\\d{1,2})") {
            let ns = trimmed as NSString
            if let m = regex.firstMatch(in: trimmed, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges >= 4 {
                let y = ns.substring(with: m.range(at: 1))
                let mo = ns.substring(with: m.range(at: 2)).paddingLeft(to: 2, with: "0")
                let d = ns.substring(with: m.range(at: 3)).paddingLeft(to: 2, with: "0")
                let key = "\(y)-\(mo)-\(d)"
                if DateKey.isValidKey(key) { return key }
            }
        }
        return DateKey.isValidKey(DateKey.key(from: fallback)) ? DateKey.key(from: fallback) : "2026-01-01"
    }

    private static func normalizeMerchant(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "有限公司", with: "")
            .replacingOccurrences(of: "科技", with: "")
            .replacingOccurrences(of: "（", with: "(")
    }
}

private extension String {
    func paddingLeft(to length: Int, with pad: String) -> String {
        if count >= length { return self }
        return String(repeating: pad, count: length - count) + self
    }
}