import Foundation

// MARK: - v7.0 对账中心 2.0：账单解析后的去重、退款冲销、转账识别、缺失项补录（纯 Foundation）

enum ReconcileStatusV7: String, Equatable, Sendable {
    case matched, missing, duplicate, refund, transfer

    var title: String {
        switch self {
        case .matched: return "已匹配"
        case .missing: return "待补录"
        case .duplicate: return "重复项"
        case .refund: return "退款冲销"
        case .transfer: return "内部转账"
        }
    }

    var emoji: String {
        switch self {
        case .matched: return "✅"
        case .missing: return "🟠"
        case .duplicate: return "♻️"
        case .refund: return "↩️"
        case .transfer: return "🔁"
        }
    }
}

struct ReconcileItemV7: Identifiable, Equatable, Sendable {
    var id: String
    var dateKey: String
    var amount: Double
    var type: TxType
    var merchant: String
    var note: String
    var categoryId: String
    var status: ReconcileStatusV7
    var matchedTxId: String?
    var detail: String
}

struct ReconcileSummaryV7: Equatable, Sendable {
    var formatLabel: String
    var rowCount: Int
    var matchedCount: Int
    var missingCount: Int
    var duplicateCount: Int
    var refundCount: Int
    var transferCount: Int
    var statementExpense: Double
    var statementIncome: Double
    var missingAmount: Double
    var skipped: Int
    var warnings: [String]
    var subscriptionCandidates: Int
    var summaryText: String
}

struct ReconcileReportV7: Equatable, Sendable {
    var sourceLabel: String
    var items: [ReconcileItemV7]
    var summary: ReconcileSummaryV7
    var isEmpty: Bool { items.isEmpty }
    var missingItems: [ReconcileItemV7] { items.filter { $0.status == .missing } }
}

enum ReconcileV7 {

    static let sampleCSV = """
    微信支付账单明细
    交易时间,交易类型,交易对方,商品,收/支,金额(元),当前状态
    2026-12-20 12:30:00,商户消费,瑞幸咖啡,生椰拿铁,支出,¥18.00,支付成功
    2026-12-21 09:10:00,商户消费,广州地铁,地铁票,支出,¥6.00,支付成功
    2026-12-21 09:10:00,商户消费,广州地铁,地铁票,支出,¥6.00,支付成功
    2026-12-22 20:05:00,商户消费,美团外卖,晚餐,支出,¥32.50,支付成功
    2026-12-23 10:00:00,退款,瑞幸咖啡,生椰拿铁退款,收入,¥18.00,已退款
    2026-12-24 18:00:00,零钱提现,招商银行,提现到银行卡,/,¥200.00,已到账
    """

    static func normalize(_ raw: String) -> String {
        let lowered = raw.lowercased()
        var out = ""
        for u in lowered.unicodeScalars {
            if (u.value >= 97 && u.value <= 122) || (u.value >= 48 && u.value <= 57) || (0x4E00...0x9FFF).contains(u.value) {
                out.unicodeScalars.append(u)
            }
        }
        return out
    }

    static func fingerprint(dateKey: String, amount: Double, type: TxType, merchant: String) -> String {
        "\(dateKey)|\(Int((amount * 100).rounded()))|\(type.rawValue)|\(normalize(merchant))"
    }

    private static func isRefundText(_ text: String) -> Bool {
        text.contains("退款") || text.contains("退回") || text.lowercased().contains("refund")
    }

    private static func isTransferText(_ text: String) -> Bool {
        text.contains("提现") || text.contains("转账") || text.contains("还款") || text.contains("零钱通")
            || text.contains("余额宝") || text.contains("理财通") || text.contains("内部划转")
    }

    private static func daysBetween(_ a: String, _ b: String) -> Int {
        let cal = DateKey.calendar
        let d0 = cal.startOfDay(for: DateKey.date(from: a))
        let d1 = cal.startOfDay(for: DateKey.date(from: b))
        return abs(cal.dateComponents([.day], from: d0, to: d1).day ?? 999)
    }

    private static func sameMerchant(_ row: StatementImportRow, _ tx: Tx) -> Bool {
        let a = normalize(row.merchant + row.note)
        let b = normalize(tx.note)
        if a.isEmpty || b.isEmpty { return true }
        return a.contains(b) || b.contains(a)
    }

    static func analyze(text: String, data: LedgerData, accountId: String? = nil, now: Date = Date()) -> ReconcileReportV7 {
        let parsed = StatementAutoImportV5.parse(text: text, categories: data.categories, defaultDate: now)
        var usedTxIds: Set<String> = []
        var seen: Set<String> = []
        var items: [ReconcileItemV7] = []
        var warnings = parsed.warnings
        if parsed.rows.isEmpty, !parsed.warnings.contains("没有识别到流水行") {
            warnings.append("没有识别到流水行，请检查表头是否包含交易时间与金额")
        }

        for (idx, row) in parsed.rows.enumerated() {
            let combined = row.merchant + " " + row.note
            let fp = fingerprint(dateKey: row.dateKey, amount: row.amount, type: row.type, merchant: row.merchant)
            let id = "rc-\(idx)-\(fp.hashValue)"
            let detailBase = row.note.isEmpty ? row.merchant : row.note

            if isTransferText(combined) {
                items.append(ReconcileItemV7(id: id, dateKey: row.dateKey, amount: row.amount, type: row.type,
                                             merchant: row.merchant, note: row.note, categoryId: row.categoryId,
                                             status: .transfer, matchedTxId: nil,
                                             detail: "内部转账 / 还款 / 提现不重复入账"))
                continue
            }
            if isRefundText(combined) {
                let matched = data.transactions.first { tx in
                    tx.type == .expense && !usedTxIds.contains(tx.id) && abs(tx.amount - row.amount) <= 0.01
                        && daysBetween(tx.date, row.dateKey) <= 45 && sameMerchant(row, tx)
                }
                if let m = matched { usedTxIds.insert(m.id) }
                items.append(ReconcileItemV7(id: id, dateKey: row.dateKey, amount: row.amount, type: row.type,
                                             merchant: row.merchant, note: row.note, categoryId: row.categoryId,
                                             status: .refund, matchedTxId: matched?.id,
                                             detail: matched == nil ? "退款已识别，未找到对应支出，可手动冲销" : "已冲销原支出「\(matched?.note ?? "")」"))
                continue
            }
            if seen.contains(fp) {
                items.append(ReconcileItemV7(id: id, dateKey: row.dateKey, amount: row.amount, type: row.type,
                                             merchant: row.merchant, note: row.note, categoryId: row.categoryId,
                                             status: .duplicate, matchedTxId: nil,
                                             detail: "账单内重复行，已自动去重"))
                continue
            }
            seen.insert(fp)

            let matched = data.transactions.first { tx in
                guard tx.type == row.type, !usedTxIds.contains(tx.id) else { return false }
                guard abs(tx.amount - row.amount) <= 0.01 else { return false }
                guard daysBetween(tx.date, row.dateKey) <= 1 else { return false }
                return sameMerchant(row, tx)
            }
            if let m = matched {
                usedTxIds.insert(m.id)
                items.append(ReconcileItemV7(id: id, dateKey: row.dateKey, amount: row.amount, type: row.type,
                                             merchant: row.merchant, note: row.note, categoryId: row.categoryId,
                                             status: .matched, matchedTxId: m.id,
                                             detail: "已匹配账本流水「\(m.note.isEmpty ? detailBase : m.note)」"))
            } else {
                items.append(ReconcileItemV7(id: id, dateKey: row.dateKey, amount: row.amount, type: row.type,
                                             merchant: row.merchant, note: row.note, categoryId: row.categoryId,
                                             status: .missing, matchedTxId: nil,
                                             detail: "账本中缺少这笔，可一键补录"))
            }
        }

        let matchedCount = items.filter { $0.status == .matched }.count
        let missingCount = items.filter { $0.status == .missing }.count
        let duplicateCount = items.filter { $0.status == .duplicate }.count
        let refundCount = items.filter { $0.status == .refund }.count
        let transferCount = items.filter { $0.status == .transfer }.count
        let statementExpense = Money.round2(items.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount })
        let statementIncome = Money.round2(items.filter { $0.type == .income }.reduce(0) { $0 + $1.amount })
        let missingAmount = Money.round2(items.filter { $0.status == .missing }.reduce(0) { $0 + $1.amount })
        let subs = StatementAutoImportV5.subscriptionCandidates(rows: parsed.rows)
        let summaryText: String
        if items.isEmpty {
            summaryText = "还没有可对账的流水"
        } else if missingCount == 0 && duplicateCount == 0 {
            summaryText = "对账完成：\(matchedCount) 笔已匹配，退款 \(refundCount) 笔、内部转账 \(transferCount) 笔已自动排重"
        } else {
            summaryText = "对账完成：已匹配 \(matchedCount) 笔，待补录 \(missingCount) 笔，去重 \(duplicateCount) 笔，退款 \(refundCount) 笔"
        }
        let summary = ReconcileSummaryV7(formatLabel: parsed.formatLabel, rowCount: items.count, matchedCount: matchedCount,
                                         missingCount: missingCount, duplicateCount: duplicateCount, refundCount: refundCount,
                                         transferCount: transferCount, statementExpense: statementExpense,
                                         statementIncome: statementIncome, missingAmount: missingAmount,
                                         skipped: parsed.skipped, warnings: warnings, subscriptionCandidates: subs.count,
                                         summaryText: summaryText)
        return ReconcileReportV7(sourceLabel: parsed.formatLabel, items: items, summary: summary)
    }

    static func draftsForMissing(_ report: ReconcileReportV7, data: LedgerData, accountId: String? = nil) -> [TxDraft] {
        let validAccounts = data.spendableAccounts
        let fallbackAcc = validAccounts.first(where: { $0.id == accountId })?.id ?? validAccounts.first?.id ?? data.accounts.first?.id ?? "wx"
        return report.items.filter { $0.status == .missing }.map { item in
            let kind: CategoryKind = item.type == .income ? .income : .expense
            let pool = data.categories.filter { $0.type == kind }
            var catId = pool.first(where: { $0.id == item.categoryId })?.id ?? ""
            if catId.isEmpty {
                catId = QuickParser.guessCategoryId("\(item.merchant) \(item.note)", type: item.type, categories: pool)
            }
            if catId.isEmpty || !pool.contains(where: { $0.id == catId }) {
                catId = pool.first(where: { $0.id == (item.type == .income ? "other_in" : "other") })?.id ?? pool.first?.id ?? ""
            }
            var draft = TxDraft.new(type: item.type, categoryId: catId, accountId: fallbackAcc, date: DateKey.date(from: item.dateKey))
            draft.amountText = TxDraft.text(from: item.amount)
            let combined = item.note.isEmpty ? item.merchant : (item.note.contains(item.merchant) || item.merchant.isEmpty ? item.note : "\(item.merchant)·\(item.note)")
            draft.note = combined.trimmingCharacters(in: .whitespacesAndNewlines)
            return draft
        }
    }
}