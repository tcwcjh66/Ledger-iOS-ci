import Foundation

// MARK: - 发布与验收闭环：版本信息 / 更新源检查 / 更新日志

struct UpdateManifest: Codable, Equatable, Sendable {
    var version: String
    var build: Int
    var notes: [String]
    var ipaURL: String?
    var pageURL: String?
    var releasedAt: String?
}

struct ChangelogEntry: Identifiable, Equatable, Sendable {
    var id: String { version }
    var version: String
    var title: String
    var date: String
    var items: [String]
}

enum AppUpdateChecker {
    static let repoURLString = "https://github.com/tcwcjh66/Ledger-iOS"
    static let actionsURLString = "https://github.com/tcwcjh66/Ledger-iOS/actions"

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "6.0.0"
    }

    static var currentBuild: Int {
        Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "600") ?? 600
    }

    static var currentBuildText: String { "\(currentBuild)" }

    /// 版本号比较：a > b 返回 1，相等 0，a < b 返回 -1
    static func compareVersions(_ a: String, _ b: String) -> Int {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        let n = max(pa.count, pb.count)
        for i in 0..<n {
            let x = i < pa.count ? pa[i] : 0
            let y = i < pb.count ? pb[i] : 0
            if x != y { return x > y ? 1 : -1 }
        }
        return 0
    }

    static func isNewer(latest: UpdateManifest, currentVersion: String, currentBuild: Int) -> Bool {
        let c = compareVersions(latest.version, currentVersion)
        if c != 0 { return c > 0 }
        return latest.build > currentBuild
    }

    static func fetchManifest(from url: URL) async throws -> UpdateManifest {
        var req = URLRequest(url: url)
        req.timeoutInterval = 15
        req.setValue("Ledger iOS/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await URLSession.shared.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw NSError(domain: "UpdateChecker", code: 1, userInfo: [NSLocalizedDescriptionKey: "更新源返回异常，请检查地址是否可访问"])
        }
        return try JSONDecoder().decode(UpdateManifest.self, from: data)
    }

    static let changelog: [ChangelogEntry] = [
        ChangelogEntry(version: "6.0.0", title: "全生态成熟 · 十项工程", date: "2026-12-27", items: [
            "智能收单 4.0：小票 / 电子发票解析、商品数量与税额、优惠退款、按比例拆多笔入账",
            "规则引擎 4.0：冲突检测、优先级解释、沙盒重算与应用、一键撤销、商户别名合并、订阅涨价提醒",
            "预算 5.0 + 现金流日历：零基预算、周预算、信封滚存、90 天固定账单日历与每日安全额度",
            "资产全景 2.0：账户 / 信用卡 / 投资 / 借出入统一净值、还款日提醒、分期真实年化与提前还款模拟",
            "财务教练 5.0：目标拆解、周报月报、习惯打卡与场景化财务问答",
            "家庭共享 3.0：角色权限、预算分摊、AA 最少转账、共享账单码与家庭邀请码",
            "系统生态 4.0：灵动岛 / 锁屏 / 控制中心 / Siri / Watch 能力目录与深链一站式入口",
            "主题与动效 2.0：4 套 v6 主题季皮肤（主题总数 12 套）、3 套分享卡片模板、节日彩蛋与主色实验室",
            "数据安全 4.0：备份轮转（保留最近 14 份）、数据体检评分、诊断日志脱敏、密码强度与加密备份",
            "发布与质量 3.0：发布门禁、验收清单、提审素材与 V6.0 回归测试"
        ]),
        ChangelogEntry(version: "5.0.0", title: "全生态跃迁 · AI 管家与 Watch 工程化", date: "2026-12-27", items: [
            "AI 管家 4.0：离线多轮问答、50/30/20 预算生成、下月花销预测、省钱模拟、消费习惯一键学习",
            "自动记账 3.0：微信 / 支付宝 / 银行流水 CSV·TSV 智能解析、预览排除、跨月订阅识别",
            "债务策略 2.0：雪球法 / 雪崩法对比、提前还款模拟、真实年化 APR",
            "家庭共享 2.0：成员贡献榜、角色权限矩阵、共同目标进度、智能分摊结算",
            "年度故事 5.0：5 套主题、7 幕分镜脚本、全屏沉浸自动播放、年度长文分享",
            "报表导出中心：月报 / 年报一键生成 PDF、HTML、CSV(Excel)、JSON 并分享",
            "性能与无障碍：单遍聚合引擎、10,000 笔压力测试、本地诊断日志、大字模式与减弱动效",
            "Apple Watch 真正接入 Xcode 工程：独立 watchOS Target 与 Scheme，CI 同步编译验收",
            "小组件 3.0：中号快捷入口小组件，桌面直达记一笔 / 截图记账 / AI 管家 / 报表导出",
            "质量与发布闭环：PrivacyInfo 隐私清单、V5.0 回归测试、崩溃痕迹本地记录"
        ]),
        ChangelogEntry(version: "4.0.0", title: "生态大成 · 自动记账与旅行模式", date: "2026-12-27", items: [
            "自动记账 2.0：支付截图 OCR 多笔识别、置信度、来源识别与指纹去重",
            "加密 WebDAV 双向同步：坚果云 / Nextcloud / NAS，AES-256-GCM，最近 5 份历史回滚",
            "离线家庭共享：二维码 / AirDrop 加密交换账本，不经过服务器",
            "旅行 / 外币模式：目的地货币、旅行预算环、日均可用、一键记当地货币",
            "本地 AI 3.0：离线财务复盘评分、预算体检、分类异常增长提醒与省钱建议",
            "数据安全 3.0：账本体检、一键修复、加密保险箱、校验与崩溃启动守卫",
            "年度可视化大片：动态柱状图、分类流向、净资产曲线、可导出分享海报",
            "系统级快捷闭环：长按图标快捷菜单、锁屏小组件、更多 Siri 快捷指令",
            "Apple Watch 2.0 源码：今日支出、7 日柱状、备注与收支切换",
            "发布验收闭环：应用内版本页、更新日志、更新源检查与 CI 回归测试"
        ]),
        ChangelogEntry(version: "3.9.0", title: "时间机器与 AI 2.0", date: "2026-12-26", items: [
            "回收站 30 天找回、Spotlight 搜索账单、本地 AI 2.0、首次向导、AR 小鲸鱼、签名续期管家"
        ]),
        ChangelogEntry(version: "3.8.0", title: "液态玻璃与白蓝渐变", date: "2026-12-20", items: [
            "全新白蓝液态玻璃界面、多账本、投资、家庭、查账、控制中心、交互式小组件"
        ])
    ]
}