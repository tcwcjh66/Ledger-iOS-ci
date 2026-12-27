import Foundation

// MARK: - 通用 CSV 导入（Ledger 导出格式 / 同类记账软件导出的 日期,类型,分类,账户,金额,备注）

enum CSVImportError: LocalizedError {
    case empty
    case missingHeader
    case noValidRows

    var errorDescription: String? {
        switch self {
        case .empty: return "CSV 文件是空的"
        case .missingHeader: return "没有找到表头行（需要包含 日期 与 金额 列）"
        case .noValidRows: return "没有可导入的有效流水"
        }
    }
}

enum CSVImport {
    static func template() -> String {
        "日期,类型,分类,账户,金额,备注\n2026-12-01,支出,餐饮,微信钱包,25.00,#午饭 面馆\n2026-12-02,收入,兼职,支付宝,300.00,#家教"
    }

    /// 解析 CSV 文本为待入账草稿；分类 / 账户按名称匹配，匹配不到时用关键词猜分类、回退默认账户
    static func parse(_ rawText: String, data: LedgerData) throws -> [TxDraft] {
        let text = rawText.replacingOccurrences(of: "\u{FEFF}", with: "")
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw CSVImportError.empty }
        let lines = text.components(separatedBy: CharacterSet.newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let hi = lines.firstIndex(where: { l in
            let cols = StatementParser.splitCSV(l)
            let hasDate = cols.contains { $0 == "日期" || $0.lowercased() == "date" }
            let hasAmount = cols.contains { $0.contains("金额") || $0.lowercased().contains("amount") }
            return hasDate && hasAmount
        }) else { throw CSVImportError.missingHeader }

        let headers = StatementParser.splitCSV(lines[hi])
        func idx(_ names: [String]) -> Int? {
            for n in names {
                if let i = headers.firstIndex(where: { $0 == n }) { return i }
                if let i = headers.firstIndex(where: { $0.contains(n) }) { return i }
            }
            return nil
        }
        guard let iDate = idx(["日期", "date", "交易时间"]), let iAmount = idx(["金额", "amount"]) else { throw CSVImportError.missingHeader }
        let iType = idx(["类型", "type", "收/支"])
        let iCat = idx(["分类", "category", "类别"])
        let iAcc = idx(["账户", "account", "支付方式"])
        let iNote = idx(["备注", "note", "说明", "商品"])

        var out: [TxDraft] = []
        for line in lines[(hi + 1)...] {
            let cols = StatementParser.splitCSV(line)
            guard cols.count > max(iDate, iAmount) else { continue }
            let dateKey = normalizeDate(cols[iDate])
            let d = DateKey.date(from: dateKey)
            let cleanedAmount = cols[iAmount].replacingOccurrences(of: "¥", with: "").replacingOccurrences(of: "￥", with: "")
                .replacingOccurrences(of: ",", with: "").replacingOccurrences(of: "元", with: "").trimmingCharacters(in: .whitespaces)
            guard let rawAmount = Double(cleanedAmount), abs(rawAmount) > 0 else { continue }
            let amount = Money.round2(abs(rawAmount))

            var type: TxType = .expense
            if let it = iType, it < cols.count {
                let tv = cols[it].lowercased()
                if tv.contains("收入") || tv.contains("income") || tv == "in" { type = .income }
                else if tv.contains("转账") || tv.contains("transfer") { continue }
                else if tv.contains("支出") || tv.contains("expense") || tv == "out" { type = .expense }
                else if rawAmount > 0 && (tv == "" ) { type = .expense }
            }
            let note = iNote.flatMap { $0 < cols.count ? cols[$0] : nil } ?? ""
            let catName = iCat.flatMap { $0 < cols.count ? cols[$0] : nil } ?? ""
            let accName = iAcc.flatMap { $0 < cols.count ? cols[$0] : nil } ?? ""

            let kind: CategoryKind = type == .income ? .income : .expense
            var catId = data.categories.first { $0.type == kind && $0.name == catName }?.id
            if catId == nil {
                catId = QuickParser.guessCategoryId([note, catName].joined(separator: " "), type: type, categories: data.categories.filter { $0.type == kind })
            }
            if catId == nil || catId == "", kind == .income { catId = "other_in" } else if catId == nil || catId == "" { catId = "other" }

            var accId = data.spendableAccounts.first { $0.name == accName }?.id
            if accId == nil {
                if accName.contains("微信") { accId = "wx" }
                else if accName.contains("支付宝") { accId = "alipay" }
                else if accName.contains("信用") || accName.contains("花呗") { accId = "credit" }
                else if accName.contains("现金") { accId = "cash" }
                else if accName.contains("银行") || accName.contains("储蓄") { accId = "bank" }
            }
            if accId == nil || !data.spendableAccounts.contains(where: { $0.id == accId }) { accId = data.spendableAccounts.first?.id ?? "wx" }

            var draft = TxDraft.new(type: type, date: d)
            draft.amountText = TxDraft.text(from: amount)
            draft.categoryId = catId ?? ""
            draft.accountId = accId ?? "wx"
            draft.note = note
            out.append(draft)
        }
        guard !out.isEmpty else { throw CSVImportError.noValidRows }
        return out
    }

    static func normalizeDate(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard t.count >= 10 else { return s }
        let head = String(t.prefix(10)).replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ".", with: "-")
        let parts = head.split(separator: "-")
        guard parts.count == 3, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]), m >= 1, m <= 12, d >= 1, d <= 31 else { return s }
        return String(format: "%04d-%02d-%02d", y, m, d)
    }
}
