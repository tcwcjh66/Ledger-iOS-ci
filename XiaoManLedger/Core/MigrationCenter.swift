import Foundation

// MARK: - v3.6 数据搬家中心：钱迹 / 一木 / iCost / 随手记 / 通用 CSV 列映射、预检与回滚支撑（纯 Foundation）

enum MigrationSource: String, Codable, CaseIterable, Hashable, Sendable {
    case generic, qianji, yimu, icost, suishouji

    var title: String {
        switch self {
        case .generic: return "通用 CSV"
        case .qianji: return "钱迹"
        case .yimu: return "一木记账"
        case .icost: return "iCost"
        case .suishouji: return "随手记"
        }
    }

    var emoji: String {
        switch self {
        case .generic: return "📄"
        case .qianji: return "📘"
        case .yimu: return "🌿"
        case .icost: return "💛"
        case .suishouji: return "🧾"
        }
    }

    var hint: String {
        switch self {
        case .generic: return "任意带表头的 CSV：日期 / 金额 / 备注 三列即可，其余可手动映射"
        case .qianji: return "钱迹导出 CSV：时间、分类、金额、备注、收支、账户"
        case .yimu: return "一木导出 CSV：日期、分类、金额、备注、类型"
        case .icost: return "iCost 导出 CSV：日期、金额、分类、备注、账户"
        case .suishouji: return "随手记导出 CSV：日期、类别、金额、备注、账户"
        }
    }
}

struct MigrationMapping: Codable, Equatable, Sendable {
    var dateColumn: Int = 0
    var amountColumn: Int = 1
    var typeColumn: Int? = nil
    var noteColumn: Int? = nil
    var categoryColumn: Int? = nil
    var accountColumn: Int? = nil
    var hasHeader: Bool = true
}

struct MigrationPreview: Equatable, Sendable {
    var source: MigrationSource
    var headers: [String]
    var mapping: MigrationMapping
    var drafts: [TxDraft]
    var errors: [String]
    var totalRows: Int
    var skippedRows: Int
    var isEmpty: Bool { drafts.isEmpty }
}

enum MigrationEngine {

    // MARK: CSV 解析（支持引号、逗号、换行、BOM）

    static func parseCSV(_ text: String) -> [[String]] {
        var clean = text
        if clean.hasPrefix("\u{FEFF}") { clean.removeFirst() }
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        let chars = Array(clean)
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
            } else {
                if c == "\"" {
                    inQuotes = true
                } else if c == "," || c == "，" {
                    row.append(field)
                    field = ""
                } else if c == "\n" || c == "\r\n" || c == "\r" {
                    row.append(field)
                    field = ""
                    if row.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                        rows.append(row)
                    }
                    row = []
                } else {
                    field.append(c)
                }
            }
            i += 1
        }
        row.append(field)
        if row.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            rows.append(row)
        }
        return rows
    }

    // MARK: 来源识别与自动映射

    static func detectSource(csv: String) -> MigrationSource {
        let lower = csv.lowercased()
        if lower.contains("钱迹") || lower.contains("qianji") { return .qianji }
        if lower.contains("一木") || lower.contains("yimu") { return .yimu }
        if lower.contains("icost") { return .icost }
        if lower.contains("随手记") || lower.contains("suishouji") { return .suishouji }
        return .generic
    }

    private static func findColumn(_ headers: [String], aliases: [String]) -> Int? {
        let lower = headers.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        for alias in aliases {
            if let idx = lower.firstIndex(where: { $0 == alias.lowercased() || $0.contains(alias.lowercased()) }) {
                return idx
            }
        }
        return nil
    }

    static func autoMapping(headers: [String]) -> MigrationMapping {
        var m = MigrationMapping()
        let date = findColumn(headers, aliases: ["交易时间", "日期", "时间", "交易日期", "date"]) ?? 0
        let amount = findColumn(headers, aliases: ["金额", "交易金额", "金额(元)", "amount"]) ?? min(1, max(0, headers.count - 1))
        m.dateColumn = date
        m.amountColumn = amount
        m.typeColumn = findColumn(headers, aliases: ["收支", "收/支", "类型", "交易类型", "type"])
        m.noteColumn = findColumn(headers, aliases: ["备注", "商品说明", "商品名称", "摘要", "交易对方", "商户", "说明", "note"])
        m.categoryColumn = findColumn(headers, aliases: ["分类", "类别", "交易分类", "消费分类", "category"])
        m.accountColumn = findColumn(headers, aliases: ["账户", "支付账户", "支付方式", "收/付款方式", "account"])
        return m
    }

    // MARK: 单字段解析

    static func parseAmount(_ raw: String) -> Double? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        var negative = false
        if s.hasPrefix("("), s.hasSuffix(")") { negative = true; s = String(s.dropFirst().dropLast()) }
        s = s.replacingOccurrences(of: "¥", with: "").replacingOccurrences(of: "￥", with: "")
            .replacingOccurrences(of: "$", with: "").replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\u{00A0}", with: "")
        if s.hasPrefix("+") { s.removeFirst() }
        if s.hasPrefix("-") { negative.toggle(); s.removeFirst() }
        guard let v = Double(s), v.isFinite, v > 0 else { return nil }
        return Money.round2(negative ? -v : v)
    }

    static func parseDate(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        // 去掉时间部分
        for sep in ["T", " "] where s.contains(sep) {
            s = String(s.split(separator: Character(sep)).first ?? "")
        }
        s = s.replacingOccurrences(of: "年", with: "-").replacingOccurrences(of: "月", with: "-")
            .replacingOccurrences(of: "日", with: "").replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ".", with: "-")
        let parts = s.split(separator: "-").map { Int($0) }
        var y = 0, m = 0, d = 0
        if parts.count == 1, s.count == 8 {
            let str = Array(s)
            y = Int(String(str[0..<4])) ?? 0; m = Int(String(str[4..<6])) ?? 0; d = Int(String(str[6..<8])) ?? 0
        } else if parts.count == 3, let a = parts[0], let b = parts[1], let c = parts[2] {
            if a >= 1000 { y = a; m = b; d = c }
            else if c >= 1000 { y = c; m = a; d = b } // M/d/yyyy
            else { return nil }
        } else {
            return nil
        }
        guard (1900...2200).contains(y), (1...12).contains(m), (1...31).contains(d) else { return nil }
        let key = String(format: "%04d-%02d-%02d", y, m, d)
        return DateKey.isValidKey(key) ? key : nil
    }

    static func parseType(_ raw: String?, signedAmount: Double) -> TxType {
        let s = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.contains("支出") || s.contains("expense") || s == "支" || s.contains("out") { return .expense }
        if s.contains("收入") || s.contains("income") || s == "收" || s.contains("in") { return .income }
        return signedAmount < 0 ? .expense : .income
    }

    // MARK: 预检

    /// 将 CSV 按映射转成待确认草稿；无法识别的行放入 errors 并计入 skippedRows，不会悄悄吞掉
    static func buildPreview(text: String, source: MigrationSource = .generic, mapping: MigrationMapping? = nil,
                             defaultAccountId: String, defaultExpenseCategoryId: String, defaultIncomeCategoryId: String,
                             categories: [LedgerCategory] = [], accounts: [LedgerAccount] = [],
                             now: Date = Date()) -> MigrationPreview {
        let rows = parseCSV(text)
        guard !rows.isEmpty else {
            return MigrationPreview(source: source, headers: [], mapping: MigrationMapping(), drafts: [], errors: ["CSV 是空的，先粘贴或选择文件"], totalRows: 0, skippedRows: 0)
        }
        var headerRow: [String] = []
        var dataRows: [[String]] = []
        if mapping?.hasHeader == false {
            let width = rows.map(\.count).max() ?? 0
            headerRow = (0..<width).map { "列 \($0 + 1)" }
            dataRows = rows
        } else {
            headerRow = rows[0].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            dataRows = Array(rows.dropFirst())
        }
        let map = mapping ?? autoMapping(headers: headerRow)
        var drafts: [TxDraft] = []
        var errors: [String] = []
        var skipped = 0
        let cal = DateKey.calendar
        for (i, row) in dataRows.enumerated() {
            let line = i + (map.hasHeader ? 2 : 1)
            func cell(_ col: Int?) -> String {
                guard let col, col >= 0, col < row.count else { return "" }
                return row[col].trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard map.dateColumn >= 0, map.amountColumn >= 0, map.dateColumn < row.count, map.amountColumn < row.count else {
                skipped += 1; errors.append("第 \(line) 行列数不足"); continue
            }
            let rawDate = cell(map.dateColumn), rawAmount = cell(map.amountColumn)
            guard let dateKey = parseDate(rawDate) else {
                skipped += 1; errors.append("第 \(line) 行日期无法识别：\(rawDate.isEmpty ? "空" : rawDate)"); continue
            }
            guard let signed = parseAmount(rawAmount) else {
                skipped += 1; errors.append("第 \(line) 行金额无法识别：\(rawAmount.isEmpty ? "空" : rawAmount)"); continue
            }
            let type = parseType(cell(map.typeColumn), signedAmount: signed)
            let absAmount = abs(signed)
            var note = cell(map.noteColumn)
            let rawCat = cell(map.categoryColumn)
            let rawAccount = cell(map.accountColumn)
            if note.isEmpty && rawCat.isEmpty { note = type.title }

            let categoryId: String
            if let cat = categories.first(where: { $0.name == rawCat && $0.type == (type == .income ? .income : .expense) }) {
                categoryId = cat.id
            } else if let cat = categories.first(where: { $0.name == rawCat }) {
                categoryId = cat.id
            } else {
                categoryId = type == .income ? defaultIncomeCategoryId : defaultExpenseCategoryId
            }
            let accountId: String
            if let acc = accounts.first(where: { $0.name == rawAccount }) { accountId = acc.id } else { accountId = defaultAccountId }
            guard !accountId.isEmpty, !categoryId.isEmpty else {
                skipped += 1; errors.append("第 \(line) 行缺少默认账户或分类"); continue
            }
            let date = cal.startOfDay(for: DateKey.date(from: dateKey))
            drafts.append(TxDraft(id: nil, type: type, amountText: TxDraft.text(from: absAmount), categoryId: categoryId,
                                  accountId: accountId, toAccountId: "", date: date, note: note))
        }
        return MigrationPreview(source: source, headers: headerRow, mapping: map, drafts: drafts, errors: errors,
                                totalRows: dataRows.count, skippedRows: skipped)
    }

    /// 过滤掉本机已有一模一样的流水（同日期 + 同类型 + 同金额 + 同备注），防止重复导入
    static func filterDuplicates(_ drafts: [TxDraft], existing: [Tx]) -> [TxDraft] {
        var seen = Set(existing.map { "\($0.date)|\($0.type.rawValue)|\(String(format: "%.2f", $0.amount))|\($0.note)" })
        var out: [TxDraft] = []
        for d in drafts {
            let key = "\(DateKey.key(from: d.date))|\(d.type.rawValue)|\(String(format: "%.2f", d.amount))|\(d.note)"
            if seen.contains(key) { continue }
            seen.insert(key)
            out.append(d)
        }
        return out
    }

    static func sampleCSV(_ source: MigrationSource) -> String {
        switch source {
        case .qianji:
            return "交易时间,分类,金额,备注,收支,账户\n2026-12-01 12:30,餐饮,25.00,午饭,支出,微信钱包\n2026-12-02 09:00,工资,3000.00,兼职工资,收入,银行卡"
        case .yimu:
            return "日期,分类,金额,备注,类型\n2026-12-01,餐饮,18.50,食堂午饭,支出\n2026-12-02,交通,4.00,地铁,支出"
        case .icost:
            return "日期,金额,分类,备注,账户\n2026-12-01,12.00,饮品,奶茶,支付宝\n2026-12-03,36.00,餐饮,晚饭,微信钱包"
        case .suishouji:
            return "日期,类别,金额,备注,账户\n2026-12-01,餐饮食品,28.00,早餐,现金\n2026-12-04,交通,6.00,公交,羊城通"
        case .generic:
            return "date,amount,note,category,type\n2026-12-01,-25.00,午饭,餐饮,支出\n2026-12-02,3000.00,工资,工资,收入"
        }
    }
}
