import Foundation

// MARK: - v6.0 发布与质量 3.0：版本信息、十项工程清单、发布门禁、提审素材摘要（纯 Foundation）

struct ReleaseFeatureV6: Identifiable, Equatable, Sendable {
    var id: String
    var index: Int
    var emoji: String
    var title: String
    var subtitle: String
}

struct ReleaseGateV6: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var detail: String
    var passed: Bool
    var isRequired: Bool
}

enum ReleaseQualityV6 {

    static let version = "6.0.0"
    static let build = 600
    static let releaseTitle = "全生态成熟 · 十项工程"
    static let releaseDate = "2026-12-27"

    static let features: [ReleaseFeatureV6] = [
        ReleaseFeatureV6(id: "receipt", index: 1, emoji: "🧾", title: "智能收单 4.0", subtitle: "小票 / 电子发票解析、多商品拆行、优惠退款、一键拆多笔"),
        ReleaseFeatureV6(id: "rules", index: 2, emoji: "🧠", title: "规则引擎 4.0", subtitle: "冲突检测、优先级解释、沙盒重算、商户别名合并、订阅涨价提醒"),
        ReleaseFeatureV6(id: "budget", index: 3, emoji: "📅", title: "预算 5.0 + 现金流日历", subtitle: "零基预算、周预算、信封滚存、90 天固定账单日历与每日安全额度"),
        ReleaseFeatureV6(id: "assets", index: 4, emoji: "💎", title: "资产全景 2.0", subtitle: "账户 / 信用卡 / 投资 / 借出入统一净值、还款提醒、真实年化、提前还款"),
        ReleaseFeatureV6(id: "coach", index: 5, emoji: "🧑‍🏫", title: "财务教练 5.0", subtitle: "目标拆解、习惯打卡、周报 / 月报自动生成、场景化问答"),
        ReleaseFeatureV6(id: "family", index: 6, emoji: "👨‍👩‍👧‍👦", title: "家庭共享 3.0", subtitle: "角色权限、预算分摊、AA 算法、共享账单码、家庭月报"),
        ReleaseFeatureV6(id: "system", index: 7, emoji: "📱", title: "系统生态 4.0", subtitle: "灵动岛 / 锁屏 / 控制中心 / Siri 连续记账 / Watch 全链路"),
        ReleaseFeatureV6(id: "theme", index: 8, emoji: "🎨", title: "主题与动效 2.0", subtitle: "4 套 v6 新皮肤、图标包、分享卡片模板、节日彩蛋"),
        ReleaseFeatureV6(id: "security", index: 9, emoji: "🛡️", title: "数据安全 4.0", subtitle: "备份轮转与一键恢复、加密 .lgb 归档、隐私遮罩、日志脱敏"),
        ReleaseFeatureV6(id: "release", index: 10, emoji: "🚀", title: "发布与质量 3.0", subtitle: "100+ 回归测试、发布门禁、验收清单、安装二维码与提审素材")
    ]

    static let testCoverage: [(name: String, count: Int)] = [
        ("v3.9 回归", 24),
        ("v4.0 回归", 18),
        ("v5.0 回归", 20),
        ("v6.0 回归", 24)
    ]

    static var totalAutomationTests: Int { testCoverage.reduce(0) { $0 + $1.count } }

    static let qaChecklist: [String] = [
        "清空示例数据后，点「记一笔」正常保存且不闪退",
        "v6 十个新中心全部可从趣味中心 / 深链进入，无白屏",
        "智能收单粘贴小票文本能识别商品、优惠并拆成多笔入账",
        "规则沙盒试运行 → 应用历史 → 可撤销",
        "预算 5.0 零基分配、周预算、90 天日历数值自洽",
        "资产全景包含信用卡还款提醒、隐藏资产开关与提前还款模拟",
        "财务教练周报 / 月报、目标拆解与问答离线可用",
        "家庭共享 3.0 共享账单码可生成并回读",
        "主题 2.0 切换新皮肤后全局白蓝渐变即时生效",
        "数据安全 4.0 加密导出 → 恢复可闭环",
        "CI 全绿并产出 v6.0.0 未签名 IPA"
    ]

    static func gates(data: LedgerData, backupsCount: Int, settings: LedgerSettings, privacyMaskOn: Bool = false, now: Date = Date()) -> [ReleaseGateV6] {
        let audit = SecurityV6Engine.audit(data: data, backupsCount: backupsCount)
        let recentKey = DateKey.key(from: DateKey.addDays(-30, to: now))
        let hasRecentTx = data.transactions.contains { $0.date >= recentKey }
        return [
            ReleaseGateV6(id: "audit", title: "数据体检 ≥ 70 分", detail: audit.summary, passed: audit.score >= 70, isRequired: true),
            ReleaseGateV6(id: "backup", title: "至少 1 份本地备份", detail: backupsCount > 0 ? "已有 \(backupsCount) 份自动备份" : "去数据安全 4.0 点一次「立即备份」", passed: backupsCount > 0, isRequired: true),
            ReleaseGateV6(id: "budget", title: "已设置月度总预算", detail: settings.totalBudget > 0 ? "当前预算 \(Money.symbol(settings.totalBudget))" : "预算为 0，预算相关提醒不会触发", passed: settings.totalBudget > 0, isRequired: true),
            ReleaseGateV6(id: "structure", title: "账户与分类结构完整", detail: "\(data.accounts.count) 个账户 · \(data.categories.count) 个分类", passed: !data.accounts.isEmpty && !data.categories.isEmpty, isRequired: true),
            ReleaseGateV6(id: "realdata", title: "已脱离示例账本", detail: settings.isSample ? "仍是示例账本，可在「我的」清空示例" : "正在使用真实账本", passed: !settings.isSample, isRequired: true),
            ReleaseGateV6(id: "recent", title: "最近 30 天有记账", detail: hasRecentTx ? "近 30 天有真实流水，统计与教练已激活" : "近 30 天没有流水，建议记一笔验证", passed: hasRecentTx, isRequired: false),
            ReleaseGateV6(id: "privacy", title: "隐私保护已开启", detail: (settings.faceIDLock || privacyMaskOn) ? "已开启 Face ID 或隐私遮罩" : "建议在数据安全 4.0 开启 Face ID 或隐私遮罩", passed: settings.faceIDLock || privacyMaskOn, isRequired: false),
            ReleaseGateV6(id: "live", title: "系统生态已开启", detail: settings.liveActivityEnabled ? "灵动岛 / 锁屏实时活动已开启" : "可在系统生态 4.0 开启实时活动", passed: settings.liveActivityEnabled, isRequired: false)
        ]
    }

    static func gateSummary(_ gates: [ReleaseGateV6]) -> String {
        let required = gates.filter(\.isRequired)
        let passedRequired = required.filter(\.passed).count
        let passedAll = gates.filter(\.passed).count
        if passedRequired == required.count {
            return "必选门禁 \(passedRequired)/\(required.count) 全部通过，体验项 \(passedAll)/\(gates.count) 已点亮，可以发布 🚀"
        }
        return "必选门禁 \(passedRequired)/\(required.count) 通过，还有 \(required.count - passedRequired) 项待完成；全部项目前 \(passedAll)/\(gates.count)。"
    }

    static func summaryText(nickname: String = "我", now: Date = Date()) -> String {
        var lines: [String] = []
        lines.append("📘 Ledger v\(version)（Build \(build)）· \(releaseTitle)")
        lines.append("发布日期：\(releaseDate)")
        lines.append("")
        lines.append("十项工程全部就位：")
        for f in features {
            lines.append("  \(f.index). \(f.emoji) \(f.title) — \(f.subtitle)")
        }
        lines.append("")
        lines.append("自动化回归：\(totalAutomationTests)+ 项（含 v3.9 / v4.0 / v5.0 / v6.0）")
        lines.append("隐私：数据默认只存本机，OCR 与 AI 计算完全离线；图片不上传。")
        lines.append("安装：免费 Apple ID + Sideloadly 侧载未签名 IPA；签名到期前用续期管家覆盖安装。")
        lines.append("")
        lines.append("—— \(nickname) 的 Ledger，把日子记成喜欢的样子。")
        return lines.joined(separator: "\n")
    }

    static func appStoreHighlights() -> [String] {
        [
            "白蓝渐变液态玻璃界面，12 套主题与自定义配色，兼容 iOS 18–iOS 27",
            "本地离线 AI 财务教练：目标拆解、预算规划、周报月报与场景问答",
            "智能收单 4.0：小票 / 电子发票 OCR 解析，一键拆成多笔账单",
            "资产全景：账户、信用卡、投资、借出入统一净值，还款日提醒",
            "家庭共享 3.0：AA 分摊、共享账单码、共同预算与家庭月报",
            "隐私优先：不注册、不联网、数据只存本机，AES-256-GCM 加密备份"
        ]
    }
}