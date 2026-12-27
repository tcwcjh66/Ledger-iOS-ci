import Foundation

// MARK: - v3.8 同步 Schema 3.0：借还款、分期、汇率覆盖、汇率历史、债务规划元数据的合并（纯 Foundation，确定性可测）

enum SyncV3Engine {

    /// 借还款按 id 并集：同一笔取「已还更多」的一方；已还相同优先取较新的记录；到期日有值优先保留
    static func mergeDebts(local: [Debt], incoming: [Debt]) -> [Debt] {
        var out = local
        var indexByID: [String: Int] = [:]
        for (i, d) in out.enumerated() { indexByID[d.id] = i }
        for remote in incoming {
            if let i = indexByID[remote.id] {
                var merged = out[i]
                if remote.paid > merged.paid + 0.000_001 {
                    merged = remote
                } else if abs(remote.paid - merged.paid) <= 0.000_001 {
                    if merged.dueDateKey == nil, remote.dueDateKey != nil { merged.dueDateKey = remote.dueDateKey }
                    if remote.createdAt > merged.createdAt {
                        var keepDue = merged.dueDateKey
                        merged = remote
                        if keepDue == nil { keepDue = remote.dueDateKey }
                        merged.dueDateKey = keepDue
                    }
                }
                out[i] = merged
            } else {
                out.append(remote)
                indexByID[remote.id] = out.count - 1
            }
        }
        return out.sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
    }

    /// 分期按 id 并集：已还期数取较大值（还款只增不减）；一方没有时取另一方
    static func mergeInstallments(local: [InstallmentPlan], incoming: [InstallmentPlan]) -> [InstallmentPlan] {
        var out = local
        var indexByID: [String: Int] = [:]
        for (i, p) in out.enumerated() { indexByID[p.id] = i }
        for remote in incoming {
            if let i = indexByID[remote.id] {
                var merged = out[i]
                if remote.paidMonths > merged.paidMonths { merged.paidMonths = remote.paidMonths }
                out[i] = merged
            } else {
                out.append(remote)
                indexByID[remote.id] = out.count - 1
            }
        }
        return out.sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
    }

    /// 汇率覆盖：以远端手动设置为准（同一币种冲突时取远端；本地独有保留）
    static func mergeFXOverrides(local: [String: Double], incoming: [String: Double]) -> [String: Double] {
        var out = local
        for (k, v) in incoming where v.isFinite && v > 0 {
            out[k.uppercased()] = v
        }
        return out
    }

    /// 汇率历史：同 code + dateKey 以远端较新快照为准，合并后保留最近 180 条
    static func mergeFXHistory(local: [FXRateSnapshot], incoming: [FXRateSnapshot]) -> [FXRateSnapshot] {
        var out = local
        for snap in incoming.sorted(by: { ($0.code, $0.dateKey) < ($1.code, $1.dateKey) }) {
            out = FXHistoryEngine.record(code: snap.code, rate: snap.rate, dateKey: snap.dateKey, into: out, limit: 180)
        }
        return out
    }

    /// 债务规划元数据：远端非默认值覆盖本地同 id，本地独有保留
    static func mergeDebtMeta(local: [String: DebtMeta], incoming: [String: DebtMeta]) -> [String: DebtMeta] {
        var out = local
        for (id, meta) in incoming {
            if let mine = out[id] {
                var merged = mine
                if meta.aprPercent > 0 { merged.aprPercent = meta.aprPercent }
                if let m = meta.minimumPayment, m > 0 { merged.minimumPayment = m }
                out[id] = merged
            } else {
                out[id] = meta
            }
        }
        return out
    }

    /// 兼容旧 schema：把 schema < 3 的信封升级为 schema 3（只改版本号，缺失字段已在解码时补默认值）
    static func upgraded(_ bundle: SyncBundle) -> SyncBundle {
        var out = bundle
        if out.schemaVersion < SyncBundle.currentSchemaVersion { out.schemaVersion = SyncBundle.currentSchemaVersion }
        return out
    }
}
