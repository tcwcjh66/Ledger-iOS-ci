import Foundation

// MARK: - v3.8 安全备份 2.0：带校验和的完整归档（账本 + 投资 + 家庭 + 借还款 + 分期 + 汇率历史 + 债务元数据）
// 兼容旧版 LedgerData JSON 与旧版加密 .lgb；全程本机编解码，不依赖网络。

enum BackupV3Error: LocalizedError, Equatable {
    case emptyData
    case corrupted
    case checksumMismatch
    case unsupportedArchive(Int)
    case unsupportedSchema(Int)

    var errorDescription: String? {
        switch self {
        case .emptyData: return "备份内容为空"
        case .corrupted: return "备份文件已损坏或格式无法识别"
        case .checksumMismatch: return "备份校验失败：内容可能被截断或修改，已拒绝恢复"
        case .unsupportedArchive(let v): return "备份归档版本（v\(v)）高于当前 App 支持的版本"
        case .unsupportedSchema(let v): return "备份数据版本（v\(v)）高于当前 App 支持的版本"
        }
    }
}

/// 完整备份归档：checksum = FNV-1a 64（对 bundle 的规范化 JSON 字节计算）
struct BackupArchive: Codable, Sendable {
    static let currentFormat = 1
    var formatVersion: Int = BackupArchive.currentFormat
    var createdAt: Date
    var appVersion: String
    var deviceName: String
    var checksum: String
    var bundle: SyncBundle
}

enum BackupArchiveCodec {

    /// FNV-1a 64-bit，纯 Swift 跨平台稳定
    static func checksum(of raw: Data) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in raw {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        let hex = String(hash, radix: 16)
        return String(repeating: "0", count: max(0, 16 - hex.count)) + hex
    }

    static func checksum(of bundle: SyncBundle) -> String {
        guard let raw = try? SyncBundleCodec.encode(bundle) else { return "" }
        return checksum(of: raw)
    }

    static func makeArchive(bundle: SyncBundle, deviceName: String = "iPhone", appVersion: String = "3.8.0", now: Date = Date()) -> BackupArchive {
        BackupArchive(createdAt: now, appVersion: appVersion, deviceName: deviceName,
                      checksum: checksum(of: bundle), bundle: bundle)
    }

    static func encodeArchive(_ archive: BackupArchive) throws -> Data {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try enc.encode(archive)
    }

    static func encode(_ bundle: SyncBundle, deviceName: String = "iPhone", appVersion: String = "3.8.0", now: Date = Date()) throws -> Data {
        let archive = makeArchive(bundle: bundle, deviceName: deviceName, appVersion: appVersion, now: now)
        return try encodeArchive(archive)
    }

    /// 解码并校验归档；校验失败抛 checksumMismatch
    static func decodeArchive(_ raw: Data) throws -> BackupArchive {
        guard !raw.isEmpty else { throw BackupV3Error.emptyData }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        guard let archive = try? dec.decode(BackupArchive.self, from: raw) else { throw BackupV3Error.corrupted }
        guard archive.formatVersion <= BackupArchive.currentFormat else { throw BackupV3Error.unsupportedArchive(archive.formatVersion) }
        guard archive.bundle.schemaVersion <= SyncBundle.currentSchemaVersion else { throw BackupV3Error.unsupportedSchema(archive.bundle.schemaVersion) }
        let actual = checksum(of: archive.bundle)
        guard !archive.checksum.isEmpty, actual == archive.checksum else { throw BackupV3Error.checksumMismatch }
        return archive
    }

    /// 统一解码：归档 → SyncBundle → 旧版 LedgerData；encrypted 输入必须先经 BackupCrypto 解密
    static func decodeAny(_ raw: Data) throws -> (archive: BackupArchive?, bundle: SyncBundle) {
        guard !raw.isEmpty else { throw BackupV3Error.emptyData }
        do {
            let archive = try decodeArchive(raw)
            return (archive, SyncV3Engine.upgraded(archive.bundle))
        } catch let error as BackupV3Error {
            // 归档本身可解析但校验/版本不合格时必须原样上抛，避免被当成普通损坏而降级成 corrupted
            switch error {
            case .checksumMismatch, .unsupportedArchive, .unsupportedSchema, .emptyData:
                throw error
            case .corrupted:
                break
            }
        } catch {
            // 非归档格式，继续尝试 SyncBundle / 旧版 LedgerData
        }
        if let bundle = try? SyncBundleCodec.decode(raw) {
            guard bundle.schemaVersion <= SyncBundle.currentSchemaVersion else { throw BackupV3Error.unsupportedSchema(bundle.schemaVersion) }
            return (nil, SyncV3Engine.upgraded(bundle))
        }
        throw BackupV3Error.corrupted
    }

    /// 编码完整归档：有口令用 AES-256-GCM 加密（.lgb），无口令输出明文 JSON
    static func encodeAdaptive(_ bundle: SyncBundle, password: String?, deviceName: String = "iPhone", appVersion: String = "3.8.0", now: Date = Date()) throws -> Data {
        let plain = try encode(bundle, deviceName: deviceName, appVersion: appVersion, now: now)
        if let password, !password.isEmpty {
            return try BackupCrypto.encrypt(plain, password: password)
        }
        return plain
    }

    /// 口令存在时自动解密，再走统一解码 + 校验
    static func decodeAdaptive(_ raw: Data, password: String? = nil) throws -> (archive: BackupArchive?, bundle: SyncBundle) {
        var plain = raw
        if BackupCrypto.isEncrypted(raw) {
            guard let password else { throw BackupCryptoError.emptyPassword }
            plain = try BackupCrypto.decrypt(raw, password: password)
        }
        return try decodeAny(plain)
    }
}

// MARK: - 备份体检

enum BackupKind: String, Sendable {
    case encrypted, archive, syncBundle, legacyLedger, unknown

    var title: String {
        switch self {
        case .encrypted: return "加密备份（.lgb）"
        case .archive: return "完整归档（含校验和）"
        case .syncBundle: return "同步信封（无校验和）"
        case .legacyLedger: return "旧版账本备份"
        case .unknown: return "无法识别"
        }
    }
}

struct BackupInspection: Equatable, Sendable {
    var kind: BackupKind = .unknown
    var schemaVersion: Int = 0
    var transactionCount: Int = 0
    var accountCount: Int = 0
    var investmentCount: Int = 0
    var debtCount: Int = 0
    var installmentCount: Int = 0
    var familyMemberCount: Int = 0
    var fxSnapshotCount: Int = 0
    var createdAt: Date? = nil
    var appVersion: String = ""
    var deviceName: String = ""
    var checksumOK: Bool? = nil
    var issueCount: Int = 0
    var issues: [String] = []

    var summary: String {
        guard kind != .unknown else { return "无法识别这份备份" }
        return "\(kind.title) · \(transactionCount) 笔流水 · \(accountCount) 个账户 · 投资 \(investmentCount) · 债务 \(debtCount) · 分期 \(installmentCount)"
    }
}

enum BackupInspector {

    /// 体检任意备份字节；加密且未给口令时只报告 encrypted + 大小信息
    static func inspect(_ raw: Data, password: String? = nil) -> BackupInspection {
        guard !raw.isEmpty else { return BackupInspection(kind: .unknown, issues: ["备份内容为空"]) }
        var info = BackupInspection()
        var plain = raw
        let wasEncrypted = BackupCrypto.isEncrypted(raw)
        if wasEncrypted {
            info.kind = .encrypted
            guard let password, !password.isEmpty else {
                info.issues = ["需要输入口令后才能体检 / 恢复"]
                info.issueCount = 1
                return info
            }
            guard let decrypted = try? BackupCrypto.decrypt(raw, password: password) else {
                info.issues = ["口令不对或文件损坏"]
                info.issueCount = 1
                return info
            }
            plain = decrypted
        }

        if let archive = try? BackupArchiveCodec.decodeArchive(plain) {
            info.kind = wasEncrypted ? .encrypted : .archive
            info.createdAt = archive.createdAt
            info.appVersion = archive.appVersion
            info.deviceName = archive.deviceName
            info.checksumOK = true
            return fill(&info, bundle: archive.bundle)
        }
        // 看起来像归档但校验失败：明确报 checksum，而不是“无法识别”
        if let loose = try? JSONDecoder().decode([String: AnyDecodableValue].self, from: plain), loose["checksum"] != nil {
            info.checksumOK = false
            info.issues.append("校验和不匹配：内容可能被截断或修改")
            info.issueCount = 1
        }
        // 先识别旧版裸 LedgerData（SyncBundleCodec.decode 会把旧备份包成 bundle，放在后面会误判成 syncBundle）
        let isWrappedBundle = (try? JSONSerialization.jsonObject(with: plain)) as? [String: Any]
        if isWrappedBundle?["ledger"] == nil, let data = try? BackupCodec.decodeJSON(plain), !data.categories.isEmpty {
            info.kind = wasEncrypted ? .encrypted : .legacyLedger
            info.schemaVersion = data.schemaVersion
            info.transactionCount = data.transactions.count
            info.accountCount = data.accounts.count
            let audit = DataMigrationV3.audit(data, debts: [], installments: [], fxHistory: [])
            info.issues = audit.issues
            info.issueCount = audit.issues.count
            return info
        }
        if let bundle = try? SyncBundleCodec.decode(plain), bundle.ledger.categories.isEmpty == false {
            if info.kind == .unknown { info.kind = wasEncrypted ? .encrypted : .syncBundle }
            info.schemaVersion = bundle.schemaVersion
            info.checksumOK = info.checksumOK ?? false
            return fill(&info, bundle: bundle)
        }
        if info.kind == .unknown, info.issues.isEmpty { info.issues.append("格式无法识别") }
        info.issueCount = max(info.issueCount, info.issues.count)
        return info
    }

    private static func fill(_ info: inout BackupInspection, bundle: SyncBundle) -> BackupInspection {
        info.schemaVersion = bundle.schemaVersion
        info.transactionCount = bundle.ledger.transactions.count
        info.accountCount = bundle.ledger.accounts.count
        info.investmentCount = bundle.investments.count
        info.debtCount = bundle.debts.count
        info.installmentCount = bundle.installments.count
        info.familyMemberCount = bundle.family.members.count
        info.fxSnapshotCount = bundle.fxHistory.count
        let audit = DataMigrationV3.audit(bundle.ledger, debts: bundle.debts, installments: bundle.installments, fxHistory: bundle.fxHistory)
        info.issues = audit.issues
        info.issueCount = audit.issues.count
        return info
    }
}

/// 极简任意 JSON 值解码，只用于判断归档字段是否存在
struct AnyDecodableValue: Decodable {
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if (try? c.decode(String.self)) != nil { return }
        if (try? c.decode(Double.self)) != nil { return }
        if (try? c.decode(Bool.self)) != nil { return }
        if (try? c.decode([String: AnyDecodableValue].self)) != nil { return }
        if (try? c.decode([AnyDecodableValue].self)) != nil { return }
    }
}

// MARK: - 数据迁移与恢复演练（v3.8）

struct DataAudit: Equatable, Sendable {
    var issues: [String] = []
    var transactionCount: Int = 0
    var invalidTransactionCount: Int = 0
    var missingCategoryCount: Int = 0
    var missingAccountCount: Int = 0
    var duplicateTransactionIDs: Int = 0
    var isHealthy: Bool { issues.isEmpty }
    var score: Int { max(0, 100 - issues.count * 10) }
}

enum DataMigrationV3 {

    /// 体检当前账本（不修改数据）：找不到的分类 / 账户、非正金额、非法日期、重复 id、超额还款、超额分期
    static func audit(_ data: LedgerData, debts: [Debt], installments: [InstallmentPlan], fxHistory: [FXRateSnapshot]) -> DataAudit {
        var out = DataAudit()
        out.transactionCount = data.transactions.count
        let catIDs = Set(data.categories.map(\.id))
        let accIDs = Set(data.accounts.map(\.id))
        var seen = Set<String>()
        for tx in data.transactions {
            if seen.contains(tx.id) { out.duplicateTransactionIDs += 1; out.issues.append("流水 id 重复：\(tx.id)") }
            seen.insert(tx.id)
            var bad = false
            if !(tx.amount.isFinite && tx.amount > 0) { bad = true; out.issues.append("流水金额非法：\(tx.id)") }
            if !DateKey.isValidKey(tx.date) { bad = true; out.issues.append("流水日期非法：\(tx.id)") }
            if bad { out.invalidTransactionCount += 1 }
            if let c = tx.categoryId, !c.isEmpty, !catIDs.contains(c) {
                out.missingCategoryCount += 1
                out.issues.append("分类不存在：\(tx.id) → \(c)")
            }
            if !accIDs.contains(tx.accountId) {
                out.missingAccountCount += 1
                out.issues.append("账户不存在：\(tx.id) → \(tx.accountId)")
            }
            if let to = tx.toAccountId, !accIDs.contains(to) {
                out.missingAccountCount += 1
                out.issues.append("转入账户不存在：\(tx.id) → \(to)")
            }
        }
        for d in debts where d.paid > d.amount + 0.01 {
            out.issues.append("借还款已还超过本金：\(d.counterparty)")
        }
        for p in installments where p.paidMonths > p.months || p.months <= 0 {
            out.issues.append("分期期数异常：\(p.name)")
        }
        for s in fxHistory where !(s.rate.isFinite && s.rate > 0) || !DateKey.isValidKey(s.dateKey) {
            out.issues.append("汇率快照异常：\(s.code) \(s.dateKey)")
        }
        return out
    }

    /// 修复可自动修复的问题：去重流水 id（保留先出现的一条）、非法金额 / 日期丢弃、未知分类回退「其他」、未知账户回退首个可用账户
    static func repair(_ data: LedgerData) -> (data: LedgerData, removed: Int, repaired: Int) {
        var out = data
        var seen = Set<String>()
        var kept: [Tx] = []
        var removed = 0, repaired = 0
        let catIDs = Set(data.categories.map(\.id))
        let fallbackCat = data.categories.first(where: { $0.id == "other" })?.id ?? data.categories.first?.id
        let fallbackAcc = (data.accounts.first(where: { $0.id == "wx" }) ?? data.accounts.first)?.id
        for var tx in data.transactions {
            guard tx.amount.isFinite, tx.amount > 0, DateKey.isValidKey(tx.date) else { removed += 1; continue }
            if seen.contains(tx.id) { removed += 1; continue }
            seen.insert(tx.id)
            if let c = tx.categoryId, !c.isEmpty, !catIDs.contains(c), let fb = fallbackCat {
                tx.categoryId = fb; repaired += 1
            }
            if !data.accounts.contains(where: { $0.id == tx.accountId }), let fb = fallbackAcc {
                tx.accountId = fb; repaired += 1
            }
            if let to = tx.toAccountId, !data.accounts.contains(where: { $0.id == to }) {
                if tx.type == .transfer { removed += 1; continue }
                tx.toAccountId = nil; repaired += 1
            }
            kept.append(tx)
        }
        out.transactions = kept
        return (out, removed, repaired)
    }

    /// 旧版本升级演练：模拟一个 schema 1 的最小信封（无 v3.6/v3.7/v3.8 字段）经过解码 → 升级后的结果
    static func legacyBundleJSON(ledger: LedgerData, exportedAt: Date = Date(timeIntervalSince1970: 1_700_000_000)) -> Data {
        let payload: [String: Any] = ["schemaVersion": 1, "exportedAt": ISO8601DateFormatter().string(from: exportedAt), "ledger": (try? JSONSerialization.jsonObject(with: BackupCodec.encodeJSON(ledger))) ?? [:]]
        return (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
    }

    /// 把一个最小 LedgerData 做成用于迁移测试的样例（不依赖任何 UI）
    static func makeLedgerForMigrationTest(now: Date = Date()) -> LedgerData {
        var d = Defaults.emptyState(now: now)
        d.transactions = []
        return d
    }
}

extension BackupCodec {
    /// v3.8 CSV 2.0：补充原币金额 / 币种 / 目标 / 周期 / 创建时间列，便于 Excel / Numbers 做透视
    static func encodeCSV2(_ data: LedgerData) -> String {
        var rows: [String] = ["日期,类型,分类,账户,金额,原币金额,币种,备注,目标,周期,创建时间"]
        let iso = ISO8601DateFormatter()
        let ordered = data.transactions.sorted { ($0.date, $0.createdAt) > ($1.date, $1.createdAt) }
        for t in ordered {
            let fields: [String] = [
                t.date,
                t.type.title,
                t.type == .transfer ? "转账" : data.categoryName(t.categoryId),
                t.type == .transfer ? "\(data.accountName(t.accountId)) → \(data.accountName(t.toAccountId))" : data.accountName(t.accountId),
                String(format: "%.2f", t.amount),
                t.originalAmount.map { String(format: "%.2f", $0) } ?? "",
                t.currency ?? "",
                t.note,
                t.goalId ?? "",
                t.recurringId ?? "",
                iso.string(from: t.createdAt)
            ]
            rows.append(fields.map(escapeV2).joined(separator: ","))
        }
        return "\u{FEFF}" + rows.joined(separator: "\r\n") + "\r\n"
    }

    static func escapeV2(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") || field.contains("\r") {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }
}
