import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

// MARK: - 数据安全 3.0：账本体检 / 自动修复 / AES-GCM 校验封装 / 本机加密保险箱

struct VaultMetadata: Codable, Equatable, Sendable {
    var createdAt: Date
    var label: String
    var checksum: String
    var payloadSize: Int
    var version: Int = 1
}

enum VaultCipher {
    /// 外层文件头：Ledger Vault v2（内含 LGB1 AES-256-GCM 密文）
    static let magic = Data("LGV2".utf8)

    static func checksum(_ data: Data) -> String {
        #if canImport(CryptoKit)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        #else
        var hash: UInt64 = 14695981039346656037
        for b in data { hash ^= UInt64(b); hash = hash &* 1099511628211 }
        return String(format: "%016llx", hash)
        #endif
    }

    static func seal(_ plain: Data, password: String, label: String = "Ledger 安全保险箱", now: Date = Date()) throws -> Data {
        let meta = VaultMetadata(createdAt: now, label: label, checksum: checksum(plain), payloadSize: plain.count)
        let metaData = try JSONEncoder().encode(meta)
        var out = magic
        var len = UInt32(metaData.count).bigEndian
        out.append(Data(bytes: &len, count: 4))
        out.append(metaData)
        out.append(try BackupCrypto.encrypt(plain, password: password))
        return out
    }

    static func metadata(of sealed: Data) -> VaultMetadata? {
        guard sealed.count > 8, sealed.prefix(magic.count) == magic else { return nil }
        let lenData = sealed.subdata(in: magic.count..<(magic.count + 4))
        let len = Int(UInt32(bigEndian: lenData.withUnsafeBytes { $0.load(as: UInt32.self) }))
        let start = magic.count + 4
        guard len > 0, sealed.count >= start + len else { return nil }
        let metaData = sealed.subdata(in: start..<(start + len))
        return try? JSONDecoder().decode(VaultMetadata.self, from: metaData)
    }

    static func open(_ sealed: Data, password: String) throws -> (plain: Data, metadata: VaultMetadata) {
        guard let meta = metadata(of: sealed) else { throw BackupCryptoError.corrupted }
        let lenData = sealed.subdata(in: magic.count..<(magic.count + 4))
        let len = Int(UInt32(bigEndian: lenData.withUnsafeBytes { $0.load(as: UInt32.self) }))
        let payloadStart = magic.count + 4 + len
        guard sealed.count > payloadStart else { throw BackupCryptoError.corrupted }
        let inner = sealed.subdata(in: payloadStart..<sealed.count)
        let plain = try BackupCrypto.decrypt(inner, password: password)
        guard checksum(plain) == meta.checksum else { throw BackupCryptoError.corrupted }
        return (plain, meta)
    }

    static func isSealed(_ raw: Data) -> Bool { raw.count > 16 && raw.starts(with: magic) }
}

enum DeviceVaultKey {
    private static let service = "com.xiaoman.ledger.vault"
    private static let account = "device-vault-key"

    static func loadOrCreate() -> String? {
        if let existing = KeychainBox.getString(service: service, account: account), !existing.isEmpty { return existing }
        var bytes = [UInt8](repeating: 0, count: 32)
        for i in 0..<bytes.count { bytes[i] = UInt8.random(in: 0...255) }
        let key = Data(bytes).base64EncodedString()
        guard KeychainBox.setString(key, service: service, account: account) else { return nil }
        return key
    }

    static func seal(_ plain: Data, label: String = "本机加密保险箱") throws -> Data {
        guard let key = loadOrCreate() else { throw BackupCryptoError.unavailable }
        return try VaultCipher.seal(plain, password: key, label: label)
    }

    static func open(_ sealed: Data) throws -> Data {
        guard let key = loadOrCreate() else { throw BackupCryptoError.unavailable }
        return try VaultCipher.open(sealed, password: key).plain
    }
}

// MARK: - 账本体检
struct DataAuditIssue: Identifiable, Equatable, Sendable {
    enum Kind: String, Sendable {
        case duplicateID, invalidAmount, orphanAccount, orphanCategory
        case invalidDate, futureDate, orphanGoal, orphanRecurring, oversized, emptyNote
    }
    enum Severity: String, Sendable { case critical, warning, info }

    var id: String { "\(kind.rawValue)" }
    var kind: Kind
    var severity: Severity
    var title: String
    var detail: String
    var count: Int
    var autoFixable: Bool
}

struct DataAuditReport: Equatable, Sendable {
    var issues: [DataAuditIssue]
    var score: Int
    var txCount: Int
    var generatedAt: Date

    var fixableCount: Int { issues.filter { $0.autoFixable }.reduce(0) { $0 + $1.count } }
    var isHealthy: Bool { issues.filter { $0.severity == .critical || $0.severity == .warning }.isEmpty }
    var summary: String {
        if issues.isEmpty { return "账本非常健康：没有发现重复 ID、悬空账户、非法金额或坏日期。" }
        let critical = issues.filter { $0.severity == .critical }.count
        let warning = issues.filter { $0.severity == .warning }.count
        return "发现 \(issues.count) 类问题（严重 \(critical) · 提醒 \(warning)），共 \(fixableCount) 处可一键修复。"
    }
}

enum DataSafetyGuard {
    static func audit(_ data: LedgerData, now: Date = Date()) -> DataAuditReport {
        var issues: [DataAuditIssue] = []
        let accountIds = Set(data.accounts.map { $0.id })
        let categoryIds = Set(data.categories.map { $0.id })
        let goalIds = Set(data.goals.map { $0.id })
        let recurringIds = Set(data.recurring.map { $0.id })
        let today = DateKey.todayKey(now: now)
        let tomorrow = DateKey.key(from: DateKey.addDays(1, to: now))

        // 重复 ID
        var seen = Set<String>()
        var dup = 0
        for tx in data.transactions where !seen.insert(tx.id).inserted { dup += 1 }
        if dup > 0 {
            issues.append(DataAuditIssue(kind: .duplicateID, severity: .critical, title: "重复的流水 ID", detail: "有 \(dup) 笔流水与其他流水共用同一个 ID，统计可能重复计算。", count: dup, autoFixable: true))
        }
        // 非法金额
        var badAmount = 0
        var huge = 0
        for tx in data.transactions {
            if !tx.amount.isFinite || tx.amount <= 0 { badAmount += 1 }
            else if tx.amount > 100_000_000 { huge += 1 }
        }
        if badAmount > 0 {
            issues.append(DataAuditIssue(kind: .invalidAmount, severity: .critical, title: "非法金额", detail: "有 \(badAmount) 笔流水金额为 0、负数或非数字，会污染统计和净资产。", count: badAmount, autoFixable: true))
        }
        if huge > 0 {
            issues.append(DataAuditIssue(kind: .oversized, severity: .warning, title: "超大金额", detail: "有 \(huge) 笔金额超过 1 亿，请确认是否手滑多输了几个 0。", count: huge, autoFixable: false))
        }
        // 悬空账户
        var orphanAcc = 0
        for tx in data.transactions {
            if !accountIds.contains(tx.accountId) { orphanAcc += 1; continue }
            if tx.type == .transfer, let to = tx.toAccountId, !to.isEmpty, !accountIds.contains(to) { orphanAcc += 1 }
        }
        if orphanAcc > 0 {
            issues.append(DataAuditIssue(kind: .orphanAccount, severity: .critical, title: "悬空账户引用", detail: "有 \(orphanAcc) 处流水引用了已经不存在的账户，资产统计可能少算。", count: orphanAcc, autoFixable: true))
        }
        // 悬空分类
        var orphanCat = 0
        for tx in data.transactions {
            if let c = tx.categoryId, !c.isEmpty, !categoryIds.contains(c) { orphanCat += 1 }
        }
        if orphanCat > 0 {
            issues.append(DataAuditIssue(kind: .orphanCategory, severity: .warning, title: "悬空分类引用", detail: "有 \(orphanCat) 笔流水指向已删除的分类，将归入「未分类」。", count: orphanCat, autoFixable: true))
        }
        // 坏日期 / 未来日期
        var badDate = 0
        var future = 0
        for tx in data.transactions {
            if !DateKey.isValidKey(tx.date) { badDate += 1 }
            else if tx.date > tomorrow { future += 1 }
        }
        if badDate > 0 {
            issues.append(DataAuditIssue(kind: .invalidDate, severity: .critical, title: "非法日期", detail: "有 \(badDate) 笔流水的日期格式损坏（例如 2 月 30 日）。", count: badDate, autoFixable: true))
        }
        if future > 0 {
            issues.append(DataAuditIssue(kind: .futureDate, severity: .warning, title: "未来日期", detail: "有 \(future) 笔流水日期晚于明天，可能是手动改错了月份。", count: future, autoFixable: true))
        }
        // 悬空目标
        var orphanGoal = 0
        for tx in data.transactions {
            if let g = tx.goalId, !g.isEmpty, !goalIds.contains(g) { orphanGoal += 1 }
        }
        if orphanGoal > 0 {
            issues.append(DataAuditIssue(kind: .orphanGoal, severity: .warning, title: "悬空存钱目标", detail: "有 \(orphanGoal) 笔存钱流水指向已删除的目标。", count: orphanGoal, autoFixable: true))
        }
        // 悬空周期记账
        var orphanRec = 0
        for tx in data.transactions {
            if let r = tx.recurringId, !r.isEmpty, !recurringIds.contains(r) { orphanRec += 1 }
        }
        if orphanRec > 0 {
            issues.append(DataAuditIssue(kind: .orphanRecurring, severity: .info, title: "历史周期标记", detail: "有 \(orphanRec) 笔周期流水对应的规则已删除，账单本身会保留。", count: orphanRec, autoFixable: true))
        }

        var score = 100
        for i in issues {
            switch i.severity {
            case .critical: score -= min(30, 12 + i.count)
            case .warning: score -= min(12, 4 + i.count / 2)
            case .info: score -= 2
            }
        }
        score = max(0, min(100, score))
        return DataAuditReport(issues: issues, score: score, txCount: data.transactions.count, generatedAt: now)
    }

    /// 修复所有可自动处理的问题，返回修复后的数据与修复条数
    static func repair(_ data: inout LedgerData, now: Date = Date()) -> Int {
        var fixed = 0
        let today = DateKey.todayKey(now: now)
        let tomorrow = DateKey.key(from: DateKey.addDays(1, to: now))
        let accounts = Set(data.accounts.map { $0.id })
        let categories = Set(data.categories.map { $0.id })
        let goals = Set(data.goals.map { $0.id })
        let recurring = Set(data.recurring.map { $0.id })
        let todayKey = DateKey.todayKey(now: now)
        let accountIds = Set(data.accounts.map { $0.id })
        var fallbackAccountId: String? = data.accounts.first?.id

        // 1) 重复 ID：按 createdAt 保留最早
        var seen = Set<String>()
        var unique: [Tx] = []
        for tx in data.transactions.sorted(by: { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }) {
            if seen.insert(tx.id).inserted { unique.append(tx) } else { fixed += 1 }
        }
        // 2) 非法金额 / 日期 / 引用
        var cleaned: [Tx] = []
        for var tx in unique {
            if !tx.amount.isFinite || tx.amount <= 0 { fixed += 1; continue }
            if !accountIds.contains(tx.accountId) {
                if fallbackAccountId == nil {
                    let recover = LedgerAccount(id: "recover-account", name: "待整理账户", type: .cash, icon: "💼", colorHex: "#4A90E2", initial: 0, creditLimit: 0)
                    data.accounts.append(recover)
                    fallbackAccountId = recover.id
                }
                tx.accountId = fallbackAccountId ?? tx.accountId
                fixed += 1
            }
            if tx.type == .transfer, let to = tx.toAccountId, !to.isEmpty, !accountIds.contains(to), to != fallbackAccountId {
                if let first = data.accounts.first(where: { $0.id != tx.accountId }) {
                    tx.toAccountId = first.id; fixed += 1
                } else {
                    tx.toAccountId = nil; fixed += 1
                }
            }
            if let c = tx.categoryId, !c.isEmpty, !categories.contains(c) { tx.categoryId = nil; fixed += 1 }
            if !DateKey.isValidKey(tx.date) { tx.date = today; fixed += 1 }
            else if tx.date > tomorrow { tx.date = today; fixed += 1 }
            if let g = tx.goalId, !g.isEmpty, !goals.contains(g) { tx.goalId = nil; fixed += 1 }
            if let r = tx.recurringId, !r.isEmpty, !recurring.contains(r) { tx.recurringId = nil; fixed += 1 }
            tx.note = tx.note.trimmingCharacters(in: .whitespacesAndNewlines)
            cleaned.append(tx)
        }
        data.transactions = cleaned
        return fixed
    }

    // MARK: 本机加密保险箱
    static func vaultDirectory() -> URL {
        let base = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("Ledger/SecureVault", isDirectory: true)
    }

    @discardableResult
    @MainActor
    static func saveDeviceVault(store: LedgerStore, label: String = "本机加密保险箱") -> String? {
        guard let raw = store.exportJSON(), !raw.isEmpty else { return "账本为空，无需备份" }
        do {
            let sealed = try DeviceVaultKey.seal(raw, label: label)
            let fm = FileManager.default
            let dir = vaultDirectory()
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            let name = "ledger-safe-\(Int(Date().timeIntervalSince1970)).lgv"
            try sealed.write(to: dir.appendingPathComponent(name), options: .atomic)
            // 只保留最近 3 份
            let listed = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.creationDateKey])) ?? []
            let olds = listed
                .filter { $0.pathExtension == "lgv" }
                .sorted { $0.lastPathComponent > $1.lastPathComponent }
            for u in olds.dropFirst(3) { try? fm.removeItem(at: u) }
            store.showToast("已加密保存本机保险箱（AES-256-GCM + 校验）", style: .success)
            return nil
        } catch {
            return "保存失败：\(error.localizedDescription)"
        }
    }

    static func listDeviceVaults() -> [URL] {
        let dir = vaultDirectory()
        let urls = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.fileSizeKey, .contentModificationDateKey]))
            ?? []
        return urls.filter { $0.pathExtension == "lgv" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    @MainActor
    static func restoreDeviceVault(_ url: URL, store: LedgerStore) -> String? {
        do {
            let sealed = try Data(contentsOf: url)
            let plain = try DeviceVaultKey.open(sealed)
            if let err = store.importJSON(plain) { return err }
            store.showToast("已从本机加密保险箱恢复账本", style: .success)
            return nil
        } catch {
            return "恢复失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 启动守卫（检测上次是否异常退出）
enum LaunchCrashGuard {
    private static let dirtyKey = "xm.launch.dirty"
    private static let lastLaunchKey = "xm.launch.lastAt"

    /// 返回 true 表示上次可能异常退出
    @discardableResult
    static func beginLaunch(now: Date = Date()) -> Bool {
        let d = UserDefaults.standard
        let unclean = d.bool(forKey: dirtyKey)
        if let last = d.object(forKey: lastLaunchKey) as? Date {
            // 超过 12 小时没正常退出也当作异常，但只在有脏标记时提示
            _ = last
        }
        d.set(true, forKey: dirtyKey)
        d.set(now, forKey: lastLaunchKey)
        return unclean
    }

    static func markClean() {
        UserDefaults.standard.set(false, forKey: dirtyKey)
    }
}