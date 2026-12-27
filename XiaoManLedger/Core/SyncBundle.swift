import Foundation

// MARK: - v3.5 云同步 / 家庭共享账本的数据信封（纯 Foundation）
//
// 一份 SyncBundle = 主账本 + 投资持仓。
// CloudKit 私有库、家庭共享码、文件同步都共用这一份格式；旧版裸 LedgerData 备份也可以被 decode 成 SyncBundle。

struct SyncBundle: Codable, Sendable {
    /// v3.8：schema 3 把借还款、分期、汇率覆盖、汇率历史、债务规划元数据一并纳入信封
    static let currentSchemaVersion = 3
    var schemaVersion: Int = SyncBundle.currentSchemaVersion
    var exportedAt: Date
    var deviceName: String
    var ledger: LedgerData
    var investments: [InvestmentHolding]
    /// v3.6 新增：投资交易流水与家庭账本 2.0（旧版 v3.5 信封缺失时自动用空值补齐）
    var investmentTrades: [InvestmentTrade] = []
    var family: FamilyLedgerState = FamilyLedgerState()
    /// v3.8 新增（旧 schema 1 / 2 缺失时用空值补齐）
    var debts: [Debt] = []
    var installments: [InstallmentPlan] = []
    var fxOverrides: [String: Double] = [:]
    var fxHistory: [FXRateSnapshot] = []
    var debtMeta: [String: DebtMeta] = [:]

    init(schemaVersion: Int = SyncBundle.currentSchemaVersion, exportedAt: Date = Date(), deviceName: String = "",
         ledger: LedgerData, investments: [InvestmentHolding] = [],
         investmentTrades: [InvestmentTrade] = [], family: FamilyLedgerState = FamilyLedgerState(),
         debts: [Debt] = [], installments: [InstallmentPlan] = [], fxOverrides: [String: Double] = [:],
         fxHistory: [FXRateSnapshot] = [], debtMeta: [String: DebtMeta] = [:]) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.deviceName = deviceName
        self.ledger = ledger
        self.investments = investments
        self.investmentTrades = investmentTrades
        self.family = family
        self.debts = debts
        self.installments = installments
        self.fxOverrides = fxOverrides
        self.fxHistory = fxHistory
        self.debtMeta = debtMeta
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, exportedAt, deviceName, ledger, investments, investmentTrades, family
        case debts, installments, fxOverrides, fxHistory, debtMeta
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        exportedAt = try c.decodeIfPresent(Date.self, forKey: .exportedAt) ?? Date()
        deviceName = try c.decodeIfPresent(String.self, forKey: .deviceName) ?? ""
        ledger = try c.decode(LedgerData.self, forKey: .ledger)
        investments = try c.decodeIfPresent([InvestmentHolding].self, forKey: .investments) ?? []
        investmentTrades = try c.decodeIfPresent([InvestmentTrade].self, forKey: .investmentTrades) ?? []
        family = try c.decodeIfPresent(FamilyLedgerState.self, forKey: .family) ?? FamilyLedgerState()
        debts = try c.decodeIfPresent([Debt].self, forKey: .debts) ?? []
        installments = try c.decodeIfPresent([InstallmentPlan].self, forKey: .installments) ?? []
        fxOverrides = try c.decodeIfPresent([String: Double].self, forKey: .fxOverrides) ?? [:]
        fxHistory = try c.decodeIfPresent([FXRateSnapshot].self, forKey: .fxHistory) ?? []
        debtMeta = try c.decodeIfPresent([String: DebtMeta].self, forKey: .debtMeta) ?? [:]
    }
}

struct SyncMergeResult: Sendable {
    var ledger: LedgerData
    var investments: [InvestmentHolding]
    var investmentTrades: [InvestmentTrade] = []
    var family: FamilyLedgerState = FamilyLedgerState()
    var debts: [Debt] = []
    var installments: [InstallmentPlan] = []
    var fxOverrides: [String: Double] = [:]
    var fxHistory: [FXRateSnapshot] = []
    var debtMeta: [String: DebtMeta] = [:]
    var report: MergeReport
}

enum SyncBundleCodec {

    static func encode(_ bundle: SyncBundle) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(bundle)
    }

    /// 先尝试 SyncBundle；失败则按旧版裸 LedgerData 备份解析（投资为空）
    static func decode(_ raw: Data) throws -> SyncBundle {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let bundle = try? decoder.decode(SyncBundle.self, from: raw) {
            return bundle
        }
        let ledger = try LedgerMergeEngine.decodeIncoming(raw)
        return SyncBundle(exportedAt: Date(), deviceName: "旧版备份", ledger: ledger, investments: [], investmentTrades: [], family: FamilyLedgerState())
    }
}

enum SyncEngine {

    /// 合并远端信封到本地：账本走 LedgerMergeEngine（流水 id 去重 / 冲突取新），投资按持仓 id + updatedAt 合并，
    /// v3.6 同时合并投资交易流水（createdAt 较新优先）与家庭账本成员 / AA 结算（settled 优先 true）
    static func merge(localLedger: LedgerData, localInvestments: [InvestmentHolding],
                      localTrades: [InvestmentTrade] = [], localFamily: FamilyLedgerState = FamilyLedgerState(),
                      localDebts: [Debt] = [], localInstallments: [InstallmentPlan] = [],
                      localFXOverrides: [String: Double] = [:], localFXHistory: [FXRateSnapshot] = [],
                      localDebtMeta: [String: DebtMeta] = [:],
                      remote: SyncBundle) -> SyncMergeResult {
        let (mergedLedger, ledgerReport) = LedgerMergeEngine.merge(local: localLedger, incoming: remote.ledger)
        var report = ledgerReport

        let mergedInvestments = InvestmentEngine.merge(local: localInvestments, incoming: remote.investments)
        var localByID: [String: InvestmentHolding] = [:]
        for h in localInvestments { localByID[h.id] = h }
        var added = 0
        var updated = 0
        for h in remote.investments {
            if let old = localByID[h.id] {
                if old != h && h.updatedAt > old.updatedAt { updated += 1 }
            } else {
                added += 1
            }
        }
        report.investmentAdded = added
        report.investmentUpdated = updated

        let mergedTrades = PortfolioEngine.merge(local: localTrades, incoming: remote.investmentTrades)
        var localTradeByID: [String: InvestmentTrade] = [:]
        for t in localTrades { localTradeByID[t.id] = t }
        var tAdded = 0, tUpdated = 0
        for t in remote.investmentTrades {
            if let old = localTradeByID[t.id] {
                if old != t && t.createdAt > old.createdAt { tUpdated += 1 }
            } else { tAdded += 1 }
        }
        report.tradeAdded = tAdded
        report.tradeUpdated = tUpdated
        let mergedFamily = FamilyEngine.merge(local: localFamily, incoming: remote.family)
        let mergedDebts = SyncV3Engine.mergeDebts(local: localDebts, incoming: remote.debts)
        let mergedInstallments = SyncV3Engine.mergeInstallments(local: localInstallments, incoming: remote.installments)
        let mergedFXOverrides = SyncV3Engine.mergeFXOverrides(local: localFXOverrides, incoming: remote.fxOverrides)
        let mergedFXHistory = SyncV3Engine.mergeFXHistory(local: localFXHistory, incoming: remote.fxHistory)
        let mergedDebtMeta = SyncV3Engine.mergeDebtMeta(local: localDebtMeta, incoming: remote.debtMeta)
        report.debtAdded = mergedDebts.count - localDebts.count
        report.installmentAdded = mergedInstallments.count - localInstallments.count
        return SyncMergeResult(ledger: mergedLedger, investments: mergedInvestments,
                               investmentTrades: mergedTrades, family: mergedFamily,
                               debts: mergedDebts, installments: mergedInstallments,
                               fxOverrides: mergedFXOverrides, fxHistory: mergedFXHistory,
                               debtMeta: mergedDebtMeta, report: report)
    }
}

// MARK: - 家庭共享码（6 位、去掉 0/O/1/I 等易混字符）

enum FamilyLedgerError: LocalizedError {
    case invalidCode
    case invalidPayload

    var errorDescription: String? {
        switch self {
        case .invalidCode: return "共享码格式不对：需要 6 位大写字母或数字（不含 0 O 1 I）"
        case .invalidPayload: return "共享账本内容无法识别，可能来自不兼容的版本"
        }
    }
}

enum FamilyLedgerCode {
    static let alphabet: [Character] = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
    static let length = 6

    static func generate() -> String {
        var rng = SystemRandomNumberGenerator()
        var out = ""
        for _ in 0..<length {
            let idx = Int.random(in: 0..<alphabet.count, using: &rng)
            out.append(alphabet[idx])
        }
        return out
    }

    /// 把用户输入的共享码标准化；不合法返回 nil
    static func normalize(_ raw: String) -> String? {
        let upper = raw.uppercased()
        let filtered = String(upper.filter { alphabet.contains($0) })
        guard filtered.count == length else { return nil }
        return filtered
    }

    /// 用作 BackupCrypto 的派生口令（域分离，避免和用户备份口令混用）
    static func password(for code: String) -> String {
        "ledger-family-v1-" + (normalize(code) ?? code.uppercased())
    }

    /// CloudKit 公共库里的记录名：对共享码做稳定哈希，记录名本身不暴露 6 位码
    static func recordName(for code: String) -> String {
        let normalized = normalize(code) ?? code.uppercased()
        // FNV-1a 64-bit（纯 Swift，Linux / iOS 结果一致；记录名只是索引，内容仍由共享码派生密钥 AES-256-GCM 加密）
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in ("ledger-family-record-v1-" + normalized).utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        let hex = String(hash, radix: 16)
        let padded = String(repeating: "0", count: max(0, 16 - hex.count)) + hex
        return "family-" + padded
    }
}

enum FamilyLedgerCodec {

    /// SyncBundle → JSON → AES-256-GCM 密文；共享码本身不出现在云端明文中（只作口令）
    static func encrypt(_ bundle: SyncBundle, code: String) throws -> Data {
        guard let normalized = FamilyLedgerCode.normalize(code) else { throw FamilyLedgerError.invalidCode }
        let plain = try SyncBundleCodec.encode(bundle)
        return try BackupCrypto.encrypt(plain, password: FamilyLedgerCode.password(for: normalized))
    }

    static func decrypt(_ raw: Data, code: String) throws -> SyncBundle {
        guard let normalized = FamilyLedgerCode.normalize(code) else { throw FamilyLedgerError.invalidCode }
        let plain = try BackupCrypto.decrypt(raw, password: FamilyLedgerCode.password(for: normalized))
        do {
            return try SyncBundleCodec.decode(plain)
        } catch {
            throw FamilyLedgerError.invalidPayload
        }
    }
}