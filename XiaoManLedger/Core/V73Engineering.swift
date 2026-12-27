import Foundation

// MARK: - v7.3 工程底座：升级兼容 / 数据健康 3.0 / 诊断脱敏 / 本地化补充 / 性能预算 / 极限压测

// MARK: 1. 旧版账本升级兼容

struct UpgradeOutcomeV73: Equatable, Sendable {
    var schemaBefore: Int
    var schemaAfter: Int
    var transactions: Int
    var accounts: Int
    var categories: Int
    var goals: Int
    var recurring: Int
    var addedDefaults: [String]
}

enum LedgerUpgradeV73 {
    /// 生成一份“历史版本”JSON：缺少 v3.1+ 的币种字段、v3.8+ 的自动锁定字段、分类预算与 schema 版本号。
    /// 用于覆盖升级与旧备份恢复回归，确保缺失字段全部回落到安全默认值。
    static func makeLegacyPayload(from data: LedgerData) -> Data {
        var root: [String: Any] = [:]
        var txs: [[String: Any]] = []
        for tx in data.transactions {
            var d: [String: Any] = [
                "id": tx.id, "type": tx.type.rawValue, "amount": tx.amount, "accountId": tx.accountId,
                "date": tx.date, "note": tx.note, "createdAt": isoString(tx.createdAt)
            ]
            if let c = tx.categoryId { d["categoryId"] = c }
            if let t = tx.toAccountId { d["toAccountId"] = t }
            if let g = tx.goalId { d["goalId"] = g }
            if let r = tx.recurringId { d["recurringId"] = r }
            // 故意不写 currency / originalAmount
            txs.append(d)
        }
        root["transactions"] = txs
        root["accounts"] = data.accounts.map { acc -> [String: Any] in
            ["id": acc.id, "name": acc.name, "type": acc.type.rawValue, "icon": acc.icon,
             "colorHex": acc.colorHex, "initial": acc.initial, "creditLimit": acc.creditLimit]
        }
        root["categories"] = data.categories.map { cat -> [String: Any] in
            ["id": cat.id, "name": cat.name, "icon": cat.icon, "colorHex": cat.colorHex, "type": cat.type.rawValue]
            // 故意不写 budget
        }
        var settings: [String: Any] = [
            "nickname": data.settings.nickname, "isSample": data.settings.isSample,
            "totalBudget": data.settings.totalBudget, "createdAt": isoString(data.settings.createdAt),
            "faceIDLock": data.settings.faceIDLock, "reminderEnabled": data.settings.reminderEnabled,
            "reminderHour": data.settings.reminderHour
        ]
        if let last = data.settings.lastAccountId { settings["lastAccountId"] = last }
        // 故意不写 schemaVersion / goals / recurring / autoLockSeconds / liveActivityEnabled / lastBudgetAlertYM / recurringSinceYM
        root["settings"] = settings
        return (try? JSONSerialization.data(withJSONObject: root, options: [])) ?? Data()
    }

    /// 读入旧版 JSON 并补齐到当前 schema；任何缺失字段都不会导致升级失败。
    static func upgrade(_ raw: Data) throws -> (data: LedgerData, outcome: UpgradeOutcomeV73) {
        let decoded = try BackupCodec.decodeJSON(raw)
        var upgraded = decoded
        var added: [String] = []
        if decoded.schemaVersion < SyncBundle.currentSchemaVersion {
            added.append("schemaVersion \(decoded.schemaVersion)->\(SyncBundle.currentSchemaVersion)")
            upgraded.schemaVersion = SyncBundle.currentSchemaVersion
        }
        if upgraded.categories.allSatisfy({ $0.budget == 0 }) { added.append("category.budget=0") }
        if upgraded.transactions.allSatisfy({ $0.currency == nil }) { added.append("tx.currency=nil") }
        if upgraded.settings.recurringSinceYM.isEmpty { added.append("settings.recurringSinceYM=\"\"") }
        if upgraded.settings.autoLockSeconds <= 0 { upgraded.settings.autoLockSeconds = 60; added.append("settings.autoLockSeconds=60") }
        if !upgraded.settings.totalBudget.isFinite || upgraded.settings.totalBudget < 0 {
            upgraded.settings.totalBudget = 2000; added.append("settings.totalBudget=2000")
        }
        let outcome = UpgradeOutcomeV73(
            schemaBefore: decoded.schemaVersion,
            schemaAfter: upgraded.schemaVersion,
            transactions: upgraded.transactions.count,
            accounts: upgraded.accounts.count,
            categories: upgraded.categories.count,
            goals: upgraded.goals.count,
            recurring: upgraded.recurring.count,
            addedDefaults: added
        )
        return (upgraded, outcome)
    }

    private static func isoString(_ date: Date) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f.string(from: date)
    }
}

// MARK: 2. 数据健康 3.0

enum DataHealthSeverityV73: Int, Comparable, Sendable {
    case info = 0, warning = 1, critical = 2
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

struct DataHealthFindingV73: Identifiable, Equatable, Sendable {
    var id: String
    var severity: DataHealthSeverityV73
    var title: String
    var detail: String
    var count: Int
    var autoFixable: Bool
}

struct DataHealthReportV73: Equatable, Sendable {
    var base: DataAuditReport
    var extra: [DataHealthFindingV73]
    var schemaVersion: Int
    var generatedAt: Date

    var allFindingCount: Int { base.issues.count + extra.count }
    var fixableCount: Int { base.fixableCount + extra.filter(\.autoFixable).reduce(0) { $0 + $1.count } }
    var score: Int {
        let penalty = extra.reduce(0) { partial, f in
            switch f.severity {
            case .critical: return partial + min(25, 8 + f.count)
            case .warning: return partial + min(10, 3 + f.count / 2)
            case .info: return partial + 1
            }
        }
        return max(0, min(100, base.score - penalty))
    }
    var isHealthy: Bool { base.isHealthy && extra.allSatisfy { $0.severity == .info } }
    var summary: String {
        if isHealthy && extra.isEmpty { return "账本非常健康，未发现结构、引用或字段异常。" }
        if isHealthy { return "核心结构健康，另有 \(extra.count) 项优化建议。" }
        return "发现 \(allFindingCount) 类问题，共 \(fixableCount) 处可自动修复。"
    }
}

struct DataHealthRepairResultV73: Equatable, Sendable {
    var fixedCount: Int
    var beforeScore: Int
    var afterScore: Int
    var messages: [String]
}

enum DataHealthV73 {
    private static let maxNoteLength = 2000

    static func audit(_ data: LedgerData, now: Date = Date()) -> DataHealthReportV73 {
        let base = DataSafetyGuard.audit(data, now: now)
        var extra: [DataHealthFindingV73] = []

        // 重复的账户 / 分类主键
        var seenAcc = Set<String>()
        let dupAcc = data.accounts.filter { !seenAcc.insert($0.id).inserted }.count
        if dupAcc > 0 {
            extra.append(DataHealthFindingV73(id: "dup.account", severity: .critical, title: "重复账户 ID",
                detail: "有 \(dupAcc) 个账户与其他账户共用 ID，余额可能被重复统计。", count: dupAcc, autoFixable: true))
        }
        var seenCat = Set<String>()
        let dupCat = data.categories.filter { !seenCat.insert($0.id).inserted }.count
        if dupCat > 0 {
            extra.append(DataHealthFindingV73(id: "dup.category", severity: .critical, title: "重复分类 ID",
                detail: "有 \(dupCat) 个分类与其他分类共用 ID。", count: dupCat, autoFixable: true))
        }

        // 预算字段
        if !data.settings.totalBudget.isFinite || data.settings.totalBudget < 0 {
            extra.append(DataHealthFindingV73(id: "budget.total", severity: .warning, title: "月度总预算异常",
                detail: "总预算不是有效正数，将回落到默认 2000 元。", count: 1, autoFixable: true))
        }
        let badCatBudget = data.categories.filter { !$0.budget.isFinite || $0.budget < 0 }.count
        if badCatBudget > 0 {
            extra.append(DataHealthFindingV73(id: "budget.category", severity: .warning, title: "分类预算异常",
                detail: "有 \(badCatBudget) 个分类预算为负数或非数字，将归零。", count: badCatBudget, autoFixable: true))
        }

        // 超长备注 / 目标金额
        let longNotes = data.transactions.filter { $0.note.count > maxNoteLength }.count
        if longNotes > 0 {
            extra.append(DataHealthFindingV73(id: "note.length", severity: .warning, title: "超长备注",
                detail: "有 \(longNotes) 笔备注超过 \(maxNoteLength) 字，会拖慢搜索与备份体积，可安全截断。", count: longNotes, autoFixable: true))
        }
        let badGoals = data.goals.filter { !$0.target.isFinite || $0.target <= 0 }.count
        if badGoals > 0 {
            extra.append(DataHealthFindingV73(id: "goal.target", severity: .warning, title: "存钱目标金额异常",
                detail: "有 \(badGoals) 个目标金额为 0 或非数字，请手动调整目标金额。", count: badGoals, autoFixable: false))
        }

        // 未来 schema（降级安装保护）
        if data.schemaVersion > SyncBundle.currentSchemaVersion {
            extra.append(DataHealthFindingV73(id: "schema.future", severity: .critical, title: "数据来自更新版本",
                detail: "账本 schema \(data.schemaVersion) 高于当前支持的 \(SyncBundle.currentSchemaVersion)，请不要覆盖写入。", count: 1, autoFixable: false))
        }
        if data.accounts.isEmpty || data.categories.isEmpty {
            extra.append(DataHealthFindingV73(id: "seed.empty", severity: .critical, title: "基础数据缺失",
                detail: "账户或分类列表为空，记账前需要先恢复默认分类与账户。", count: 1, autoFixable: false))
        }

        // 超大金额极端值（1 亿以上 DataSafetyGuard 已提示，这里再拦 1 万亿以上）
        let extreme = data.transactions.filter { $0.amount.isFinite && abs($0.amount) > 1_000_000_000_000 }.count
        if extreme > 0 {
            extra.append(DataHealthFindingV73(id: "amount.extreme", severity: .warning, title: "极端金额",
                detail: "有 \(extreme) 笔金额超过 1 万亿，请确认是否误输入。", count: extreme, autoFixable: false))
        }

        return DataHealthReportV73(base: base, extra: extra, schemaVersion: data.schemaVersion, generatedAt: now)
    }

    /// 一键修复：调用现有 DataSafetyGuard 修复引用/金额/日期，再清理重复主键、异常预算、超长备注与 schema。
    @discardableResult
    static func repair(_ data: inout LedgerData, now: Date = Date()) -> DataHealthRepairResultV73 {
        let before = audit(data, now: now).score
        var messages: [String] = []
        var fixed = DataSafetyGuard.repair(&data, now: now)
        if fixed > 0 { messages.append("修复流水引用 / 金额 / 日期 \(fixed) 处") }

        let accBefore = data.accounts.count
        var seenAcc = Set<String>()
        data.accounts = data.accounts.filter { seenAcc.insert($0.id).inserted }
        let accRemoved = accBefore - data.accounts.count
        if accRemoved > 0 { fixed += accRemoved; messages.append("移除重复账户 \(accRemoved) 个") }

        let catBefore = data.categories.count
        var seenCat = Set<String>()
        var normalizedCats: [LedgerCategory] = []
        var badBudgets = 0
        for var cat in data.categories where seenCat.insert(cat.id).inserted {
            if !cat.budget.isFinite || cat.budget < 0 { cat.budget = 0; badBudgets += 1 }
            normalizedCats.append(cat)
        }
        data.categories = normalizedCats
        let catRemoved = catBefore - data.categories.count
        if catRemoved > 0 { fixed += catRemoved; messages.append("移除重复分类 \(catRemoved) 个") }
        if badBudgets > 0 { fixed += badBudgets; messages.append("修正分类预算 \(badBudgets) 个") }

        if !data.settings.totalBudget.isFinite || data.settings.totalBudget < 0 {
            data.settings.totalBudget = 2000; fixed += 1; messages.append("总预算恢复为 2000 元")
        }
        var trimmed = 0
        for i in data.transactions.indices where data.transactions[i].note.count > maxNoteLength {
            data.transactions[i].note = String(data.transactions[i].note.prefix(maxNoteLength))
            trimmed += 1
        }
        if trimmed > 0 { fixed += trimmed; messages.append("截断超长备注 \(trimmed) 条") }

        if data.schemaVersion < SyncBundle.currentSchemaVersion {
            data.schemaVersion = SyncBundle.currentSchemaVersion; fixed += 1
            messages.append("schema 升级到 \(SyncBundle.currentSchemaVersion)")
        }
        let after = audit(data, now: now).score
        return DataHealthRepairResultV73(fixedCount: fixed, beforeScore: before, afterScore: after, messages: messages)
    }

    /// 账本指纹：用于修复/同步/恢复演练后确认数据是否一致（FNV-1a 64 位，纯确定性）。
    static func fingerprint(_ data: LedgerData) -> String {
        var hash: UInt64 = 14695981039346656037
        func feed(_ s: String) {
            for b in s.utf8 { hash ^= UInt64(b); hash = hash &* 1099511628211 }
        }
        feed("v\(data.schemaVersion)|\(data.transactions.count)|\(data.accounts.count)|\(data.categories.count)")
        for tx in data.transactions {
            feed("|\(tx.id):\(tx.type.rawValue):\(tx.amount):\(tx.date):\(tx.categoryId ?? "-"):\(tx.accountId)")
        }
        return String(format: "%016llx", hash)
    }
}

// MARK: 3. 诊断日志脱敏

enum DiagnosticsRedactorV73 {
    private static let rules: [(pattern: String, replacement: String)] = [
        ("[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}", "[邮箱已脱敏]"),
        ("(?<!\\d)1[3-9]\\d{9}(?!\\d)", "[手机号已脱敏]"),
        ("(?<!\\d)\\d{16,19}(?!\\d)", "[卡号已脱敏]"),
        ("[¥￥$€£]\\s?-?\\d[\\d,]*(?:\\.\\d+)?", "[金额已脱敏]")
    ]

    static func redact(_ text: String) -> String {
        var out = text
        for rule in rules {
            out = out.replacingOccurrences(of: rule.pattern, with: rule.replacement, options: .regularExpression)
        }
        return out
    }

    static func containsSensitiveData(_ text: String) -> Bool { redact(text) != text }
}

// MARK: 4. 性能预算评估

struct PerformanceBudgetResultV73: Equatable, Sendable {
    var label: String
    var elapsedMs: Double
    var budgetMs: Double
    var passed: Bool
    var grade: String
    var summary: String
}

enum PerformanceBudgetV73 {
    static func evaluate(label: String, elapsedMs: Double, budgetMs: Double) -> PerformanceBudgetResultV73 {
        let safeMs = elapsedMs.isFinite ? max(0, elapsedMs) : Double.greatestFiniteMagnitude
        let safeBudget = budgetMs.isFinite ? max(1, budgetMs) : 1
        let passed = safeMs <= safeBudget
        let ratio = safeMs / safeBudget
        let grade: String
        if !passed { grade = "超标" }
        else if ratio <= 0.35 { grade = "优秀" }
        else if ratio <= 0.75 { grade = "良好" }
        else { grade = "达标" }
        let summary = "\(label)：\(String(format: "%.1f", safeMs)) ms / 预算 \(String(format: "%.0f", safeBudget)) ms · \(grade)"
        return PerformanceBudgetResultV73(label: label, elapsedMs: safeMs, budgetMs: safeBudget, passed: passed, grade: grade, summary: summary)
    }

    /// 标准预算（与端侧体验目标一致）
    static let launchBudgetMs = 2500.0
    static let aggregate10kBudgetMs = 3000.0
    static let aggregate100kBudgetMs = 12_000.0
    static let backupEncryptBudgetMs = 3000.0
}

// MARK: 5. 本地化补充表（v7.3 新增界面 / 数据健康 / 无障碍）

extension L10n {
    static let v73Table: [String: String] = [
        "数据健康检查": "Data Health Check",
        "一键体检并修复": "Scan & Repair",
        "数据指纹": "Data Fingerprint",
        "运行 100,000 笔极限压测": "Run 100,000-Record Stress Test",
        "导出脱敏日志": "Export Redacted Diagnostics",
        "高对比度": "High Contrast",
        "粗体文字": "Bold Text",
        "减弱动态效果": "Reduce Motion",
        "大字模式": "Large Text",
        "降低透明度": "Reduce Transparency",
        "已开启高对比度描边": "High-contrast borders on",
        "体检完成": "Health check complete",
        "修复完成": "Repair complete",
        "极限压测完成": "Stress test complete",
        "已导出脱敏诊断日志": "Redacted diagnostics exported",
        "没有可修复的问题": "Nothing to repair",
        "所有检查通过": "All checks passed",
        "账本未发现异常": "No issues found in your ledger",
        "正在体检…": "Scanning…",
        "正在修复…": "Repairing…",
        "预算": "Budget",
        "余额": "Balance",
        "无障碍": "Accessibility",
        "启动耗时": "Launch Time",
        "内存峰值": "Peak Memory",
        "写入测试": "Write Test",
        "校验通过": "Verified",
        "需关注": "Needs Attention"
    ]

    static func t73(_ key: String, _ lang: String) -> String {
        guard lang == AppLanguage.en.rawValue else { return key }
        return v73Table[key] ?? table[key] ?? key
    }

    /// 自检：所有新条目在中文加载下非空，在英文下必须真正翻译（而不是原样返回中文）。
    static func auditV73Localization() -> [String] {
        var missing: [String] = []
        for key in v73Table.keys where key.isEmpty {
            missing.append(key)
        }
        for key in v73Table.keys where t73(key, AppLanguage.en.rawValue) == key {
            missing.append(key)
        }
        return missing
    }
}

// MARK: 6. 极限压测数据生成（100,000 笔，确定性分布）

enum StressDataV73 {
    static func make(count: Int = 100_000, now: Date = Date()) -> LedgerData {
        var base = LedgerFastAggregate.makeStressData(count: max(1, count), now: now)
        base.schemaVersion = SyncBundle.currentSchemaVersion
        base.accounts = [LedgerAccount(id: "a_wechat", name: "微信钱包", type: .virtual, icon: "💬", colorHex: "#5AB8FF", initial: 0, creditLimit: 0)]
        base.categories = [
            LedgerCategory(id: "c_food", name: "餐饮", icon: "🍜", colorHex: "#FF9F0A", type: .expense),
            LedgerCategory(id: "c_transport", name: "交通", icon: "🚌", colorHex: "#5AB8FF", type: .expense),
            LedgerCategory(id: "c_shop", name: "购物", icon: "🛍️", colorHex: "#FF7AB6", type: .expense),
            LedgerCategory(id: "c_fun", name: "娱乐", icon: "🎮", colorHex: "#B58CFF", type: .expense),
            LedgerCategory(id: "c_home", name: "居家", icon: "🏠", colorHex: "#56D6B8", type: .expense),
            LedgerCategory(id: "c_salary", name: "工资", icon: "💰", colorHex: "#56D6B8", type: .income)
        ]
        return base
    }

    /// 反复写入/删除的幂等测试辅助：统计与指纹在重复审计、重复修复后保持不变。
    static func auditFingerprint(_ data: LedgerData, now: Date = Date()) -> String {
        let report = DataHealthV73.audit(data, now: now)
        return "\(report.score)|\(report.allFindingCount)|\(report.fixableCount)|\(DataHealthV73.fingerprint(data))"
    }
}