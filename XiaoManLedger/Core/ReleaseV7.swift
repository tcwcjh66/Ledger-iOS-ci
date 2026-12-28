import Foundation

// MARK: - v7.0 发布与质量 4.0：AI 原生 · 长期可用

struct ReleaseFeatureV7: Identifiable, Equatable, Sendable {
    var id: String
    var index: Int
    var emoji: String
    var title: String
    var subtitle: String
}

struct ReleaseGateV7: Identifiable, Equatable, Sendable {
    var id: String
    var title: String
    var detail: String
    var passed: Bool
    var isRequired: Bool
}

enum ReleaseQualityV7 {
    static let version = "7.5.0"
    static let build = 750
    static let releaseTitle = "iOS 27 工程收官 × 细节体验"
    static let releaseDate = "2026-12-28"

    static let features: [ReleaseFeatureV7] = [
        ReleaseFeatureV7(id: "ios27audit", index: 1, emoji: "🍎", title: "iOS 27 验收 2.0", subtitle: "真机运行时 / SDK 审计、兼容评分、真机 P0 清单与可分享报告"),
        ReleaseFeatureV7(id: "coach2", index: 2, emoji: "🧠", title: "本地 AI 周报 / 月报 2.0", subtitle: "近 7 天与月度叙事、储蓄率、分类占比、上期对比与下一步建议"),
        ReleaseFeatureV7(id: "anomaly2", index: 3, emoji: "🚨", title: "异常消费提醒 2.0", subtitle: "大额单笔、疑似重复、分类飙升、小额高频、预算燃烧速度 5 类检测"),
        ReleaseFeatureV7(id: "backuprotation", index: 4, emoji: "🛡️", title: "备份加密轮换 2.0", subtitle: "保留最近 14 份 / 30 天、最新备份永不清理、90 天密码轮换提醒"),
        ReleaseFeatureV7(id: "syncverify", index: 5, emoji: "🔄", title: "双机同步自检 2.0", subtitle: "加密信封往返、双向合并幂等、WebDAV HTTPS 与 iCloud 状态体检"),
        ReleaseFeatureV7(id: "system2", index: 6, emoji: "🧩", title: "系统生态 2.0", subtitle: "Siri 本周花了多少 / 异常提醒、控制中心本地 AI 周报按钮"),
        ReleaseFeatureV7(id: "a11y2", index: 7, emoji: "♿️", title: "无障碍巡检 2.0", subtitle: "超大动态字体布局、VoiceOver 标签、44pt 点击区、降低透明度 / 减弱动效"),
        ReleaseFeatureV7(id: "engineering", index: 8, emoji: "🏗️", title: "工程健康与拆分", subtitle: "Swift 6 并发审计、大文件清单、v7.5 模块化拆分与编译提速指南"),
        ReleaseFeatureV7(id: "l10n2", index: 9, emoji: "🌐", title: "本地化迁移 2.0", subtitle: "String Catalog 抽取 / 合并工具、新增 UI 100% 中英双语、棘轮门禁"),
        ReleaseFeatureV7(id: "coverage2", index: 10, emoji: "🧪", title: "覆盖率提升", subtitle: "新增 30 项 v7.5 回归，自动化测试累计 284 项（257 单元/回归 + 27 XCUITest）"),
        ReleaseFeatureV7(id: "appstore2", index: 11, emoji: "📦", title: "上架物料 2.0", subtitle: "App Store 截图脚本、隐私与更新文案、v7.5 发布说明与验收清单"),
        ReleaseFeatureV7(id: "v74keep", index: 12, emoji: "🧊", title: "体验与质量 7.4 延续", subtitle: "记一笔 2.0、保存筛选、图表 / 规则 / 导入 / 预测全部保留")
    ]
    static let testCoverage: [(name: String, count: Int)] = [
        ("核心 / 洞察 / 性能基础", 85),
        ("v3.9 回归", 5),
        ("v4.0 回归", 11),
        ("v5.0 回归", 14),
        ("v6.0 回归", 24),
        ("v7.0 回归", 24),
        ("v7.2 工程回归", 18),
        ("v7.3 工程回归", 22),
        ("v7.4 工程回归", 24),
        ("v7.5 工程回归", 30),
        ("XCUITest 按钮级交互", 27)
    ]

    static var totalAutomationTests: Int { testCoverage.reduce(0) { $0 + $1.count } }

    static let qaChecklist: [String] = [
        "清空示例后「记一笔」可正常保存，不闪退",
        "对账中心填充示例 → 解析 → 一键补录缺失流水，重复项不会重复入账",
        "本地 AI 4.0 月报解读、快捷提问、语音 / 文本多笔记账离线可用",
        "票据档案解析出发票号 / 税号 / 税额，重复票据会拦截，报销单能导出 PDF",
        "12 个月预测与收入中断 / 大额支出 / 利率压力测试数值自洽",
        "订阅雷达识别隐藏订阅 / 涨价 / 试用 / 即将扣款，取消清单可复制",
        "六个场景模板可建项目并生成结项报告与成员分摊",
        "数据自由 2.0 可导入微信 / 支付宝文本，标准 .ledger 可导出再导入，快照差异可读",
        "v7 十二个中心可从趣味中心与深链进入，无白屏",
        "隐私保险箱开启后敏感备注自动脱敏，导出带水印",
        "财务小课堂每日一题答对后进度与连续打卡增长",
        "Apple Watch 表盘小组件（预算环 + 今日可花）随 Watch App 嵌入安装包",
        "27 条按钮级 XCUITest（含 v7.4 体验与质量中心入口与真机验收面板）全绿",
        "10,000 笔压测低于 3000ms；新增 100,000 笔极限压测可在性能页一键运行",
        "旧版备份缺字段自动回落默认值，损坏 / 截断 / 被篡改备份被拒绝，磁盘写入失败时新增编辑全回滚",
        "数据健康检查可发现并一键修复重复账户 / 分类、异常预算、超长备注、未来 schema 等问题",
        "v7.4：记一笔表达式与连续记账、保存筛选 / 自然语言搜索、可点按图表、规则 2.0、CSV 列映射、30/60 天预测、续签管家、真机验收、性能门禁与色盲调色板",
        "CI 全绿并产出 v7.4.0 未签名 IPA（含 Watch 伴侣 App 与 Watch Widgets 扩展），新增 UI 100% 加英文、本地化棘轮门禁生效",
        "v7.5：iOS 27 兼容验收、本地 AI 周报/月报与 5 类异常提醒、备份 14 份/30 天轮换、双机同步自检、Siri 与控制中心 2.0、无障碍巡检",
        "CI（Xcode 27 / iphoneos27 SDK）全绿并产出 v7.5.0 未签名 IPA，自动化测试累计 284 项，新增 UI 100% 中英双语"
    ]

    static func gates(data: LedgerData, backupsCount: Int, settings: LedgerSettings, privacyEnabled: Bool = false,
                      stabilityPassed: Bool = false, now: Date = Date()) -> [ReleaseGateV7] {
        let recentKey = DateKey.key(from: DateKey.addDays(-30, to: now))
        let hasRecentTx = data.transactions.contains { $0.date >= recentKey }
        return [
            ReleaseGateV7(id: "structure", title: "账户与分类结构完整", detail: "\(data.accounts.count) 个账户 · \(data.categories.count) 个分类", passed: !data.accounts.isEmpty && !data.categories.isEmpty, isRequired: true),
            ReleaseGateV7(id: "real", title: "已脱离示例账本", detail: settings.isSample ? "仍是示例账本，可在「我的」清空示例" : "正在使用真实账本", passed: !settings.isSample, isRequired: true),
            ReleaseGateV7(id: "budget", title: "已设置月度总预算", detail: settings.totalBudget > 0 ? "当前预算 \(Money.symbol(settings.totalBudget))" : "预算为 0，预算提醒不会触发", passed: settings.totalBudget > 0, isRequired: true),
            ReleaseGateV7(id: "backup", title: "至少 1 份本地备份", detail: backupsCount > 0 ? "已有 \(backupsCount) 份自动备份" : "去数据安全中心点一次「立即备份」", passed: backupsCount > 0, isRequired: true),
            ReleaseGateV7(id: "stability", title: "稳定性门禁通过", detail: stabilityPassed ? "12 步冒烟与数据完整性检查通过" : "打开「零闪退 2.0」检查修复项", passed: stabilityPassed, isRequired: true),
            ReleaseGateV7(id: "recent", title: "最近 30 天有记账", detail: hasRecentTx ? "近 30 天有真实流水，统计与 AI 已激活" : "近 30 天没有流水，建议记一笔验证", passed: hasRecentTx, isRequired: false),
            ReleaseGateV7(id: "privacy", title: "隐私保护已开启", detail: (settings.faceIDLock || privacyEnabled) ? "已开启 Face ID 或隐私保险箱" : "建议在隐私保险箱 2.0 开启保护", passed: settings.faceIDLock || privacyEnabled, isRequired: false)
        ]
    }

    static func gateSummary(_ gates: [ReleaseGateV7]) -> String {
        let required = gates.filter(\.isRequired)
        let passedRequired = required.filter(\.passed).count
        let passedAll = gates.filter(\.passed).count
        if passedRequired == required.count {
            return "必选门禁 \(passedRequired)/\(required.count) 全部通过，体验项 \(passedAll)/\(gates.count) 已点亮，可以发布 🚀"
        }
        return "必选门禁 \(passedRequired)/\(required.count) 通过，还有 \(required.count - passedRequired) 项待完成；全部项目前 \(passedAll)/\(gates.count)。"
    }

    static let changelog: [String] = [
        "v7.5.0 · iOS 27 工程收官 × 细节体验",
        "iOS 27 兼容验收 2.0：运行时 / SDK 审计、兼容评分、真机 P0 清单与分享报告；系统生态新增 Siri 周报 / 异常提醒与控制中心按钮",
        "本地 AI 周报 / 月报 2.0 与 5 类异常消费提醒；备份加密轮换 14 份 / 30 天与 90 天密码轮换；WebDAV / CloudKit 双机自检与合并幂等验证",
        "无障碍巡检 2.0、Swift 6 并发审计、工程拆分清单、本地化迁移工具与 App Store 物料 2.0；自动化测试累计 284 项",
        "v7.4.0 · 生活体验 × 质量收口",
        "记一笔 2.0：四则运算金额表达式、连续记账、智能分类记忆与触感反馈；搜索 2.0 保存筛选与自然语言解析",
        "体验与质量中心：可交互图表 / 规则引擎 2.0 / CSV 列映射导入预览与整批撤销 / 30 与 60 天账单日历预测",
        "续签管家 2.0 本地通知、真机 P0 验收清单与可分享报告、性能门禁与崩溃恢复演练、色盲友好调色板",
        "v7.3.0 · 工程收官 · 数据健壮性与生态质量",
        "数据模型自定义 Codable：旧版备份缺字段 / Watch 快照旧载荷均可安全回落默认值，升级幂等",
        "数据健康检查与一键修复：重复账户 / 分类、异常预算、超长备注、未来 schema、损坏备份与写入失败回滚",
        "性能中心新增 10 万笔极限压测、诊断日志脱敏导出、粗体文字与高对比度无障碍增强",
        "26 条按钮级 XCUITest 覆盖 13 个业务中心、数据健康、极限压测、粗体开关与英文页签；CI 增加静态门禁与覆盖率报告",
        "v7.2.0 · 生态补全 · Watch 小组件与无障碍",
        "新增 LedgerWatchWidgets 表盘小组件扩展：预算环与今日可花两种 complication，随 Watch App 自动嵌入",
        "重写 10 条按钮级 XCUITest：覆盖记一笔、编辑删除、重置/清空、快速记账、搜索、预算、分类、备份导入校验与降低透明度",
        "新增 17 项 v7.2 工程回归测试与 10,000 笔数据压测（TagEngine / Search / 债务 / 存钱 / 订阅 / 旅行 / 分享 / 备份 / 迁移 / 门禁）",
        "无障碍增强：降低透明度开关 + 系统 Reduce Transparency 联动、减弱动效、44pt 最小点击区、图标按钮读屏标签",
        "深链新增 search / budgetview / performance5，Profile / Categories / Budget / Bills / Add 等关键控件补齐 accessibilityIdentifier",
        "v7.1.0 · 质量完善 · 真机级 UI 自动化",
        "新增 XCUITest：真实点击数字键盘保存账单、重启持久化、重置示例、一键清空并验证空白保留",
        "Apple Watch 伴侣 App 正式嵌入 iOS 包（Watch/LedgerWatch.app），主界面 + 手表端同步链路补齐",
        "无障碍标识与 Debug UI 测试重置钩子接入，自动化覆盖 163 项单元/回归 + 3 项 UI 交互",
        "v7.0.0 · AI 原生 · 长期可用",
        "新增对账中心 2.0：自动去重、退款冲销、转账识别、缺失补录",
        "本地 AI 财务助手 4.0：月报、问答、语音多笔，iOS 26+ 可用 Apple 智能增强",
        "报销票据档案 2.0、12 个月预测 2.0、订阅雷达 2.0、场景账本 2.0、数据自由 2.0",
        "年度消费故事 2.0 与财务小课堂 2.0，新增 v7 小组件与深链入口",
        "稳定性零闪退 2.0、隐私保险箱 2.0，自动化测试累计 110 项"
    ]
}

