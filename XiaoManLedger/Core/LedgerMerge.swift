import Foundation

// MARK: - v3.4 本地多设备账本合并（无需服务器：隔空投送 / 附近设备传来的 JSON 都走这里）

struct MergeReport: Equatable, Sendable {
    var added: Int = 0
    var updated: Int = 0
    var unchanged: Int = 0
    var conflicts: Int = 0
    var incomingOnlyAccounts: Int = 0
    var incomingOnlyCategories: Int = 0
    var incomingOnlyGoals: Int = 0
    var incomingOnlyRecurring: Int = 0
    // v3.5 云同步 / 家庭共享会一并合并投资持仓
    var investmentAdded: Int = 0
    var investmentUpdated: Int = 0
    // v3.6 同步信封同时合并投资交易流水
    var tradeAdded: Int = 0
    var tradeUpdated: Int = 0
    // v3.8 同步信封同时合并借还款 / 分期
    var debtAdded: Int = 0
    var installmentAdded: Int = 0

    var summary: String {
        var text = "新增 \(added) 笔 · 更新 \(updated) 笔 · 相同 \(unchanged) 笔" + (conflicts > 0 ? " · 冲突取较新 \(conflicts) 笔" : "")
        if investmentAdded > 0 || investmentUpdated > 0 {
            text += " · 投资 新增 \(investmentAdded) / 更新 \(investmentUpdated)"
        }
        if tradeAdded > 0 || tradeUpdated > 0 {
            text += " · 交易 新增 \(tradeAdded) / 更新 \(tradeUpdated)"
        }
        return text
    }
}

enum LedgerMergeError: LocalizedError {
    case invalidPayload
    case sameBook
    var errorDescription: String? {
        switch self {
        case .invalidPayload: return "这个文件不是有效的 Ledger 账本备份"
        case .sameBook: return "这是同一份账本，没有需要合并的内容"
        }
    }
}

enum LedgerMergeEngine {

    /// 合并两个账本：流水按 id 去重，同 id 取 createdAt 较新的一条；账户 / 分类 / 目标 / 周期以本地为准，本地没有的补进来
    static func merge(local: LedgerData, incoming: LedgerData) -> (data: LedgerData, report: MergeReport) {
        var merged = local
        var report = MergeReport()
        var indexByID: [String: Int] = [:]
        for (i, t) in merged.transactions.enumerated() { indexByID[t.id] = i }

        for tx in incoming.transactions {
            if let i = indexByID[tx.id] {
                let old = merged.transactions[i]
                if old == tx {
                    report.unchanged += 1
                } else if tx.createdAt > old.createdAt {
                    // 同 id 但内容不同：取更新时间较新的，并计一次冲突
                    merged.transactions[i] = tx
                    report.updated += 1
                    report.conflicts += 1
                } else {
                    report.unchanged += 1
                }
            } else {
                merged.transactions.append(tx)
                indexByID[tx.id] = merged.transactions.count - 1
                report.added += 1
            }
        }

        let localAccountIDs = Set(merged.accounts.map(\.id))
        for a in incoming.accounts where !localAccountIDs.contains(a.id) {
            merged.accounts.append(a); report.incomingOnlyAccounts += 1
        }
        let localCategoryIDs = Set(merged.categories.map(\.id))
        for c in incoming.categories where !localCategoryIDs.contains(c.id) {
            merged.categories.append(c); report.incomingOnlyCategories += 1
        }
        let localGoalIDs = Set(merged.goals.map(\.id))
        for g in incoming.goals where !localGoalIDs.contains(g.id) {
            merged.goals.append(g); report.incomingOnlyGoals += 1
        }
        let localRecurringIDs = Set(merged.recurring.map(\.id))
        for r in incoming.recurring where !localRecurringIDs.contains(r.id) {
            merged.recurring.append(r); report.incomingOnlyRecurring += 1
        }
        merged.transactions.sort { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
        return (merged, report)
    }

    /// 解析对方传来的 JSON 备份（明文，或已解密的明文 Data）
    /// 合并/同步场景允许最小账本（账户、分类为空），因此这里直接按 LedgerData 解码，不走导入页的非空校验。
    static func decodeIncoming(_ raw: Data) throws -> LedgerData {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? decoder.decode(LedgerData.self, from: raw),
              data.schemaVersion <= BackupCodec.currentVersion else {
            throw LedgerMergeError.invalidPayload
        }
        return data
    }

    /// 判断两份账本是否完全一样（快速短路）
    static func isIdentical(_ a: LedgerData, _ b: LedgerData) -> Bool {
        a.transactions.count == b.transactions.count && Set(a.transactions.map(\.id)) == Set(b.transactions.map(\.id)) && a.transactions == b.transactions
    }
}