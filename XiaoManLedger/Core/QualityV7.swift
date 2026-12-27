import Foundation

// MARK: - v7.0 稳定性与性能「零闪退」2.0：启动会话、崩溃快照、修复向导、发版门禁、冒烟清单

/// 进程内最早的启动时间锚点，用于记录「进程启动 → 首页出现」耗时
enum AppLaunchClockV7 {
    static let startedAt = Date()
}

struct CrashSessionV7: Codable, Equatable, Sendable {
    var launchCount: Int = 0
    var lastLaunchAt: Date?
    var cleanExitAt: Date?
    var uncleanLastLaunch: Bool = false
    var lastVersion: String = ""
}

struct StabilityCheckV7: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var detail: String
    var passed: Bool
    var weight: Int
    var emoji: String
}

struct StabilityReportV7: Equatable, Sendable {
    var score: Int
    var grade: String
    var checks: [StabilityCheckV7]
    var launchCount: Int
    var uncleanCount: Int
    var summary: String
    var repairGuides: [String]
    var launchGatePassed: Bool
}

enum QualityV7Engine {
    static let sessionKey = "xm.quality.session.v7"
    static let smokeKey = "xm.quality.smoke.v7"
    static let metricsKey = "xm.quality.metrics.v7"

    static func loadSession(defaults: UserDefaults = .standard) -> CrashSessionV7 {
        guard let d = defaults.data(forKey: sessionKey),
              let s = try? JSONDecoder().decode(CrashSessionV7.self, from: d) else { return CrashSessionV7() }
        return s
    }

    static func saveSession(_ session: CrashSessionV7, defaults: UserDefaults = .standard) {
        if let d = try? JSONEncoder().encode(session) { defaults.set(d, forKey: sessionKey) }
    }

    @discardableResult
    static func beginSession(version: String, now: Date = Date(), defaults: UserDefaults = .standard) -> CrashSessionV7 {
        var s = loadSession(defaults: defaults)
        let unclean = s.launchCount > 0 && s.cleanExitAt == nil
        s.launchCount += 1
        s.lastLaunchAt = now
        s.cleanExitAt = nil
        s.uncleanLastLaunch = unclean
        s.lastVersion = version
        saveSession(s, defaults: defaults)
        return s
    }

    static func endSession(now: Date = Date(), defaults: UserDefaults = .standard) {
        var s = loadSession(defaults: defaults)
        guard s.launchCount > 0 else { return }
        s.cleanExitAt = now
        saveSession(s, defaults: defaults)
    }

    static func report(data: LedgerData, session: CrashSessionV7, backupsCount: Int, now: Date = Date()) -> StabilityReportV7 {
        let validAccountIds = Set(data.accounts.map { $0.id })
        let validCategoryIds = Set(data.categories.map { $0.id })
        let invalidAmounts = data.transactions.filter { $0.amount <= 0 || !$0.amount.isFinite }.count
        let badDates = data.transactions.filter { !DateKey.isValidKey($0.date) }.count
        let orphanAccounts = data.transactions.filter { !validAccountIds.contains($0.accountId) }.count
        let orphanCategories = data.transactions.filter { !validCategoryIds.contains($0.categoryId ?? "") }.count
        let invalidTotal = invalidAmounts + badDates + orphanAccounts + orphanCategories
        let payloadBytes = (try? JSONEncoder().encode(data).count) ?? 0
        let negativeBudgets = (data.categories.filter { $0.budget < 0 }.count) + (data.settings.totalBudget < 0 ? 1 : 0)

        let checks: [StabilityCheckV7] = [
            StabilityCheckV7(id: "integrity", title: "数据完整性", detail: invalidTotal == 0 ? "所有流水金额、日期、账户、分类都有效" : "发现 \(invalidTotal) 处异常字段，可运行修复向导", passed: invalidTotal == 0, weight: 20, emoji: "🧱"),
            StabilityCheckV7(id: "clean", title: "真实账本", detail: data.settings.isSample ? "当前仍是示例数据，建议先清空再记真实账" : "已清空示例，账本为真实数据", passed: !data.settings.isSample, weight: 10, emoji: "🧼"),
            StabilityCheckV7(id: "backup", title: "自动备份", detail: backupsCount > 0 ? "已有 \(backupsCount) 份本地备份" : "还没有备份，建议先做一次完整备份", passed: backupsCount > 0, weight: 15, emoji: "🗂️"),
            StabilityCheckV7(id: "book", title: "账本可用", detail: data.accounts.isEmpty ? "没有可用账户，记一笔会失败" : "\(data.accounts.count) 个账户 · \(data.categories.count) 个分类", passed: !data.accounts.isEmpty && !data.categories.isEmpty, weight: 10, emoji: "📚"),
            StabilityCheckV7(id: "scale", title: "数据规模", detail: "\(data.transactions.count) 笔流水 · \(String(format: "%.1f", Double(payloadBytes) / 1024)) KB", passed: data.transactions.count < 50_000 && payloadBytes < 8_000_000, weight: 10, emoji: "📈"),
            StabilityCheckV7(id: "budget", title: "预算合法", detail: negativeBudgets == 0 ? "预算数值均为非负" : "发现 \(negativeBudgets) 个负数预算", passed: negativeBudgets == 0, weight: 5, emoji: "🎯"),
            StabilityCheckV7(id: "launch", title: "上次启动", detail: session.uncleanLastLaunch ? "上次可能异常退出，已生成修复向导" : "上次正常退出，启动链路健康", passed: !session.uncleanLastLaunch, weight: 15, emoji: "🚀"),
            StabilityCheckV7(id: "privacy", title: "隐私清单与版本", detail: session.lastVersion.isEmpty ? "版本信息未记录" : "当前版本 \(session.lastVersion) · 启动 \(session.launchCount) 次", passed: !session.lastVersion.isEmpty, weight: 15, emoji: "🔒")
        ]
        let totalWeight = max(1, checks.reduce(0) { $0 + $1.weight })
        let earned = checks.filter { $0.passed }.reduce(0) { $0 + $1.weight }
        let score = Int(Double(earned) / Double(totalWeight) * 100)
        let grade: String
        switch score {
        case 90...100: grade = "A"
        case 75..<90: grade = "B"
        case 60..<75: grade = "C"
        default: grade = "D"
        }
        var guides: [String] = []
        if invalidAmounts > 0 { guides.append("有 \(invalidAmounts) 笔金额异常流水：到账本明细里删除或重新编辑这些记录。") }
        if badDates > 0 { guides.append("有 \(badDates) 笔日期格式异常：运行修复可将非法日期回退到今天。") }
        if orphanAccounts > 0 || orphanCategories > 0 { guides.append("有 \(orphanAccounts + orphanCategories) 笔流水的账户或分类不存在：把旧账户/分类补回，或重新指定分类。") }
        if data.settings.isSample { guides.append("示例数据还在：进入「我的 → 数据与安全」清空示例，避免真实记账被示例干扰。") }
        if backupsCount == 0 { guides.append("还没有备份：点「立即快照」创建一份本地快照，后续可对比与恢复。") }
        if session.uncleanLastLaunch { guides.append("上次可能异常退出：优先检查首页加载、记一笔、清空示例三条路径，并查看下方冒烟清单。") }
        if negativeBudgets > 0 { guides.append("存在负数预算：重新设置一个不小于 0 的月预算。") }
        if guides.isEmpty { guides.append("所有门禁通过，当前没有需要修复的项。") }
        let gate = invalidTotal == 0 && !data.accounts.isEmpty && !session.uncleanLastLaunch && score >= 75
        let summary = gate
            ? "发版门禁通过：稳定性 \(score) 分（\(grade)）。数据、启动与备份状态健康。"
            : "发版门禁未通过：稳定性 \(score) 分（\(grade)）。请先处理下方修复项再发版。"
        return StabilityReportV7(score: score, grade: grade, checks: checks, launchCount: session.launchCount,
                                 uncleanCount: session.uncleanLastLaunch ? 1 : 0, summary: summary,
                                 repairGuides: guides, launchGatePassed: gate)
    }

    static let smokeSteps: [String] = [
        "冷启动 App，确认首页 2 秒内出现且没有白屏",
        "点「记一笔」，输入金额与备注并保存",
        "记一笔时切到收入 / 支出 / 转账，确认分类跟随切换",
        "删除刚才的测试流水，确认余额回滚",
        "进入账本页切换 / 新建一个账本",
        "清空示例数据，确认首页与流水页同步刷新",
        "搜索一笔备注，确认结果与关键词一致",
        "打开预算页，修改月预算并返回首页",
        "打开年度消费故事 2.0，确认能生成卡片",
        "打开对账中心 2.0，点「填充示例」并解析",
        "打开隐私保险箱 2.0，开启后切后台再回来",
        "打开财务小课堂 2.0，完成每日一题"
    ]

    static func loadSmokeDone(defaults: UserDefaults = .standard) -> Set<Int> {
        Set((defaults.array(forKey: smokeKey) as? [Int]) ?? [])
    }

    static func saveSmokeDone(_ done: Set<Int>, defaults: UserDefaults = .standard) {
        defaults.set(Array(done).sorted(), forKey: smokeKey)
    }

    static func recordMetric(name: String, milliseconds: Double, now: Date = Date(), defaults: UserDefaults = .standard) {
        var dict = (defaults.dictionary(forKey: metricsKey) as? [String: Double]) ?? [:]
        let prev = dict[name] ?? milliseconds
        dict[name] = prev * 0.7 + milliseconds * 0.3
        defaults.set(dict, forKey: metricsKey)
    }

    static func metric(name: String, defaults: UserDefaults = .standard) -> Double? {
        let dict = (defaults.dictionary(forKey: metricsKey) as? [String: Double]) ?? [:]
        return dict[name]
    }
}