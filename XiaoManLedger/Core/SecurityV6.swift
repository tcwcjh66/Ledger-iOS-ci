import Foundation

// MARK: - v6.0 数据安全 4.0：备份轮转策略、数据体检评分、诊断日志脱敏与密码强度评估（纯 Foundation）

struct SecurityRotationV6: Equatable, Sendable {
    var kept: [String]
    var removed: [String]
    var summary: String
}

struct SecurityAuditV6: Equatable, Sendable {
    var score: Int
    var level: String
    var issues: [String]
    var passed: [String]
    var summary: String
    var isHealthy: Bool { issues.isEmpty }
}

struct PasswordStrengthV6: Equatable, Sendable {
    var score: Int
    var label: String
    var tips: [String]
    var emoji: String
}

enum SecurityV6Engine {

    static let defaultKeepBackups = 14

    /// 按文件名倒序（yyyy-MM-dd 自然序）保留最近 keep 份，返回应删除的旧文件名
    static func rotation(fileNames: [String], keep: Int = defaultKeepBackups) -> SecurityRotationV6 {
        let safeKeep = max(1, keep)
        let sorted = fileNames.sorted { $0 > $1 }
        let kept = Array(sorted.prefix(safeKeep))
        let removed = Array(sorted.dropFirst(safeKeep))
        let summary = removed.isEmpty
            ? "共 \(sorted.count) 份备份，全部保留（策略：保留最近 \(safeKeep) 份）"
            : "共 \(sorted.count) 份备份，保留最近 \(kept.count) 份，可清理 \(removed.count) 份旧版本"
        return SecurityRotationV6(kept: kept, removed: removed, summary: summary)
    }

    static func audit(data: LedgerData, backupsCount: Int) -> SecurityAuditV6 {
        var issues: [String] = []
        var passed: [String] = []
        if data.accounts.isEmpty { issues.append("账本里没有任何账户") } else { passed.append("账户结构完整（\(data.accounts.count) 个）") }
        if data.categories.isEmpty { issues.append("账本里没有任何分类") } else { passed.append("分类结构完整（\(data.categories.count) 个）") }

        let badDates = data.transactions.filter { !DateKey.isValidKey($0.date) }
        if badDates.isEmpty { passed.append("全部流水日期格式合法") } else { issues.append("有 \(badDates.count) 笔流水日期格式异常") }

        let badAmounts = data.transactions.filter { !$0.amount.isFinite || $0.amount <= 0 || $0.amount > 1_000_000_000 }
        if badAmounts.isEmpty { passed.append("全部流水金额合法") } else { issues.append("有 \(badAmounts.count) 笔流水金额异常") }

        let accountIds = Set(data.accounts.map(\.id))
        let categoryIds = Set(data.categories.map(\.id))
        let danglingAccounts = data.transactions.filter { !accountIds.contains($0.accountId) }
        if danglingAccounts.isEmpty { passed.append("流水账户引用全部有效") } else { issues.append("有 \(danglingAccounts.count) 笔流水引用了不存在的账户") }
        let danglingCats = data.transactions.filter { tx in
            guard let cid = tx.categoryId, !cid.isEmpty else { return false }
            return !categoryIds.contains(cid)
        }
        if danglingCats.isEmpty { passed.append("流水分分类引用全部有效") } else { issues.append("有 \(danglingCats.count) 笔流水引用了不存在的分类") }

        let ids = data.transactions.map(\.id)
        if Set(ids).count == ids.count { passed.append("流水 ID 无重复") } else { issues.append("存在重复的流水 ID（\(ids.count - Set(ids).count) 组）") }

        let badGoals = data.goals.filter { !$0.target.isFinite || $0.target <= 0 }
        if badGoals.isEmpty { passed.append("存钱目标结构正常") } else { issues.append("有 \(badGoals.count) 个存钱目标金额异常") }

        if data.settings.totalBudget.isFinite && data.settings.totalBudget >= 0 { passed.append("预算数值有效") } else { issues.append("总预算数值异常") }

        if backupsCount > 0 { passed.append("已有 \(backupsCount) 份自动备份可回滚") } else { issues.append("还没有任何本地自动备份，建议立即备份一次") }

        if !data.settings.isSample { passed.append("已脱离示例账本，使用真实数据") } else { issues.append("当前仍是示例账本，正式使用前可以先清空示例") }

        let score = max(0, min(100, 100 - issues.count * 12))
        let level: String
        switch score {
        case 90...100: level = "非常安全"
        case 70..<90: level = "基本健康"
        case 50..<70: level = "需要留意"
        default: level = "建议立即修复"
        }
        let summary = issues.isEmpty ? "数据体检 \(score) 分 · \(level)，共通过 \(passed.count) 项检查。" : "数据体检 \(score) 分 · \(level)，发现 \(issues.count) 项待处理，已通过 \(passed.count) 项。"
        return SecurityAuditV6(score: score, level: level, issues: issues, passed: passed, summary: summary)
    }

    static func redactDiagnostics(_ text: String) -> String {
        var s = text
        s = s.replacingOccurrences(of: "(?i)([A-Za-z0-9._%+-]+)@([A-Za-z0-9.-]+\\.[A-Za-z]{2,})", with: "***@***", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?<!\\d)(1[3-9]\\d)\\d{4}(\\d{4})(?!\\d)", with: "$1****$2", options: .regularExpression)
        s = s.replacingOccurrences(of: "[¥￥]\\s*-?\\d[\\d,]*(?:\\.\\d{1,2})?", with: "¥••••", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?<!\\d)\\d{1,3}(?:,\\d{3})+(?:\\.\\d{1,2})?(?!\\d)", with: "••••", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?<![\\d.])\\d+\\.\\d{2}(?![\\d.])", with: "••••", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?:金额|amount|余额|balance)\\s*[:=：]?\\s*[¥￥]?\\s*[\\d,]+(?:\\.\\d{1,2})?", with: "金额：••••", options: [.regularExpression, .caseInsensitive])
        return s
    }

    static func passwordStrength(_ password: String) -> PasswordStrengthV6 {
        guard !password.isEmpty else {
            return PasswordStrengthV6(score: 0, label: "未设置加密密码",
                                     tips: ["留空将导出明文 JSON，仅适合自己保存；跨设备传输建议设置至少 10 位密码。"],
                                     emoji: "⚠️")
        }
        var score = 0
        var tips: [String] = []
        if password.count >= 8 { score += 1 } else { tips.append("至少 8 位，推荐 10 位以上") }
        if password.count >= 12 { score += 1 } else if password.count >= 8 { tips.append("再加长到 12 位会更稳") }
        let hasLower = password.rangeOfCharacter(from: .lowercaseLetters) != nil
        let hasUpper = password.rangeOfCharacter(from: .uppercaseLetters) != nil
        if hasLower && hasUpper { score += 1 } else { tips.append("混合大小写字母") }
        let hasDigit = password.rangeOfCharacter(from: .decimalDigits) != nil
        let hasSymbol = password.rangeOfCharacter(from: .punctuationCharacters.union(.symbols)) != nil
        if hasDigit || hasSymbol { score += 1 } else { tips.append("加入数字或符号") }
        if hasDigit && hasSymbol && password.count >= 10 { score = min(4, score) } else if score >= 4 { tips.append("已很强，妥善保管密码") }
        let label: String
        let emoji: String
        switch score {
        case 0, 1: label = "弱"; emoji = "🔴"
        case 2: label = "中等"; emoji = "🟠"
        case 3: label = "强"; emoji = "🟢"
        default: label = "很强"; emoji = "🔐"
        }
        if tips.isEmpty { tips.append("密码强度不错，导出文件扩展名为 .lgb，使用 AES-256-GCM 加密") }
        return PasswordStrengthV6(score: score, label: label, tips: tips, emoji: emoji)
    }

    static func backupFileName(now: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmm"
        return "Ledger-Backup-\(f.string(from: now)).lgb"
    }
}