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
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "8.0.0"
    }

    static var currentBuild: Int {
        Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "800") ?? 800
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
        ChangelogEntry(version: "8.0.0", title: "七大工程 · 复式内核 × 真本地 AI × 同步 4.0", date: "2026-12-28", items: [
            "复式财务内核 8.0：借贷平衡日记账、试算平衡、资产负债表、账户对账、多币种敞口与汇兑重估、月结与审计日志",
            "全渠道自动记账 3.0：剪贴板 / 分享 / 通知 / 截图 OCR / PDF / CSV / 银行账单统一入口，商户别名归一、模板覆盖与双重去重",
            "真本地 AI 财务总监：Apple Foundation Models 端侧模型 + Tool Calling + 账单证据引用，iOS 18–25 与非 AI 设备自动降级本地规则",
            "同步 4.0：操作日志增量包、删除墓碑、向量时钟、LWW 冲突合并、15 分钟静默调度与 WebDAV / 离线三通道",
            "长期规划与仿真：12–60 个月、6 种情景、FIRE、债务雪崩 / 雪球、保险与应急金缺口、Monte Carlo；系统融合 3.0 与工程现代化，新增 32 项回归测试，累计 316 项自动化；版本升级至 8.0.0 (800)"
        ]),
        ChangelogEntry(version: "7.5.0", title: "iOS 27 工程收官 × 细节体验", date: "2026-12-28", items: [
            "iOS 27 兼容验收 2.0：读取真实运行时与 DTSDKName，Liquid Glass 原生材质、真机 P0 清单与可分享兼容报告",
            "本地 AI 周报 / 月报 2.0：近 7 天与月度叙事、储蓄率、分类占比、上期对比与下一步建议，离线计算不上传",
            "异常消费提醒 2.0：大额单笔、疑似重复、分类支出飙升、小额高频、预算燃烧过快 5 类检测并支持本地通知",
            "备份加密轮换 2.0：保留最近 14 份 / 30 天、最新一份永不清理、90 天密码轮换提醒；双机同步自检与合并幂等验证",
            "系统生态 2.0：Siri 新增「本周花了多少」「异常消费提醒」「打开工程中心」，控制中心新增本地 AI 周报按钮",
            "无障碍巡检 2.0：超大动态字体布局、VoiceOver 标签、44pt 点击区与降低透明度 / 减弱动效状态；新增 30 项回归测试，累计 284 项自动化；版本升级至 7.5.0 (750)"
        ]),
        ChangelogEntry(version: "7.4.0", title: "生活体验 × 质量收口", date: "2026-12-28", items: [
            "记一笔 2.0：支持 12+8 / 35-6 / 12×3 / 100÷4 金额表达式、连续记账不关闭面板、同备注 / 同账户智能分类记忆",
            "搜索 2.0：分类与账户组合筛选、保存常用筛选、一句话解析「上个月 餐饮 大于100」并自动套用条件",
            "体验与质量中心：可交互图表点按看当天明细、规则引擎 2.0、CSV 列映射导入预览与整批撤销、30/60 天账单日历预测",
            "续签管家 2.0：7 天倒计时与到期前 2/1/0 天本地通知；真机验收中心生成可分享报告；性能门禁与崩溃恢复演练；色盲友好调色板",
            "新增 24 项 v7.4 单元/回归测试与 1 条 XCUITest，累计 254 项自动化；版本升级至 7.4.0 (740)"
        ]),
        ChangelogEntry(version: "7.3.0", title: "工程收官 · 数据健壮性与生态质量", date: "2026-12-28", items: [
            "数据模型自定义 Codable：旧版备份缺字段、Watch 旧快照自动回落默认值，损坏/截断/篡改备份全部拒绝",
            "性能中心新增数据健康检查与一键修复、10 万笔极限压测、诊断日志脱敏导出、粗体文字与高对比度开关",
            "磁盘写入失败时新增/编辑流水自动回滚；导入失败保留原账本；Localizable.xcstrings 536 条全部英文覆盖",
            "按钮级 XCUITest 扩到 26 条：13 个业务中心、数据健康、10 万压测、粗体开关与英文页签；累计 229 项自动化",
            "CI 增加静态工程门禁（版本/plist/本地化/Swift 语法/Core 冒烟），版本升级至 7.3.0 (730)"
        ]),
        ChangelogEntry(version: "7.2.0", title: "生态补全 · Watch 小组件与无障碍", date: "2026-12-28", items: [
            "新增 Apple Watch 表盘小组件扩展（LedgerWatchWidgets）：预算环与今日可花 complication，随 Watch 自动安装",
            "按钮级 XCUITest 从 3 条扩到 10 条：记一笔/重启持久化、编辑删除、重置示例、一键清空、快速记账、搜索、预算、分类、导入校验、降低透明度",
            "新增 17 项 v7.2 工程回归测试与 10,000 笔聚合压测，覆盖标签搜索、债务策略、存钱挑战、订阅智库、家庭 2.0、旅行外币、离线分享、AES 备份、迁移预览与发布门禁",
            "无障碍增强：降低透明度开关联动系统 Reduce Transparency、Reduce Motion 关闭缩放动画、44pt 最小点击热区、图标按钮本地化读屏标签",
            "新深链 search / budgetview / performance5；版本升级至 7.2.0 (720)，继续兼容 iOS 18–27 与 Liquid Glass"
        ]),
        ChangelogEntry(version: "7.1.0", title: "质量完善 · UI 自动化与 Watch 合体", date: "2026-12-27", items: [
            "新增 XCUITest 按钮级真实交互：数字键盘记一笔、保存后首页金额更新、杀进程重启仍保留",
            "重置示例数据 / 清空全部数据全链路 UI 自动化，清空后重启仍为空白账本",
            "Apple Watch 独立 App 正式嵌入 iOS 安装包（Watch/LedgerWatch.app），支持预算进度与手表快速记账",
            "关键控件补充无障碍标识，修复后全量 163 项单元/回归测试与 3 项 UI 测试通过",
            "版本升级至 7.1.0 (710)，兼容 iOS 18–27，继续采用 Liquid Glass"
        ]),
        ChangelogEntry(version: "7.0.0", title: "AI 原生 · 长期可用", date: "2026-12-27", items: [
            "对账中心 2.0：微信 / 支付宝 / 银行账单自动匹配、去重、退款冲销、转账识别与缺失一键补录",
            "本地 AI 财务助手 4.0：月度叙事、场景问答、语音多笔草稿，iOS 26+ 可选 Apple 智能端侧增强",
            "报销与票据档案 2.0：发票税号 / 票号识别、重复拦截、票据归档、报销单 PDF 与到账流转",
            "12 个月预测与压力测试 2.0：基准 / 收入中断 / 大额支出 / 利率上升情景、财务健康体检与 FIRE 进度",
            "订阅与固定支出雷达 2.0：到期提醒、涨价识别、闲置与试用跟踪、取消步骤清单",
            "场景账本模板 2.0：旅行 / 装修 / 婚礼 / 社团 / 副业 / 班级活动，成员垫付均摊与结项报告",
            "数据自由 2.0：支付宝 / 微信 / 记帐 / 一木 / iCost / 随手记 / 鲨鱼导入，标准 .ledger 与多表 CSV 导出、版本化快照对比",
            "Apple Watch 独立端 3.0 + 小组件 4.0：锁屏今日可花、主屏速览、StandBy、控制中心对账入口与 Watch 今日可花 complication",
            "年度消费故事 2.0 与财务小课堂 2.0：消费人格、年度徽章、故事卡与 30 秒课程测验打卡",
            "隐私保险箱 2.0 + 无障碍、稳定性零闪退 2.0、发布门禁与累计 110 项自动化回归测试"
        ]),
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