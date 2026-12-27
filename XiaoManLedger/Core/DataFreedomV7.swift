import Foundation

// MARK: - v7.0 数据自由 2.0：多平台导入、标准 .ledger、多表 CSV 导出、版本化快照与差异对比

enum DataFreedomSourceV7: String, CaseIterable, Codable, Identifiable, Sendable {
    case ledger, qianji, yimu, icost, suishouji, shark, alipay, wechat, generic

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ledger: return "Ledger 标准 .ledger"
        case .qianji: return "钱迹"
        case .yimu: return "一木记账"
        case .icost: return "iCost"
        case .suishouji: return "随手记"
        case .shark: return "鲨鱼记账"
        case .alipay: return "支付宝账单"
        case .wechat: return "微信支付账单"
        case .generic: return "通用 CSV"
        }
    }

    var emoji: String {
        switch self {
        case .ledger: return "🧊"
        case .qianji: return "📘"
        case .yimu: return "🌿"
        case .icost: return "💛"
        case .suishouji: return "🧾"
        case .shark: return "🦈"
        case .alipay: return "🔵"
        case .wechat: return "🟢"
        case .generic: return "📄"
        }
    }

    var detail: String {
        switch self {
        case .ledger: return "Ledger 专属标准格式，可跨设备完整迁移全部账本数据"
        case .qianji: return "钱迹导出 CSV：时间、分类、金额、备注、收支"
        case .yimu: return "一木导出 CSV：日期、分类、金额、备注、类型"
        case .icost: return "iCost 导出 CSV：日期、金额、分类、备注"
        case .suishouji: return "随手记导出 CSV：日期、类别、金额、备注"
        case .shark: return "鲨鱼记账导出 CSV，自动识别表头"
        case .alipay: return "支付宝账单 CSV / 文本，自动去重并识别分类"
        case .wechat: return "微信支付账单明细，兼容微信导出的 CSV"
        case .generic: return "任意含日期、金额、备注列的 CSV"
        }
    }

    var migrationSource: MigrationSource? {
        switch self {
        case .qianji: return .qianji
        case .yimu: return .yimu
        case .icost: return .icost
        case .suishouji: return .suishouji
        case .shark, .generic: return .generic
        default: return nil
        }
    }

    static var importableCases: [DataFreedomSourceV7] {
        [.alipay, .wechat, .qianji, .yimu, .icost, .suishouji, .shark, .generic, .ledger]
    }
}

struct DataFreedomOutcomeV7: Equatable, Sendable {
    var source: DataFreedomSourceV7
    var drafts: [TxDraft]
    var totalRows: Int
    var skippedRows: Int
    var warnings: [String]
    var summary: String
    var isEmpty: Bool { drafts.isEmpty }
}

struct LedgerEnvelopeV7: Codable, Equatable, Sendable {
    var format: String
    var version: Int
    var exportedAt: String
    var data: LedgerData
}

struct SnapshotV7: Identifiable, Codable, Equatable, Sendable {
    var id: String
    var label: String
    var createdAt: Date
    var txCount: Int
    var netWorth: Double
    var payload: Data
}

struct SnapshotDiffV7: Equatable, Sendable {
    var added: Int
    var removed: Int
    var modified: Int
    var netWorthDelta: Double
    var lines: [String]
    var summary: String
    var hasChange: Bool { added + removed + modified > 0 || abs(netWorthDelta) > 0.005 }
}

enum DataFreedomV7 {
    static let snapshotKey = "xm.freedom.snapshots.v7"
    static let maxSnapshots = 12

    // MARK: 标准 .ledger

    static func exportLedger(data: LedgerData, now: Date = Date()) -> Data? {
        let env = LedgerEnvelopeV7(format: "ledger.standard", version: 1,
                                   exportedAt: ISO8601DateFormatter().string(from: now), data: data)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try? enc.encode(env)
    }

    static func importLedger(_ raw: Data) -> LedgerData? {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        if let env = try? dec.decode(LedgerEnvelopeV7.self, from: raw), env.format.hasPrefix("ledger") {
            return env.data
        }
        if let data = try? dec.decode(LedgerData.self, from: raw) {
            return data
        }
        let plain = JSONDecoder()
        if let data = try? plain.decode(LedgerData.self, from: raw) { return data }
        return nil
    }

    // MARK: 多表 CSV

    private static func csvCell(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }

    private static func csvLine(_ cells: [String]) -> String {
        cells.map(csvCell).joined(separator: ",")
    }

    static func exportExcelCSV(data: LedgerData, now: Date = Date()) -> [String: String] {
        var txRows = [csvLine(["id", "date", "time", "type", "amount", "category", "account", "note", "goalId"])]
        for t in data.transactions {
            let cat = data.categories.first(where: { $0.id == t.categoryId })?.name ?? t.categoryId ?? "未分类"
            let acc = data.accounts.first(where: { $0.id == t.accountId })?.name ?? t.accountId
            let tf = DateFormatter()
            tf.locale = Locale(identifier: "en_US_POSIX")
            tf.dateFormat = "HH:mm"
            txRows.append(csvLine([t.id, t.date, tf.string(from: t.createdAt), t.type.rawValue,
                                   String(format: "%.2f", t.amount), cat, acc, t.note, t.goalId ?? ""]))
        }
        var accountRows = [csvLine(["id", "name", "type", "initial", "balance", "creditLimit"])]
        for a in data.accounts {
            accountRows.append(csvLine([a.id, a.name, a.type.rawValue, String(format: "%.2f", a.initial),
                                        String(format: "%.2f", LedgerMath.accountBalance(a, in: data.transactions)),
                                        String(format: "%.2f", a.creditLimit)]))
        }
        var categoryRows = [csvLine(["id", "name", "type", "budget", "spent"])]
        for c in data.categories {
            let spent = data.transactions.filter { $0.type == (c.type == .income ? .income : .expense) && $0.categoryId == c.id }
                .reduce(0) { $0 + $1.amount }
            categoryRows.append(csvLine([c.id, c.name, c.type.rawValue, String(format: "%.2f", c.budget), String(format: "%.2f", spent)]))
        }
        var goalRows = [csvLine(["id", "name", "target", "icon", "deadline"])]
        for g in data.goals {
            goalRows.append(csvLine([g.id, g.name, String(format: "%.2f", g.target), g.icon, g.deadline ?? ""]))
        }
        var recurringRows = [csvLine(["id", "type", "amount", "categoryId", "accountId", "day", "note", "enabled"])]
        for r in data.recurring {
            recurringRows.append(csvLine([r.id, r.type.rawValue, String(format: "%.2f", r.amount), r.categoryId, r.accountId,
                                          String(r.day), r.note, r.enabled ? "1" : "0"]))
        }
        let stats = LedgerMath.monthStats(DateKey.currentYM(now: now), txs: data.transactions)
        let nw = LedgerMath.netWorth(accounts: data.accounts, txs: data.transactions)
        let summaryRows = [
            csvLine(["metric", "value"]),
            csvLine(["exportedAt", ISO8601DateFormatter().string(from: now)]),
            csvLine(["transactions", String(data.transactions.count)]),
            csvLine(["monthIncome", String(format: "%.2f", stats.income)]),
            csvLine(["monthExpense", String(format: "%.2f", stats.expense)]),
            csvLine(["netWorth", String(format: "%.2f", nw.net)])
        ]
        return [
            "transactions.csv": txRows.joined(separator: "\n"),
            "accounts.csv": accountRows.joined(separator: "\n"),
            "categories.csv": categoryRows.joined(separator: "\n"),
            "goals.csv": goalRows.joined(separator: "\n"),
            "recurring.csv": recurringRows.joined(separator: "\n"),
            "summary.csv": summaryRows.joined(separator: "\n")
        ]
    }

    static func exportExcelCSVData(data: LedgerData, now: Date = Date()) -> Data? {
        let sheets = exportExcelCSV(data: data, now: now)
        let body = sheets.keys.sorted().map { key in "# Sheet: \(key)\n\(sheets[key] ?? "")" }.joined(separator: "\n\n")
        return body.data(using: .utf8)
    }

    // MARK: 多平台导入

    static func parseImport(source: DataFreedomSourceV7, text: String, data: LedgerData, now: Date = Date()) -> DataFreedomOutcomeV7 {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            return DataFreedomOutcomeV7(source: source, drafts: [], totalRows: 0, skippedRows: 0,
                                        warnings: ["内容是空的"], summary: "把导出的 CSV / 账单文本粘贴进来，或从文件选择")
        }
        if source == .ledger {
            guard let decoded = importLedger(Data(raw.utf8)) else {
                return DataFreedomOutcomeV7(source: source, drafts: [], totalRows: 0, skippedRows: 1,
                                            warnings: ["不是有效的 .ledger 标准文件"], summary: "无法解析 .ledger 文件")
            }
            let drafts = decoded.transactions.map { t -> TxDraft in
                var d = TxDraft.new(type: t.type, categoryId: t.categoryId ?? "", accountId: t.accountId, date: DateKey.date(from: t.date))
                d.amountText = TxDraft.text(from: t.amount)
                d.note = t.note
                return d
            }
            return DataFreedomOutcomeV7(source: source, drafts: drafts, totalRows: drafts.count, skippedRows: 0,
                                        warnings: [], summary: "标准 .ledger 解析成功：\(drafts.count) 笔流水、\(decoded.accounts.count) 个账户")
        }
        if source == .alipay || source == .wechat {
            let parsed = StatementAutoImportV5.parse(text: text, categories: data.categories, defaultDate: now)
            let fallbackAcc = data.spendableAccounts.first(where: { $0.id == (source == .wechat ? "wx" : "ali") })?.id
                ?? data.spendableAccounts.first(where: { $0.id == data.settings.lastAccountId })?.id
                ?? data.spendableAccounts.first?.id ?? data.accounts.first?.id ?? ""
            var seen = Set<String>()
            var drafts: [TxDraft] = []
            var duplicateRows = 0
            for row in parsed.rows {
                let fp = "\(row.dateKey)|\(row.type.rawValue)|\(Int((row.amount * 100).rounded()))|\(row.merchant)|\(row.note)"
                if seen.contains(fp) { duplicateRows += 1; continue }
                seen.insert(fp)
                let pool = data.categories.filter { $0.type == (row.type == .income ? .income : .expense) }
                var cat = pool.first(where: { $0.id == row.categoryId })?.id ?? ""
                if cat.isEmpty { cat = QuickParser.guessCategoryId(row.merchant + row.note, type: row.type, categories: pool) }
                if cat.isEmpty { cat = pool.first?.id ?? "" }
                var d = TxDraft.new(type: row.type, categoryId: cat, accountId: fallbackAcc, date: DateKey.date(from: row.dateKey))
                d.amountText = TxDraft.text(from: row.amount)
                d.note = (row.note.isEmpty ? row.merchant : (row.note.contains(row.merchant) ? row.note : "\(row.merchant)·\(row.note)")).trimmingCharacters(in: .whitespacesAndNewlines)
                drafts.append(d)
            }
            var warnings = parsed.warnings
            if duplicateRows > 0 { warnings.append("已跳过 \(duplicateRows) 行账单内重复流水") }
            let summary = drafts.isEmpty ? "没有识别到可导入流水，请确认是支付宝 / 微信导出的账单文件" :
                "\(source.title)解析成功：可导入 \(drafts.count) 笔，跳过 \(parsed.skipped + duplicateRows) 行"
            return DataFreedomOutcomeV7(source: source, drafts: drafts, totalRows: parsed.rows.count + parsed.skipped,
                                        skippedRows: parsed.skipped + duplicateRows, warnings: warnings, summary: summary)
        }
        let fallbackAcc = data.spendableAccounts.first(where: { $0.id == data.settings.lastAccountId })?.id
            ?? data.spendableAccounts.first?.id ?? data.accounts.first?.id ?? ""
        let defaultExpense = data.categories.first(where: { $0.type == .expense && $0.id == "other" })?.id
            ?? data.categories.first(where: { $0.type == .expense })?.id ?? ""
        let defaultIncome = data.categories.first(where: { $0.type == .income && $0.id == "other_in" })?.id
            ?? data.categories.first(where: { $0.type == .income })?.id ?? ""
        let preview = MigrationEngine.buildPreview(text: text, source: source.migrationSource ?? .generic,
                                                   defaultAccountId: fallbackAcc, defaultExpenseCategoryId: defaultExpense,
                                                   defaultIncomeCategoryId: defaultIncome, categories: data.categories,
                                                   accounts: data.accounts, now: now)
        let filtered = MigrationEngine.filterDuplicates(preview.drafts, existing: data.transactions)
        let dupCount = preview.drafts.count - filtered.count
        var warnings = preview.errors
        if dupCount > 0 { warnings.append("已自动过滤 \(dupCount) 笔与现有账本重复的流水") }
        let summary = filtered.isEmpty
            ? "没有可导入的新流水（可能全部重复或格式不匹配）"
            : "\(source.title)解析成功：可导入 \(filtered.count) 笔，跳过 \(preview.skippedRows + dupCount) 行"
        return DataFreedomOutcomeV7(source: source, drafts: filtered, totalRows: preview.totalRows,
                                    skippedRows: preview.skippedRows + dupCount, warnings: warnings, summary: summary)
    }

    // MARK: 版本化快照

    static func loadSnapshots(defaults: UserDefaults = .standard) -> [SnapshotV7] {
        guard let d = defaults.data(forKey: snapshotKey),
              let list = try? JSONDecoder().decode([SnapshotV7].self, from: d) else { return [] }
        return list.sorted { $0.createdAt > $1.createdAt }
    }

    static func saveSnapshots(_ list: [SnapshotV7], defaults: UserDefaults = .standard) {
        let trimmed = Array(list.sorted { $0.createdAt > $1.createdAt }.prefix(maxSnapshots))
        if let d = try? JSONEncoder().encode(trimmed) { defaults.set(d, forKey: snapshotKey) }
    }

    static func makeSnapshot(label: String, data: LedgerData, now: Date = Date(), defaults: UserDefaults = .standard) -> SnapshotV7? {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let payload = try? encoder.encode(data) else { return nil }
        let nw = LedgerMath.netWorth(accounts: data.accounts, txs: data.transactions).net
        let snap = SnapshotV7(id: "snap-\(Int(now.timeIntervalSince1970))-\(Int.random(in: 1000...9999))",
                              label: label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "快照 \(DateKey.todayKey(now: now))" : label,
                              createdAt: now, txCount: data.transactions.count, netWorth: nw, payload: payload)
        var list = loadSnapshots(defaults: defaults)
        list.insert(snap, at: 0)
        saveSnapshots(list, defaults: defaults)
        return snap
    }

    static func data(from snapshot: SnapshotV7) -> LedgerData? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(LedgerData.self, from: snapshot.payload)
    }

    static func diff(old: SnapshotV7, new: SnapshotV7) -> SnapshotDiffV7 {
        guard let a = data(from: old), let b = data(from: new) else {
            return SnapshotDiffV7(added: 0, removed: 0, modified: 0, netWorthDelta: 0, lines: ["快照数据损坏，无法对比"], summary: "无法对比")
        }
        let aMap = Dictionary(uniqueKeysWithValues: a.transactions.map { ($0.id, $0) })
        let bMap = Dictionary(uniqueKeysWithValues: b.transactions.map { ($0.id, $0) })
        var added = 0, removed = 0, modified = 0
        var lines: [String] = []
        for (id, t) in bMap where aMap[id] == nil {
            added += 1
            if lines.count < 6 { lines.append("＋ \(t.date) \(t.type == .expense ? "支出" : "收入") \(Money.symbol(t.amount)) \(t.note)") }
        }
        for (id, t) in aMap where bMap[id] == nil {
            removed += 1
            if lines.count < 8 { lines.append("－ \(t.date) \(t.type == .expense ? "支出" : "收入") \(Money.symbol(t.amount)) \(t.note)") }
        }
        for (id, newTx) in bMap {
            guard let oldTx = aMap[id] else { continue }
            if abs(newTx.amount - oldTx.amount) > 0.005 || newTx.note != oldTx.note || newTx.categoryId != oldTx.categoryId || newTx.date != oldTx.date {
                modified += 1
                if lines.count < 10 { lines.append("✎ \(oldTx.note) → \(newTx.note)，\(Money.symbol(oldTx.amount)) → \(Money.symbol(newTx.amount))") }
            }
        }
        let delta = Money.round2(new.netWorth - old.netWorth)
        if abs(delta) > 0.005 {
            lines.insert("净资产变化：\(delta >= 0 ? "+" : "")\(Money.symbol(delta))", at: 0)
        }
        let summary = added + removed + modified == 0 && abs(delta) < 0.005
            ? "两份快照完全一致，没有新增或修改"
            : "新增 \(added) 笔，删除 \(removed) 笔，修改 \(modified) 笔，净资产变化 \(delta >= 0 ? "+" : "")\(Money.symbol(delta))"
        if lines.isEmpty { lines.append("流水没有变化，资产结构保持一致") }
        return SnapshotDiffV7(added: added, removed: removed, modified: modified, netWorthDelta: delta,
                              lines: lines, summary: summary)
    }
}