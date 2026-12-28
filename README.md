# Ledger · 原生 iOS 记账 App（Xcode 工程：XiaoManLedger）· v7.5.0

「小得盈满」——原生 iPhone 记账 App。SwiftUI + SwiftData 全量重写，液态玻璃（Liquid Glass）设计语言，白 → 冰蓝渐变底板，只做 iPhone 竖屏，兼容 **iOS 18 → iOS 27**（iOS 26 / 27 自动启用系统原生 Liquid Glass 材质）。

> 历史版本说明保留在下方；最新工程状态以本节 v7.5.0 与 `Docs/v7.5-发布说明与验收.md` 为准。

---

### v7.5 新增：iOS 27 工程收官 × 细节体验（兼容验收 · 本地 AI 2.0 · 备份轮换 · 同步自检 · 284 项自动化）

| 工程 | 落地内容 | 主要文件 |
| --- | --- | --- |
| iOS 27 兼容验收 2.0 | 实时读取系统版本与 `DTSDKName`，展示 iOS 27 原生 Liquid Glass / 兼容模式、最低系统与条件化框架、账本 schema、备份状态；3 项真机 P0 可手动确认并生成可分享报告 | `Core/V75Engineering.swift`、`Features/Hub/V75/V75FeatureViews.swift` |
| 本地 AI 周报 / 月报 2.0 | 近 7 天与月度叙事、收入 / 支出 / 结余 / 储蓄率、最大分类、上期环比、可复制分享报告；全部设备本地计算 | `Core/V75Engineering.swift`、`Features/Hub/V75/V75FeatureViews.swift` |
| 异常消费提醒 2.0 | 大额单笔、同日同额疑似重复、分类支出飙升 / 新增、小额高频、预算燃烧过快 5 类检测，最多展示 6 条并支持本地通知 | `Core/V75Engineering.swift`、`Features/Hub/V75/V75FeatureViews.swift` |
| 备份加密轮换 2.0 | 保留最近 14 份 / 30 天、最新一份永不清理、按策略清理并统计可释放空间、90 天导出密码轮换提醒与一键备份 | `Core/V75Engineering.swift`、`Features/Hub/V75/V75FeatureViews.swift` |
| 双机同步自检 | 加密信封编解码往返、双向合并幂等、WebDAV HTTPS / iCloud 登录状态 / 最近 7 天同步记录自动巡检，另含双机真机互灌 4 步验证清单 | `Core/V75Engineering.swift`、`Features/Hub/V75/V75SystemViews.swift` |
| 系统生态 2.0 | 新增 Siri / 快捷指令 `WeeklyCoachVoiceIntent`、`AnomalyAlertIntent`、`OpenV75StudioIntent`，控制中心新增「本地 AI 周报」按钮 `LedgerV75CoachControl` | `Intents/LedgerIntents.swift`、`XiaoManWidgets/LedgerV75Widgets.swift` |
| 无障碍巡检 2.0 | 超大动态字体示例、VoiceOver 标签、44pt 点击区、降低透明度 / 减弱动效实时状态与真机巡检清单 | `Core/V75Engineering.swift`、`Features/Hub/V75/V75SystemViews.swift` |
| 工程健康与并发 | `SWIFT_STRICT_CONCURRENCY = complete` 全 14 个配置启用；新增严格并发审计（0 处 `@unchecked Sendable` / `nonisolated(unsafe)`）、无障碍巡检与工程健康脚本；v7.5 新模块全部 ≤ 800 行 | `Scripts/concurrency_audit_v75.py`、`Scripts/a11y_audit_v75.py`、`Scripts/engineering_report_v75.py` |
| 本地化迁移 2.0 | 新界面 104 条文案全部补齐英文（String Catalog 637 → 741 条）；新增旧硬编码导出 / 合并 / 基线收缩工具，棘轮门禁新增未收录保持 0 | `Resources/Localizable.xcstrings`、`Scripts/localization_migrate_v75.py` |
| 测试、CI 与物料 | 新增 30 项 v7.5 回归测试，累计 284 项自动化（257 单元/回归 + 27 XCUITest）；CI 增加 3 个审计步骤与 `v75` 深链冒烟，产物升级 v7.5 / `iphoneos27`；补齐 App Store 截图脚本、更新文案与验收清单 | `XiaoManTests/V75RegressionTests.swift`、`.github/workflows/ios-acceptance.yml`、`Docs/v7.5-*` |

> 版本：`7.5.0 (750)`。边界：CI 已升级到 `xcode-27` runner（Xcode 27.3 / iOS 27 SDK / iOS 27.2 模拟器），本轮 v7.5 构建与测试结果以 GitHub Actions 实跑为准；当前未连接 iPhone，Sideloadly 真机安装、iOS 27 真机视觉回归与双机真机互灌需连接设备后完成；旧页面 1,352 条硬编码中文已提供迁移队列与批量合并工具，尚未全量人工翻译。

---

### v7.4 新增：生活体验 × 质量收口（记一笔 2.0 · 体验与质量中心 · 27 条 UI 自动化 · 254 项自动化）

| 工程 | 落地内容 | 主要文件 |
| --- | --- | --- |
| 记一笔 2.0 | 金额支持四则运算表达式（`12+8`、`35-6`、`12×3`、`100÷4`）、连续记账不关闭面板、同备注 / 相似备注 / 同账户智能分类记忆、运算符行与触感反馈 | `Core/V74Engineering.swift`、`Core/TxDraft.swift`、`Features/Add/AddTransactionSheet.swift` |
| 搜索 2.0 | 分类 + 账户组合筛选、保存常用筛选（最多 12 条）、自然语言一句话解析（今天 / 上月 / 收入 / 金额区间 / #标签） | `Features/Hub/SearchView.swift`、`Core/TagsSearch.swift` |
| 体验与质量中心 7.4 | 续签管家 2.0（7 天倒计时 + 到期前 2/1/0 天本地通知）、真机验收中心（4 项自动 + 8 项 P0 清单 + 可分享报告）、可交互柱状图（点按看当日明细 + 环比同比 + 分类排行）、规则引擎 2.0（关键词 / 正则 / 金额 / 账户 / 星期 / 优先级 + 沙盒预演 + 撤销）、CSV 列映射导入预览与整批撤销、30/60 天账单日历与现金流预测、性能门禁与崩溃演练、色盲友好调色板 | `Features/Hub/V74/V74StudioView.swift`、`Features/Hub/V74/V74FeatureViews.swift`、`Core/V74Engineering.swift` |
| 本地化棘轮门禁 | 新增界面文案 101 条全部补齐英文，String Catalog 536 → 637 条且 100% 含英文；`localization_audit.py` 冻结 1,367 条旧页面基线，任何新增未收录文案直接失败 | `Resources/Localizable.xcstrings`、`Scripts/localization_audit.py`、`Scripts/localization_baseline_v74.json` |
| 测试与 CI | 新增 24 项 v7.4 单元/回归 + 1 条 XCUITest，累计 254 项自动化（227 单元/回归 + 27 UI）；CI 版本、产物名与深链冒烟更新到 v7.4 / `v74` | `XiaoManTests/V74RegressionTests.swift`、`XiaoManUITests/XiaoManUITests.swift`、`.github/workflows/ios-acceptance.yml` |

> 版本：`7.4.0 (740)`。边界：iOS 27 兼容为条件化代码 + iOS 26.x 模拟器回归，尚无 iOS 27 运行时真机实测；当前未连接 iPhone，Sideloadly 真机安装与 7 天续签需连接设备后执行；旧页面 1,367 条硬编码中文仍按冻结基线分批迁移。

---

### v7.3 新增：工程收官（数据健壮性 · 26 条 UI 自动化 · 228+ 项测试 · 本地化与合规）

| 工程 | 落地内容 | 主要文件 |
| --- | --- | --- |
| 数据模型与升级兼容 | 账户 / 分类 / 流水 / 目标 / 定期规则 / 账本与 Watch 快照全部自定义 `Codable`，缺字段安全回落默认值；旧备份、截断/篡改文件、损坏 Watch 载荷均被安全处理，升级幂等 | `Core/Domain.swift`、`Core/V73Engineering.swift`、`Core/WatchSnapshot.swift`、`WatchApp/LedgerWatchWidgets/WatchWidgetPayload.swift` |
| 数据健康与写入回滚 | 数据健康检查 / 一键修复覆盖重复账户分类、预算异常、超长备注、未来 schema；`saveTransaction` 与 `importJSON` 磁盘失败自动回滚并保留原账本 | `Data/LedgerStore.swift`、`Features/Hub/V5/PerformanceCenterV5View.swift` |
| 性能与无障碍 | 性能中心新增 10 万笔极限压测、导出诊断日志自动脱敏邮箱/手机号/卡号/金额、粗体文字开关、高对比度玻璃卡片描边 | `Core/V73Engineering.swift`、`Core/PerformanceV5.swift`、`DesignSystem/Glass.swift`、`App/XiaoManLedgerApp.swift` |
| 测试与 CI 门禁 | 22 项 v7.3 单元/回归 + XCUITest 扩至 26 条；CI 增加静态工程门禁（版本/plist/本地化/Swift 语法/Core 冒烟）、3 个新深链冒烟与 v7.3 产物校验 | `XiaoManTests/V73RegressionTests.swift`、`XiaoManUITests/XiaoManUITests.swift`、`Scripts/check.sh`、`.github/workflows/ios-acceptance.yml` |
| 本地化与文档 | String Catalog 536 条全部含英文翻译；新增上架/备案/App Privacy 材料与 iOS 27 兼容审计文档 | `Resources/Localizable.xcstrings`、`Docs/上架与合规材料-v7.3.md`、`Docs/iOS27兼容审计-v7.3.md` |

> 版本：`7.3.0 (730)`。边界：iOS 27 兼容为条件化代码 + iOS 26.x 模拟器回归，尚无 iOS 27 运行时真机实测；当前未连接 iPhone，Sideloadly 真机安装与 7 天续签需连接设备后执行。

---

### v7.2 新增：生态补全（Watch 表盘小组件 · 10 条按钮级 UI 自动化 · 17 项工程回归 + 1 万笔压测 · 无障碍增强）

| 工程 | 落地内容 | 主要文件 |
| --- | --- | --- |
| Watch 表盘小组件扩展 | 新增 `LedgerWatchWidgets` watchOS App Extension target（`com.xiaoman.ledger.watchkitapp.widget`），预算环 + 今日可花两种 complication；由 `LedgerWatch` 通过 Embed Watch Extensions 嵌入，扩展使用无 WatchConnectivity 依赖的最小 `WatchSnapshot` 读取器（App Group 优先、标准 UserDefaults 回退） | `XiaoManLedger.xcodeproj/project.pbxproj`、`Config/WatchWidgetInfo.plist`、`WatchApp/LedgerWatchWidgets/`、`WatchApp/LedgerWatch/WatchPayload.swift` |
| 按钮级 UI 自动化 10 条 | XCUITest 由 3 条扩至 10 条：记一笔并重启持久化、编辑+删除后重启、重置示例数据+一键清空、标签页切换、快速记账示例、搜索新建流水、修改月度预算、新增分类、非法备份导入校验、降低透明度开关持久化 | `XiaoManUITests/XiaoManUITests.swift` 及各 View 新增 `accessibilityIdentifier` |
| 工程回归 + 压测 | 新增 `V72RegressionTests` 17 项：标签/搜索筛选、单遍聚合、10,000 笔压测（≤3000ms 门槛）、诊断日志封顶、债务雪球/雪崩、存钱挑战、订阅历史与年度账单、家庭 2.0、旅行外币、离线分享防篡改、AES-256-GCM 备份、自动备份轮转、本地化、Watch 快照兼容、迁移预览、报销与发布门禁 | `XiaoManTests/V72RegressionTests.swift` |
| 无障碍与体验 | `GlassBackground` 联动系统 Reduce Transparency 与 App 内开关（降透明度时切实色白底+浅蓝描边）；按钮风格读取 Reduce Motion 取消缩放动画；图标按钮 44pt 最小热区 + 本地化 VoiceOver 标签；体验中心新增「降低透明度」开关 | `DesignSystem/Glass.swift`、`App/XiaoManLedgerApp.swift`、`Core/PerformanceV5.swift`、`Features/Hub/V5/PerformanceCenterV5View.swift` |
| 深链与入口 | 新增 `xiaoman://search`、`xiaoman://budgetview`、`xiaoman://performance5` 三个直达深链并接入全量冒烟 | `App/RootView.swift`、`.github/workflows/ios-acceptance.yml` |
| 续期管家增强 | `LedgerRenewal.ps1` 新增 `-VerifyOnly` 一键校验 IPA（主 App / Share / Widgets / Watch / Watch 表盘小组件）、SHA256 + UUID/版本/日期记录到 `%LOCALAPPDATA%\LedgerRenewal\history.jsonl`、安装前强校验、到期前 48 小时 Windows 通知提醒、默认下载 v7.2.0 artifact | `Tools/LedgerRenewal.ps1` |
| 上架 / TestFlight 合规审计 | 新增可选路线审计：账号硬门槛、隐私清单/权限、App Review 规则、中国区 App 备案、TestFlight 步骤与当前阻塞项 | `Docs/上架与TestFlight合规审计-v7.2.md` |

> 版本：`7.2.0 (720)`（历史）。边界：iOS 27 仅有条件化代码兼容与 iOS 26.x 模拟器回归，真机 Watch 小组件签名与展示待连接 iPhone 后实测；免费 Apple ID 不支持 TestFlight / App Store 上传，审计文档已给出切换付费账号后的完整路线。

---

### v3.8 新增：12 项生态工程（同步 3.0 · 备份体检 2.0 · 自然语言记账 2.0 · 提醒中心 · 预算 4.0 · 规则 3.0 · 报告 3.0 · 场景账本 · 自动锁定）

| 工程 | 落地内容 | 主要文件 |
| --- | --- | --- |
| 同步 Schema 3.0 | 云信封新增借还款、分期、汇率覆盖、汇率历史、债务规划元数据；取已还更多一方 / paidMonths 较大值 / 远端汇率优先；旧 schema 1/2 自动升级到 3；同步页显示覆盖摘要 | `Core/SyncBundle.swift`、`Core/SyncV3.swift`、`Core/LedgerMerge.swift`、`Features/Hub/SyncCenterView.swift` |
| 安全备份 2.0 + 迁移恢复演练 | 完整归档 `BackupArchive`（formatVersion / createdAt / appVersion / deviceName / FNV-1a 校验和 / SyncBundle）；`BackupInspector` 识别 encrypted / archive / syncBundle / legacyLedger 并给问题列表；数据审计与一键修复；恢复最近健康自动备份；迁移演练；CSV 2.0 多列；加密导出改为完整归档 | `Core/BackupV3.swift`、`Features/Hub/V38Pages.swift`、`Data/LedgerStore.swift` |
| 完整双语 2.0 | `LedgerLocale` 统一货币 / 百分比 / 日期 / 相对日期格式化（中英），`Localizable.xcstrings` 扩至 483 条全英文翻译，v3.8 新页面全部覆盖 | `Core/LocalizationPlus.swift`、`Resources/Localizable.xcstrings` |
| 自然语言记账 2.0 | 中文数字（三十五块五）、多句分号/换行批量解析、N 天前、显式分类与账户、收入识别、置信说明；整批入账 + 右上角一键撤销 | `Core/SmartEntry.swift`、`Features/Hub/V38Pages.swift`（`SmartEntryV38View`） |
| 周期账单与提醒中心 | `BillRadarEngine` 自动发现周/双周/月/季/年周期账单并一键转周期规则；统一提醒流覆盖借还款到期、周期记账、预算风险、存钱目标、涨价；本地通知接入提醒中心 | `Core/BillRadar.swift`、`Services/NotificationScheduler.swift` |
| 预算 4.0 | 按当前节奏预测月底支出、每天可花、超支风险分级、分类预测、存钱目标节奏、债务月供与剩余、建议提示 | `Core/BudgetForecast.swift`、`Features/Hub/BudgetPlanView.swift` |
| 自动规则 3.0 | 规则优先级上移/下移、只读沙盒试运行、批量应用到历史、幂等且可撤销 | `Core/RuleEngineV3.swift`、`Features/Hub/RulesCenterView.swift` |
| 报告 3.0 | 商户榜（归并商户名 / 份额 / 均单 / 主分类）、环比与同比、年度亮点、可复制年度分享文案 | `Core/ReportV3.swift`、`Features/Report/ReportStudioView.swift` |
| 多场景账本 | 日常 / 旅行 / 装修 / 项目 / 报销 5 套模板，自动生成专属分类、账户、月预算与提示 | `Core/SceneBooks.swift`、`Features/Hub/BookShelfView.swift` |
| 可访问性与性能 2.0 | `LedgerIndex` 预聚合索引（10 万笔构建约 25ms）；`AutoLockPolicy` 0/30/60/300 秒后台自动锁定；设置页可调 | `Core/LedgerIndex.swift`、`Core/LockPolicy.swift`、`App/RootView.swift`、`Features/Profile/ProfileView.swift` |
| 测试与自动验收 | `InsightsV38Tests` / `PerformanceV38Tests`；`Scripts/CoreBench` 10 万笔压力基准；`Scripts/acceptance_sim.sh` + `.github/workflows/ios-acceptance.yml` 自动编译、单测、启动截图 | `XiaoManTests/`、`Scripts/`、`.github/workflows/` |
| 文档与页面 | 本 README、`ARCHITECTURE.md` 第 19 章、`Docs/v3.8功能与验收.md`、落地页与隐私政策升 v3.8 | `Docs/`、`../Ledger-landing.html`、`../Ledger-privacy.html` |

> 诚实边界：以上全部代码在 Linux 上用 `swiftc -parse` 全量检查、Core + Store 通过类型检查（Store 用临时桩补齐 Linux 缺失的 SwiftData/UI 类型）、CoreSmoke v3.8 与 10 万笔基准实跑通过；**Mac/Xcode 编译、模拟器运行、真机与签名未在本环境执行**，已给出可一键运行的自动验收脚本与 GitHub Actions。

---

### v3.7 新增：13 项生态工程（订阅 2.0 · 还款规划 · 家庭榜单 · 问问小账 · 行情/汇率 2.0 · 控制中心 2.0 · 英文化 · 提审套件）

| 工程 | 落地内容 | 主要文件 |
| --- | --- | --- |
| 订阅 2.0 | 价格历史时间线、年度订阅账单日历（已扣 + 预测）、下次扣款倒计时、1–12 人家庭分摊 | `Core/SubscriptionPlus.swift`、`Features/Hub/SubscriptionPlusSection.swift` |
| 债务 2.0 | 雪球 / 雪崩还款规划、预计还清月份与利息、到期日 / 逾期提醒、利率与最低还款设置 | `Core/DebtPlanner.swift`、`Features/Hub/DebtPlannerSection.swift`、`DebtView.swift` |
| 家庭 2.0 增补 | 家庭贡献排行榜、家庭月报（可分享）、成员垫付 / 待分摊统计 | `Core/FamilyLeaderboard.swift`、`Features/Hub/FamilyBoardSection.swift` |
| 自然语言查账 | 离线解析 今天/昨天/本周/上周/本月/上月/今年/近 N 天 + 分类、Top 分类、最大一笔、笔数、结余、预算、净资产、关键词搜索 | `Core/NaturalQuery.swift`、`Features/Hub/QueryCenterView.swift` |
| 行情 2.0 | 批量粘贴「代码=价格」更新持仓；支持 `=` / `,` / 空格分隔与跳过未匹配；持仓新增外币币种并自动折人民币 | `Core/AssetQuotes.swift`、`Features/Assets/InvestmentView.swift`、`Core/Investments.swift` |
| 汇率 2.0 | 汇率历史快照（180 天滚动）、较首次记录涨跌百分比、手动记录按钮 | `Core/AssetQuotes.swift`、`Features/Hub/CurrencyView.swift`、`Core/FXHistory`（并入 AssetQuotes） |
| 控制中心 / 小组件 / Siri 2.0 | 新增「问问小账」桌面小组件；控制中心新增记一笔 / 现金流 / 问问小账 / 年度预算 / 报告工作室；独立 AppIntent：记收入、问问小账、最近要还谁钱、打开问问小账（不占 10 个 Shortcut 名额） | `XiaoManWidgets/LedgerWidgetsPlus.swift`、`Intents/LedgerIntents.swift`、`App/RootView.swift` |
| 英文化 | `Localizable.xcstrings` 401 条核心 UI（全部 384 条短控件 100% 英文）；Info.plist 声明 `zh-Hans` + `en`；内置 L10n 扩充到 119 条 | `XiaoManLedger/Resources/Localizable.xcstrings`、`Core/L10n.swift`、`Config/Info.plist` |
| 测试与基准 | `InsightsV37Tests`（5 组 XCTest）+ `PerformanceV37Tests`（1 万笔 4 组 measure）+ `Scripts/CoreBench` 实跑 | `XiaoManTests/InsightsV37Tests.swift`、`PerformanceV37Tests.swift`、`Scripts/core_bench.sh` |
| 提审与真机手册 | App Store 英文元数据 / 截图顺序 / 审核备注 / 隐私标签；Mac 编译、免费与付费签名、双机实测、Watch / UI Test target 接入步骤 | `Docs/AppStore提审包.md`、`Docs/Mac真机验收与双机测试.md` |

**Linux 无法执行的 3 项已改为可勾选手册**：Mac + Xcode 真机编译验收、真机双机实测、免费 / 付费双签名验证。原生 CKShare（需付费 Developer + iCloud 容器）未默认接入，以保护免费 Apple ID 侧载；家庭 2.0 用 6 位共享码 + AES-256 加密信封，原生 CKShare 评估与手动开启步骤见 `Docs/Mac真机验收与双机测试.md` 与 `Docs/iCloud同步.md`。

---

## 1. 一眼看懂能做什么

| 模块 | 能力 |
| --- | --- |
| 首页 | 蓝色玻璃 Hero 卡片（本月支出 / 收入 / 结余）、预算进度环、Ledger 洞察、存钱目标胶囊、净资产卡、最近账单、示例数据一键清空 |
| 账单 | 按月切换、全部 / 支出 / 收入 / 转账 / 存钱筛选、按日分组、点击编辑、左滑删除（存钱流水会禁止普通删除并给出原因） |
| 记一笔 | 自研数字键盘（+ − × ÷ 连续运算）、支出 / 收入 / 转账三段切换、分类九宫格、账户胶囊、日期、备注、编辑与删除 |
| 一句话记账 | 输入「午饭 25 微信」→ 自动解析金额、分类、账户、日期，确认即入账（QuickParser，纯离线） |
| 统计 | 环形分类占比（Swift Charts `SectorMark`）、近 6 月收支趋势（`AreaMark` + `LineMark`）、本月每日支出、Ledger 洞察列表 |
| 月报长图 | `ImageRenderer` 渲染 375pt×3x 月报海报，`ShareLink` 直接分享到微信 / 相册 |
| 资产 | 净资产卡、账户列表、账户详情流水、转账、新增 / 编辑 / 删除账户；存钱罐（🐷）独立于可用资产 |
| 存钱目标 | 目标进度环、存入 / 取回（选账户）、完成庆祝动效、到期提醒标签、编辑 / 删除（删除目标自动退回存钱罐余额） |
| 预算 | 总预算与分类预算、剩余与日均可用、超支警示、分类预算增删 |
| 分类 / 周期记账 | 18 个默认分类的图标 / 颜色 / 月预算管理；房租、话费、会员等周期规则自动补记到当月 |
| 我的 | 昵称、外观（跟随系统 / 浅色 / 深色）、**提醒与安全**（每日提醒 + 时间、灵动岛实时预算、Face ID 应用锁）、JSON / CSV 导出分享、**AES-256 加密导出 `.lgb`**、备份导入（支持加密备份口令解密）、重置示例、清空全部、关于 |
| 智能导入（v3.0） | 「我的 → 智能导入账单」：导入微信支付 / 支付宝官方 CSV 账单（自动识别格式与编码、跳过退款/关闭/不计收支、按支付方式匹配账户、按商品/交易对方关键词猜分类、二次导入自动去重）；或选支付截图走 **Vision 本地 OCR** 提取金额生成待确认流水 |
| 交互式统计（v3.0） | 每日支出柱状图支持点选某天查看金额；洞察新增「预计本月支出」预测；新增**年度账单**海报（12 个月收支、TOP5 分类、最大单笔，3x 渲染分享） |
| 灵动岛 / 锁屏实时预算（v3.0） | ActivityKit Live Activity：灵动岛展开态显示本月已花 / 剩余 / 日均可用 / 预算进度条，锁屏卡片同步；App 数据一变动即刷新 |
| 交互式小组件 & 控制中心（v3.0） | 小号 / 中号小组件新增 AppIntent 按钮「＋记一笔」与快捷金额「¥15」，无需打开 App 即可带金额直达记账面板；控制中心新增「Ledger 记一笔」按钮 |
| 通知提醒（v3.0） | 本地通知：每日记账提醒（可选时间）、存钱目标到期前一天 10:00、周期规则当天 09:00、预算用至 90% / 超支即时提醒（每月一次） |
| 加密与安全（v3.0） | Face ID / Touch ID 应用锁（回前台自动锁、系统密码回退）；备份 AES-256-GCM 加密（随机盐 + SHA-256 密钥派生，`.lgb` 文件） |
| 小组件 | WidgetKit 4 种形态：小号、中号（含预算条 + 分类 + 快捷记账按钮）、锁屏矩形、锁屏圆形；点击深链回 App |
| Siri / 快捷指令 | AppIntents「记一笔」：说「用 Ledger 记一笔 25 块午饭」即可入账，带 3 个 App Shortcut |
| 深链 | `xiaoman://add`、`xiaoman://quick`、`xiaoman://bills`、`xiaoman://stats`、`xiaoman://me` |

### v3.6 新增：11 项工程全量落地（资产 2.0 · 规则引擎 · 家庭 2.0 · 数据搬家 · 预算 3.0 · 趣味 2.0）

| 模块 | 能力 |
| --- | --- |
| 资产与负债 2.0 | 新增 `NetWorthView`：净资产 Hero、资产构成条、6 / 12 月净资产柱状趋势、**信用卡体检**（额度利用率、最低还款、预计月息、只还最低的还清月数 / 健康度）；新增 `InvestmentTradesView` 记录买入 / 卖出 / 分红 / 费用，自动算已实现收益、未实现浮盈、分红、手续费与总回报率，存本机 `InvestmentTrades.json` 并入同步信封 |
| 自动规则引擎 2.0 | `RulesCenterView`：按商户关键词 / 金额区间 / 分类 / 账户匹配**支出**，自动改分类 / 改账户 / 追加 `#标签`，规则可开关、编辑、删除，存 `AutomationRules.json`；新记支出与导入流水自动生效；**退款配对**（同额、同账户、30 天内、退款关键词 + 商户相似度置信度）；**订阅涨价提醒**（同商户 15–45 天连续两笔上涨 ≥¥1 且 ≥5%） |
| 家庭账本 2.0 | `FamilyCenterView`：管理员 / 成人 / 青少年 / 只读 4 种角色、成员头像与颜色、共同存钱目标、共同月预算；AA 记录支持新增 / 结清 / 删除，自动算成员余额与**最少转账建议**；数据存本机 `Family.json`，并入同步信封并随家庭共享码加密同步 |
| 录入 2.0 | 新增 **Share Extension**（target `XiaoManShare`，bundle `com.xiaoman.ledger.share`）：在相册 / 微信 / 支付宝分享截图 → 写入剪贴板 → `xiaoman://scan?clipboard=1` 打开 App 自动 OCR；新增 4 个 AppIntents（打开报告工作室 / 自动规则 / 净资产 / 年度预算），App Shortcut 共 10 个；深链新增 `xiaoman://report`、`xiaoman://rules`、`xiaoman://networth`、`xiaoman://budgetplan` |
| 数据搬家中心 | `DataMigrationView`：支持钱迹 / 一木记账 / iCost / 随手记 / 通用 CSV，自动识别来源、解析带引号 CSV、自动列映射（可手动改）、日期多格式与金额解析；预检列出可导入 / 跳过行 / 错误行，导入自动去重，支持**一键撤销上次导入**（本次会话内有效） |
| 预算与报表 2.0 | `BudgetPlanView` 年度总预算 + 季度预算 + 家庭共同月预算 + 分类年度上限，展示年 / 季 / 月进度与「按过去 12 月推荐年度预算」，存 `BudgetPlan.json`；`ReportStudioView` + `ReportPDFService` 生成 A4 PDF 月报（概要 / 预算 / 分类 Top5 / 洞察 / 投资摘要），`WeeklyDigestPoster` 用 `ImageRenderer` 3x 生成本周摘要长图，均可系统分享 |
| 小鲸鱼趣味 2.0 | `WhaleShopView` **鱼干商店**：6 件限定配饰（魔法礼帽 🎩 / 降噪耳机 🎧 / 蝴蝶结 🎀 / 向日葵 🌻 / 小火箭 🚀 / 钻石皇冠 💎，18–52 鱼干），用可花鱼干购买、不改等级累计值，买完可在衣柜直接戴上 / 取下 |
| 趣味入口扩容 | 趣味中心从 25 项扩到 **33 项**，新增净资产、投资交易、自动规则、家庭账本、数据搬家、年度预算、报告工作室、鱼干商店 8 个入口；资产页 / 投资页 / 同步中心 / 衣柜均有直达入口 |
| App Store 上架与工程化 | 版本 **3.6.0 (360)**；Xcode 工程 4 个 target（App / Widget / Tests / Share）；新增 `Docs/AppStore上架清单.md`、`Docs/英文文案.md`；GitHub Actions 与 `verify_xcode.sh` 覆盖 Share Extension 嵌入检查；`SwiftUI` 页面全部走动态字型与 VoiceOver 标签；`PrivacyInfo.xcprivacy` 声明 UserDefaults CA92.1、无追踪、无数据收集 |
| 边界说明（v3.6 当时） | 仍坚持**免费 Apple ID 侧载优先**：Share Extension 无需付费账号；原生 CKShare 系统共享面板、控制中心 ControlWidget、家庭排行榜、完整英文 UI 本地化与 UI Test target 在 v3.6 尚未实现。→ 其中控制中心、家庭排行榜、英文核心控件已由 v3.7 落地；CKShare / Watch target / UI Test target 见上方 v3.7 边界说明 |

### v3.2 新增：主题皮肤、小鲸鱼养成与趣味成就生态

| 模块 | 能力 |
| --- | --- |
| 主题皮肤商店 | 8 套皮肤（糖果蓝 🐳 / 抹茶奶绿 🍵 / 蜜桃汽水 🍑 / 柠檬苏打 🍋 / 丁香梦境 🔮 / 草莓牛奶 🍓 / 海盐苏打 🌊 / 蒸汽波 🌴），一键切换后全局色板、白蓝渐变底板、光斑、Hero 渐变、卡片色全部实时变化；选择持久化，使用过的主题数计入隐藏成就 |
| 小鲸鱼养成 | 每新增一笔流水 +1 小鱼干（示例数据首同步不奖励）；每天可花 3 鱼干投喂一次，累计成长值 Lv.1→Lv.7（记账小鲸鱼 → 金库大鲸鱼 → 传说中的鲸神）；6 款配饰（棒球帽 / 墨镜 / 围巾 / 皇冠 / 奖牌 / 光环）按等级解锁佩戴；连续记账自动打卡（最佳连续天数）；摸头 10 条俏皮台词；首页 / 小鲸鱼页双入口 |
| 成就徽章墙 | 22 枚徽章（记账笔数、连续天数、预算守护、多账本、AA、分期、外币、标签、目标、贴纸、年度账本、投喂、省钱达人，其中 3 枚隐藏彩蛋：0.01 元账单 / 备注「暴富」/ 连续 100 天），带进度条与详情弹层，解锁即发小鱼干 |
| 每日小任务 | 3 个日常任务：今天记一笔 +2 鱼干、给账单加点料（贴纸 / 心情）+2 鱼干、看看数据（打开统计页）+1 鱼干，每日重置、可领奖 |
| 账单贴纸 & 心情打卡 | 12 枚贴纸（🍜🧋🍰🎁🚌💄🎮📚🏠🐳✨🌧️）+ 8 种心情（满足 / 超开心 / 踏实 / 剁手快感 / 肉疼 / 有点气 / 纠结 / 无感）；记一笔面板直接选，账单列表角标 + 心情前缀展示；不改 SwiftData 表结构，独立存 `Application Support/Ledger/Decorations.json` |
| 海报模板 2.0 | 营销截图 / 月报海报支持 5 套模板：玻璃经典 / 杂志封面 / 波普漫画 / 收银小票 / 游戏结算（VICTORY），同一份真实账单渲染 6 张不同风格长图 |
| 小鲸鱼小组件 | 新增 `LedgerWhaleWidget`：小号 / 中号 / 锁屏圆形 / 锁屏矩形 / 锁屏单行，显示小鲸鱼等级、连续天数、鱼干、今日是否已喂、每日箴言与预算条，点按直达首页 |
| 动效与触感 | 撒糖粒子 `ConfettiBurstView`、金额滚动 `RollingNumberText`、液体波浪进度环 `LiquidProgressRing`、记账 / 解锁成就 / 领任务全局庆祝弹层 `CelebrationOverlay`；触感反馈 + 本地系统音效（成功 / 金币 / 双触，可在代码开关 `xm.sound.enabled`） |
| 每日冷知识 & 节日彩蛋 | 20 条省钱冷知识按日期轮换；元旦 / 情人节 / 儿童节 / 国庆 / 双 11 / 平安夜 / 圣诞 7 个节日自动显示渐变横幅；每月一条随机小彩蛋（月报页固定展示） |
| 消费人格测试 | 根据真实账单分析为 11 种人格（神秘新星 / 奶茶鉴赏家 / 精致剁手党 / 自律投资家 / 快乐玩家 / 小吃货 / 干饭艺术家 / 城市漫游者 / 居家生活家 / 大气派 / 均衡小管家），展示 3 条特征、成分条与小鲸鱼建议，可一键渲染 1320×2340 人格海报并分享保存 |
| 导入成功反馈 | CSV / OCR 截图导入成功后自动触感 + 庆祝弹层，同步任务进度与小鲸鱼奖励 |
| 工程化 | `XiaoManTests/InsightsV32Tests.swift` 8 组单测；CoreSmoke 追加 v3.2 断言；版本 3.2.0 (320) |

### v3.5 新增：对标全网竞品的 5 项重点工程 + 综合优点升级

| 模块 | 能力 |
| --- | --- |
| iCloud / CloudKit 私有同步 | 新增 `CloudSyncManager` + `SyncBundle`：拉取云端 → 与本机合并 → 回传；流水按 id 去重、同 id 取较新，投资按 updatedAt 合并；回前台立即同步、记一笔后 2.5 秒防抖自动上传；设置页可手动双向同步 / 只上传。默认不接入 iCloud entitlement，保护免费 Apple ID 侧载签名；开启步骤见 `Docs/iCloud同步.md` |
| 家庭共享账本 | 6 位共享码（去掉 0/O/1/I）作为 AES-256-GCM 口令，把「账本 + 投资」信封加密后存入 CloudKit 公共库 `family-<共享码哈希>`；成员点「同步共享账本」即可拉取 → 合并 → 回传，云端只有密文；适合情侣 / 家庭异步共同记账 |
| 投资资产模块 | 新增 `Core/Investments.swift`、`InvestmentView`、`InvestmentEditorSheet`：基金 / 股票 / 定期存款 / 其他；基金股票按份额×现价、定期按本金×年化×实际天数计单利（到期停止增长）；总市值 / 成本 / 浮盈 / 收益率、资产配置条、到期进度；数据存本机 `Investments.json`，并入同步信封 |
| 快捷指令 / 剪贴板截图自动记账 | 智能导入页新增「读取剪贴板截图」与快捷指令 4 步引导；`xiaoman://scan?clipboard=1` 进入后自动 Vision OCR → 金额候选 → 确认入账；新增 `OpenScanImportIntent`（App Shortcut 共 6 个），免费 Apple ID 可用，不依赖分享扩展 |
| 真机 / TestFlight 工程 | 新增 `Scripts/verify_xcode.sh`（Xcode 版本 → 静态体检 → 模拟器编译 → 单测 → 未签名 IPA）；`fastlane` 新增 `beta` lane（不改仓库版本号，`xcargs` 临时递增 build 上传 TestFlight）；`Docs/iCloud同步.md`、`Docs/真机验收清单.md` 升 v3.5 |
| 同步中心 | 趣味中心 / 资产页入口：☁️ 云同步与家庭账本；iCloud 不可用时给出明确原因并引导「附近设备合并 / 加密传输」兜底，不崩溃 |
| 竞品优点综合 | 保留已有的现金流日历、订阅体检、50-30-20 信封预算、互动月报、3D 小鲸鱼、语音记账、PDF 账单、多账本、AA / 分期 / 报销 / 存钱挑战、小组件 / 灵动岛 / Siri；补齐竞品最强的「云同步、家庭共享、投资资产、截图自动记账」四块拼图，并坚持无广告、无注册、离线优先 |
| 工程化 | `Core/Investments.swift` + `Core/SyncBundle.swift` + `Services/CloudSyncManager.swift`；`LedgerStore` 新增 `investments / revision / saveInvestment / deleteInvestment / makeSyncBundle / mergeRemoteBundle`；`InsightsV35Tests.swift` 6 组单测；`check.sh` 升级到 3.5.0 (350) 并校验可选 iCloud entitlements 文件；版本 3.5.0 (350) |

### v3.4 新增：14 项工程全量落地（现金流 · 预算 2.0 · 3D 小鲸鱼 · 多设备合并）

| 模块 | 能力 |
| --- | --- |
| 现金流日历 | 未来 14 / 30 / 60 天周期扣款 + 分期账单时间线，按日分组；首页式「今天能放心花」卡：本月预算 − 已花 − 计划支出 = 还可用，再按剩余天数算日均 |
| 订阅体检 | `SubscriptionDetector` 从历史流水自动发现「金额相近、每月一次、连续 ≥3 次」的隐藏订阅，一键加入周期记账；订阅健康分按订阅占月收入分档（≤5% 96 分 … >35% 30 分） |
| 预算 2.0 | 50-30-20 月收入自动分配（必要 / 想要 / 储蓄）+ 分类信封预算 + 上月正结余滚存 `Envelopes.json` + 超支调拨建议 |
| 语音记账 | 一句话记账页新增 🎙️ 麦克风按钮：系统 Speech 中文识别（支持时强制设备端离线）实时把说的话填进输入框，再走本地 `QuickParser` 解析；新增麦克风 / 语音识别权限说明 |
| 银行 / 信用卡 PDF 与 OCR 结构化 | PDFKit 提取文字 → `BankStatementParser` 逐行按「日期 + 金额」解析；小票 `ReceiptDetails` 识别商户 / 日期 / 时间 / 税额 / 实付；导入确认时自动学习商户分类规则（`xm.merchant.rules`，改过一次分类下次直接沿用） |
| 互动月报 | 5 页横滑翻页月报（封面 / 概览 / 分类 / 洞察 / 人格）+ 极光玻璃 / 手账便签 / 暗夜霓虹 3 套模板，可渲染长图并 ShareLink 分享 |
| 3D 小鲸鱼 | SceneKit 程序化建模：身体、肚皮、摆尾、胸鳍、眼睛高光腮红、微笑、喷水柱、Lv.5 皇冠；呼吸浮动 + 升级弹跳，可拖拽旋转，嵌入小鲸鱼页 |
| 主题编辑器 + 多套图标 | 4 个 ColorPicker 自调白蓝渐变底板 / 主色并即时预览保存；三套备选 App 图标（蜜桃汽水 / 抹茶奶绿 / 星夜深蓝）可在主题页一键切换 |
| Siri / 快捷指令 / 控制中心 | 新增「本月还剩多少预算」只读 Intent 与「打开现金流日历」Intent（App Shortcut 共 5 个）；控制中心新增现金流日历按钮；深链 `xiaoman://cashflow` |
| 本地多设备账本合并 | MultipeerConnectivity 附近设备直连（我方广播 + 发现即邀请，Bonjour `_ledger-merge._tcp`）或选文件合并；按流水 id 去重，同 id 取更新时间较新并记冲突，缺失的账户 / 分类 / 目标 / 周期自动补入 |
| Watch 伴侣增强 | 快照新增小鲸鱼等级 / 连续天数 / 鱼干数量，表盘首页新增 🐳 信息条，旧快照向后兼容；README 补 watchOS target 手动集成说明 |
| 无障碍 / 多语言 | 新页面补 VoiceOver 标签与动态字体；`L10n` 新增现金流 / 预算 2.0 / 互动月报 / 合并 / 语音 / 图标等英文词条 |
| UI 测试 / 质量工程 | 新增 `InsightsV34Tests.swift` 7 组单测；`Scripts/build_unsigned_ipa.sh` 一键出未签名 IPA + `.app.zip`；GitHub Actions 支持 `v*` tag 触发、上传带版本号产物；fastlane 新增 `screenshots` / `release` lane；`check.sh` 断言新权限、备选图标与 3.4.0 (340) |
| 提审物料 | `Docs/发布物料.md`、`Docs/隐私政策.md`、`Docs/真机验收清单.md`、`README / ARCHITECTURE / WatchApp` 全部升级到 v3.4.0 |

### v3.3 新增：把「记账」做成完整生活系统

| 模块 | 能力 |
| --- | --- |
| 灵动岛 / 锁屏小鲸鱼 | Live Activity 状态新增小鲸鱼等级、称号、鱼干、连续记账天数与「今日是否已喂」；灵动岛展开态、紧凑态与锁屏卡片直接显示 🐳，未投喂时可点「🍽️ 投喂」直跳 `xiaoman://mascot?feed=1` 自动喂一次 |
| 存钱挑战 | 365 天存钱、52 周递增、盲盒金额（5–88 元、按日期确定性随机）三种玩法；每日盖章、连续打卡、进度地图、总计；心愿单（如 AirPods）支持快捷金额存入、进度条与完成状态；数据存 `Challenges.json` |
| 截图批量自动记账 | 智能导入页一次最多选 10 张支付截图，逐张 Vision OCR → 文本解析 → 自动合并去重为待确认流水（失败张数单独提示） |
| 年度回顾短片 | 用真实年度数据（总支出 / 12 个月柱状 / 年度之最 / 消费人格）本地渲染 15 秒竖版 720×1280 MP4（H.264，30fps，逐帧 SwiftUI 动画），可预览、分享或保存到相册；不上传任何素材 |
| 消费地图 & 时间轴 | 年度热力日历（12 个月、按日支出深浅着色）、年度消费足迹（有支出天数、最难忘一天）、选中日明细、时光回放自动播放、年度商户 / 备注排行 TOP6 |
| 报销 / 退款管理 | 每笔支出可标记 待报销 🧾 / 已报销 ✅ / 退款中 📮 / 已退款 💰；汇总页显示待报销总额、退款在途、已报销与已退金额，支持筛选、改状态、快速标记最近 30 笔；数据存 `Reimbursements.json` |
| 订阅管家增强 | 年度订阅成本、日均成本、最近扣款倒计时；自动检测周期扣款金额变化生成「涨价 / 降价」提醒；每个订阅提供本地取消 / 降级步骤指南 |
| 真实利率计算器 | 内置 IRR 二分求解：支持「已知每期还款」或「已知总手续费」、也支持按月费率 0.5% / 0.6% / 0.75% / 1.0% 预设换算；同时给出名义年化、真实年化（复利）、月利率与总手续费，真实年化 ≥ 24% 标为高成本警示 |
| 汇率目标提醒 | 每种外币可设「1 外币 ≤ N 元人民币」目标价，展示当前 / 目标 / 达标或还差百分比；打开 App 或回前台自动检查，达标每天最多提醒一次 |
| AA 分账海报 | AA 计算结果一键渲染 440×620pt（3x=1320×1860）白蓝渐变分账海报，含每人应付、账单总额、小费、人数与应收金额，ShareLink 直接发室友 |
| Siri / 快捷指令扩展 | 新增「今天花了多少」Intent（免打开 App，直接读今日支出笔数与总额）与「打开小鲸鱼」Intent；App Shortcut 3 个，短语覆盖记早餐 / 今天花了多少 / 打开小鲸鱼 |
| 隐私进阶 | 「金额隐私遮罩」开关：首页 Hero、统计环形图中心、账单汇总 / 日汇总、所有流水金额统一显示 ¥••••；切到后台或 App 切换器时自动盖上「Ledger 已隐身」幕布；新增「复制脱敏月报」：去掉全部金额与备注，只保留分类占比与人格 |
| 本地加密传输 | 「加密传输」页：口令（≥4 位）→ AES-256-GCM 生成 `.lgb` 文件，隔空投送 / 分享给另一台 iPhone 后可直接选择文件解密预览并导入恢复；普通 JSON 备份也可选择文件导入 |
| 无障碍与动态字体 | `XMFont` 接入 `UIFontMetrics` 动态字体（上限 1.28x 防止破版）；新页面全部补齐 VoiceOver 标签，`TxRow` 合并为单条可朗读摘要 |
| 工程化 | 新增 `InsightsV33Tests.swift` 10 组单测；CoreSmoke 追加 v3.3 断言（挑战 / IRR / 汇率目标 / 隐私 / 报销）；`Info.plist` 增加相册写入权限说明；版本 3.3.0 (330) |

### v3.1 新增：更亮更有趣的「生态」

| 模块 | 能力 |
| --- | --- |
| 视觉改版 | 蓝色整体提亮（主蓝 `#3EA5FF`、天空蓝 `#7AD7FF`），新增薄荷 / 蜜桃 / 柠檬 / 丁香 / 粉 5 组糖果渐变；`AuroraBackground` 加入糖果柔光斑、小气泡与 `sparkle` 点缀；新增超萌玻璃球吉祥物 `MascotOrb` 🐳 与 `FunPill` 标签，首页按时段 / 日期轮换俏皮问候 |
| 趣味中心 | 「我的 → 趣味中心」：9 个糖果色功能卡片 + 当前账本条 + 中英语言切换 |
| 多账本 | 账本架（`Bookshelf.json`）：新建 / 切换 / 编辑（16 图标 × 8 颜色）/ 归档 / 删除，最多 12 本；每本独立流水、账户、预算、目标、周期；新账本从空白开始；旧版账本架自动兼容 |
| 借还款 / AA | 借出 / 借入台账、净应收、部分还款与结清封顶；AA 分账计算器（人数 + 小费比例 + 是否我垫付），一键把别人该还的金额生成借出记录 |
| 分期与订阅 | 把周期支出规则汇总成订阅清单 + 下次扣款倒计时；分期计划（3–36 期）显示已还 / 剩余 / 预计还完月份，「还一期」自动 +1 期并按月供真记一笔支出流水 |
| 标签与全局搜索 | 备注里写 `#聚餐 #AA` 自动成为标签；搜索支持关键词（备注 / 分类 / 账户 / 金额 / 日期 / 币种）+ 标签 + 类型 + 金额区间 + 日期范围 |
| 外币记账 | 13 种货币离线汇率与换算器、手动覆盖汇率（如 `USD=7.25, JPY=0.048`）、记一笔外币消费自动折算人民币入账（备注保留原币 `[USD]`），本月外币消费汇总 |
| CSV 导入 + 自动备份 | 通用 CSV（表头含 日期 / 金额 即可，类型 / 分类 / 账户 / 备注可选）预览后确认导入；每天首次改动自动写 `AutoBackups/Ledger-auto-YYYY-MM-DD.json`，滚动保留 7 天，可一键恢复 |
| 周报与对比 | 本周 7 天柱状 + 本周小结 + 较上周环比；本月 vs 上月收支环比；消费异常小警铃（按当前节奏折算 > 近 3 月均值 1.5 倍）；按 3 月月均给出的分类预算建议，一键采用 |
| 营销截图生成器 | `ImageRenderer` 用真实账本数据渲染 6 张 1320×2868（6.9" 3x）App Store 风格长图：首页主视觉 / 三秒记一笔 / 智能导入 / 数据洞察 / 灵动岛小组件 / 年度账单与隐私，`ShareLink` 逐张分享 |
| Apple Watch 伴侣 | `WatchApp/LedgerWatch/`：watchOS 10+ 源码（预算进度环首页、数字键盘 + 6 分类快速记账、WatchConnectivity 快照下行与离线记账队列、表盘 Circular/Widget 小组件）；iPhone 端 `WatchSyncManager` 已接入（自动推送快照 + 接收手表记账并写入当前账本） |
| 中英双语（部分） | 词表 `Core/L10n.swift`（约 50 条常用文案）+ 底部 5 个 Tab 与趣味中心、语言切换（`@AppStorage("xm.language")`）；其余页面仍为中文硬编码 |
| 工程化 | `XiaoManTests/InsightsV31Tests.swift` 8 组单测；`.swiftlint.yml`；`Scripts/check.sh` 四步体检（语法解析 + Core 冒烟）；WatchApp 独立文件夹不混入主 target；v3.2 起版本 3.2.0 (320) |


示例数据与网页版完全一致：606 笔流水、净资产 ¥4,274.29、2026-12 支出 ¥1,827.89，6 条洞察文案逐字一致。

---

## 2. 目录结构

```
XiaoManLedger/
├── XiaoManLedger.xcodeproj/            # Xcode 工程（objectVersion 77，同步文件夹组）
│   ├── project.pbxproj                 # 4 个 target：App / Widget / Tests / Share
│   └── xcshareddata/xcschemes/XiaoManLedger.xcscheme
├── Config/
│   ├── Info.plist                      # App：竖屏、UIDesignRequiresCompatibility=false（开启 Liquid Glass）、xiaoman:// scheme
│   ├── WidgetInfo.plist                # WidgetKit 扩展
│   └── ShareInfo.plist                 # v3.6 Share Extension（图片 / 文件激活规则）
├── ShareExtension/
│   └── ShareViewController.swift       # v3.6 分享扩展：分享截图 → 剪贴板 → xiaoman://scan?clipboard=1
├── Shared/
│   ├── LedgerShared.swift              # App 与小组件共享：LedgerSnapshot + SnapshotStore + QuickAddBridge（同时编入两个 target）
│   └── LedgerActivity.swift            # 灵动岛 / 锁屏实时活动模型 LedgerActivityAttributes（同时编入两个 target）
├── XiaoManLedger/                      # App target（同步文件夹组，新增文件自动入 target）
│   ├── App/                            # 入口、根 TabView、二级路由、深链
│   ├── Core/                           # 纯 Foundation 领域层（可脱离 UI 单测，已在 Linux 编译实跑）
│   │   ├── Domain.swift                # LedgerData / Tx / LedgerAccount / LedgerCategory / Goal / RecurringRule
│   │   ├── DateKey.swift               # yyyy-MM-dd / yyyy-MM 日历工具
│   │   ├── Defaults.swift              # 默认分类、账户、调色板、goalIcons、示例态
│   │   ├── LedgerMath.swift            # 余额、净资产、月统计、分类切片、趋势、连续记账、洞察、周期补记
│   │   ├── SampleData.swift            # Mulberry32 可复现示例账本（seed 20261227）
│   │   ├── QuickParser.swift           # 一句话记账解析
│   │   ├── BackupCodec.swift           # JSON / CSV 编解码（CSV 带 BOM，Excel 友好）
│   │   ├── BackupCrypto.swift          # v3.0 AES-256-GCM 加密备份（magic "LGB1" + 随机盐 + 5000 轮 SHA-256 派生）
│   │   ├── StatementImport.swift       # v3.0 微信 / 支付宝 CSV 解析 + 账单映射去重 + 小票 OCR 文本解析
│   │   ├── InsightsPlus.swift          # v3.0 支出预测 Forecast、年度账单 YearStats、TrendPoint
│   │   └── TxDraft.swift               # 记账草稿 + 键盘按键规则
│   ├── Data/
│   │   ├── SwiftDataEntities.swift     # 6 张表：Settings / Account / Category / Tx / Goal / Recurring
│   │   ├── LedgerRepository.swift      # Repository 协议 + SwiftData 整库事务写入
│   │   └── LedgerStore.swift           # @Observable @MainActor 唯一状态仓库
│   ├── DesignSystem/
│   │   ├── Theme.swift                 # 颜色令牌、渐变、字体、外观枚举
│   │   ├── Glass.swift                 # Liquid Glass 封装（iOS 26 原生 API + iOS 18-25 回退）
│   │   ├── Components.swift            # 极光底板、玻璃卡、进度条 / 环、分段、月切换、Toast、流水行
│   │   └── SubHeader.swift             # 二级页玻璃页头
│   ├── Features/                       # Home / Bills / Add / Stats / Report / Assets / Budget / Categories / Recurring / Goals / Profile / Import
│   │   ├── Import/StatementImportView.swift      # 智能导入：账单文件 / 截图 OCR 双模式
│   │   ├── Profile/AppLockView.swift             # 应用锁遮罩
│   │   ├── Profile/EncryptedBackupSheet.swift    # 加密导出备份
│   │   └── Report/YearlyReport.swift             # 年度账单海报 + 渲染 + 分享面板
│   ├── Services/                       # v3.0+（v3.6 新增 ReportPDFService.swift）
│   │   ├── AppLock.swift               # Face ID / Touch ID 应用锁管理器
│   │   ├── NotificationScheduler.swift # 每日 / 目标到期 / 周期 / 预算 90% 本地通知
│   │   ├── LedgerLiveActivityManager.swift # 灵动岛实时预算启停与刷新
│   │   └── ReceiptOCRService.swift     # Vision 本地 OCR
│   ├── Intents/LedgerIntents.swift     # AppIntents：AddExpenseIntent + AppShortcutsProvider
│   └── Resources/                      # Assets.xcassets（AppIcon 1024 单尺寸、AccentColor）+ PrivacyInfo.xcprivacy
├── XiaoManWidgets/
│   ├── XiaoManWidgets.swift            # WidgetKit：small / medium / accessoryRectangular / accessoryCircular
│   ├── LedgerWidgetsPlus.swift         # v3.0 QuickAddIntent 交互按钮、ControlWidget、Live Activity 灵动岛/锁屏界面
│   └── PrivacyInfo.xcprivacy           # 小组件隐私清单
├── XiaoManTests/
│   ├── LedgerEngineTests.swift         # XCTest：引擎基线 + Store 生命周期（内存 SwiftData）
│   └── InsightsV3Tests.swift           # v3.0：账单解析 / OCR 文本 / 预测 / 年度账单 / 设置兼容 / 加密备份 / 快捷记账桥
├── Scripts/
│   ├── check.sh                        # 无 Mac 也能跑：plist 校验、pbxproj 解析、swiftc -parse、Core 冒烟
│   ├── core_smoke.sh                   # 编译并运行 Core/*.swift + CoreSmoke/main.swift
│   └── CoreSmoke/main.swift            # Core 冒烟测试入口（不依赖 XCTest / Xcode）
├── fastlane/                           # Fastfile（check / build_debug / test / unsigned_ipa）+ Appfile + Gemfile
├── Docs/                               # 发布物料.md（商店文案 / 截图脚本 / TestFlight / 侧载）+ 隐私政策.md
└── .github/workflows/ios.yml           # GitHub Actions：macOS 26 构建 + 单测 + 产出未签名 .ipa Artifact
```

---

## 3. 架构

```
┌─────────────────────────────────────────────────────────────┐
│  Features/*  (SwiftUI Views)           Intents/  WidgetKit  │
│      │ 调用方法、读取 store.xxx               │ 读快照 JSON  │
│      ▼                                        ▼             │
│  LedgerStore (@Observable @MainActor)   Shared/SnapshotStore│
│      │ data: LedgerData（值类型，整体替换）    ▲             │
│      ▼                                        │ publishSnapshot│
│  LedgerRepository 协议 → SwiftDataLedgerRepository (整库事务)│
│      ▲                                        ▲             │
│  Core/* 纯函数：LedgerMath / Defaults / SampleData          │
│                 QuickParser / BackupCodec / TxDraft / DateKey│
└─────────────────────────────────────────────────────────────┘
```

- **单向数据流**：View → `LedgerStore` 方法 → 修改值类型 `LedgerData` → 整库写入 SwiftData → `publishSnapshot()` 写小组件快照 → SwiftUI 自动刷新。
- **Core 零依赖**：不 import SwiftUI / SwiftData，纯 Foundation，可在 Linux 上用 Swift 6.1 工具链编译运行并与 Node 基准逐项对拍。
- **Repository 可替换**：`Protocol LedgerRepository` 允许未来换 CloudKit / SQLite / 内存 Mock；单测用 `ModelConfiguration(isStoredInMemoryOnly: true)`。
- 详细设计见 [ARCHITECTURE.md](ARCHITECTURE.md)。

---

## 4. iOS 18 → iOS 27 兼容策略

| 能力 | iOS 26 / 27 | iOS 18 – 25 回退 |
| --- | --- | --- |
| 玻璃卡片 / 胶囊 / 按钮 | `.glassEffect(_:in:)`、`Glass.regular.tint().interactive()`、`GlassEffectContainer`、`.buttonStyle(.glassProminent / .glass)` | `.ultraThinMaterial` + 白色描边 + 高光内阴影（`FallbackProminentButtonStyle` / `FallbackGlassButtonStyle`） |
| 底部 Tab Bar | 系统原生悬浮 Liquid Glass Tab Bar；`.tabBarMinimizeBehavior(.onScrollDown)` 滚动自动收起 | 系统标准 TabView |
| 版本门控 | 全部用 `#available(iOS 26.0, *)` 包裹，低版本零编译 / 运行风险 | — |
| 外观 | `Info.plist`：`UIDesignRequiresCompatibility=false`（不锁定旧设计） | 自动忽略未知键 |
| 布局 | 只 iPhone（`TARGETED_DEVICE_FAMILY=1`）、仅竖屏、`UIRequiresFullScreen=true` | 同 |

最低部署目标 **iOS 18.0**，使用 **Xcode 26+** 编译（`objectVersion = 77` 的同步文件夹组需要 Xcode 16+，iOS 26 Liquid Glass API 需要 Xcode 26+ 的 SDK）。

---

## 5. 如何构建（免费 Apple ID 即可）

1. 把本目录 `XiaoManLedger/`（含 `XiaoManLedger.xcodeproj`）拷到 Mac，或推送到 GitHub 用 Actions 云构建（见第 7 节）。
2. 用 **Xcode 26 或更新版本** 打开 `XiaoManLedger.xcodeproj`。
3. 选中工程 → target **XiaoManLedger** → *Signing & Capabilities*：
   - 勾选 **Automatically manage signing**，Team 选你自己的 **Personal Team（免费 Apple ID）**；
   - 若提示 Bundle ID 被占用，把 `com.xiaoman.ledger` 改成唯一值（如 `com.<你的名字>.ledger`），**同时**把小组件 target 的 `com.xiaoman.ledger.widget` 改成 `<你的 App ID>.widget`（必须保持前缀一致）。
4. 数据模型容器若因改 Bundle ID 需要迁移，直接删 App 重装即可（开发期无线上数据）。
5. iPhone 用数据线连 Mac → 顶部设备选你的 iPhone → **⌘R** 运行。
6. 首次安装后：iPhone *设置 → 通用 → VPN 与设备管理* 信任你的开发者证书；免费账号签名 7 天到期，重复 ⌘R 即可续签（数据保留在手机本地）。

> 工程**没有**声明任何 entitlement / App Groups，正是为了免费个人 Team 能直接编译通过。
>
> v3.0 起 `Config/Info.plist` 新增 `NSFaceIDUsageDescription`（应用锁）与 `NSSupportsLiveActivities=true`（灵动岛实时预算）；两者都不需要付费账号或额外 capability。

### 小组件

- 小组件 target **XiaoManWidgets** 已通过 *Embed Foundation Extensions* 嵌入 App，长按桌面添加「Ledger」即可看到 4 种形态。
- **免费账号**：无法使用 App Groups，App 写不进共享容器 → 小组件自动回退到内置的示例占位快照（依然好看、可点回 App）。这是刻意设计的降级，不是 bug。
- **付费开发者账号（$99/年）启用真实数据**：
  1. App 与 Widget 两个 target 都加 capability **App Groups** → 勾选 `group.com.xiaoman.ledger`（或你自己的 ID，与 `Shared/LedgerShared.swift` 里 `LedgerShared.appGroupID` 保持一致）；
  2. 给两个 target 各建一个 entitlements 文件写入 `App Groups` 并在 Build Settings 里设置 `CODE_SIGN_ENTITLEMENTS`；
  3. 重新安装，小组件即读取真实月度快照。

### Siri / 快捷指令

- 安装后打开「快捷指令」→ 搜索「Ledger」可见 10 个 App Shortcut（记一笔、今天花了多少、打开小鲸鱼、本月预算、现金流日历、截图记账、报告工作室、自动规则、净资产、年度预算）。
- 也可以对 Siri 说：「用 Ledger 记一笔 25 块午饭」。

---

## 6. 测试

- Xcode 里 **⌘U** 运行 `XiaoManTests`（真机或任意 iPhone 模拟器）。
- `LedgerEngineTests`：示例账本 606 笔 / 各月支出收入 / 各账户余额 / 净资产 4274.29 / 洞察文案逐字断言；QuickParser；目标与存钱罐不计支出；键盘与备份编解码往返。
- `LedgerStoreTests`（内存 SwiftData）：首次启动种子、清空示例、目标存入→完成→取回→删除退款到默认账户、预算、周期补记、备份导入导出与坏数据拒绝。
- `InsightsV35Tests` / `InsightsV36Tests` / `InsightsV37Tests` / `PerformanceV37Tests`：v3.5 投资 / 同步 / 家庭共享码，v3.6 投资交易 / 信用卡 / 净资产 / 自动规则 / 退款 / 涨价 / 家庭 2.0 / CSV 搬家 / 预算 3.0 / 鱼干商店 / 同步信封 v2，v3.7 订阅 2.0 / 还款规划 / 家庭榜单月报 / 自然语言查账 / 批量行情与多币种 / 汇率历史 + 1 万笔性能基准。
- `InsightsV3Tests`（v3.0）：微信 / 支付宝 CSV 解析（含引号字段、BOM、退款与关闭行跳过）、分类与账户映射、去重、小票 OCR 文本解析、支出预测、年度账单、旧设置 JSON 兼容解码、加密备份往返（CryptoKit）、小组件「记一笔」桥。
- 无 Mac 时可在任意 Linux / macOS 终端跑 `bash Scripts/check.sh`：plist 关键键校验、pbxproj 解析（含 v3.0 版本号与实时活动模型双 target 校验）、全部 Swift 文件 `swiftc -parse`、**编译并运行 Core 冒烟测试**（账单导入 / OCR 文本 / 预测 / 年度账单 / 设置兼容 / 加密备份）。
- `fastlane`：`fastlane check` / `build_debug` / `test` / `unsigned_ipa`；推送到 GitHub 后 Actions 自动构建、跑单测并产出 `Ledger-unsigned.ipa` Artifact。

### 本轮已完成的验证（Linux 环境）

| 验证项 | 结果 |
| --- | --- |
| `SWIFTC=... bash Scripts/check.sh`（plist / xcstrings 483 条 / pbxproj 4 target / 版本 3.8.0 (380)、Share 已嵌入、swiftc -parse、Core 冒烟 v3.8） | **ALL CHECKS PASSED** |
| Swift 6.1 Core 冒烟（v3.7） | 通过：v3.6 全量回归 + 订阅价格历史 / 年度账单 / 扣款日 clamp / 分摊；债务雪球 8 月还清 / 雪崩高息优先 / 到期逾期；家庭榜单与月报；自然语言查账（分类 / 预算 / 搜索 / 净资产）；行情解析与多币种折算；汇率历史去重与涨跌 |
| 1 万笔性能基准（Linux Swift 6.1 -O） | monthStats 0.80ms、expenseSlices 0.79ms、naturalQuery 分类 0.21ms / Top 分类 1.88ms、subscription histories 3.87ms、netWorth trend 5.23ms |
| 全部 `.swift`（App + Widget + Shared + Tests + ShareExtension）`swiftc -parse` | 0 错误 |
| XCTest 源文件 | 新增 `InsightsV36Tests.swift` 并语法解析通过；需在 Mac 上用 `xcodebuild test` 实际运行 |
| AppIcon 1024×1024 | 已生成并目检 |

**诚实声明**：本机是 Linux 云环境，没有 macOS / Xcode / iOS SDK，因此 SwiftUI、UIKit、SwiftData、WidgetKit、AppIntents、Share Extension 部分未做过真实 `xcodebuild` 类型检查与真机运行。工程已按 Xcode 26 SDK 的写法逐文件复核与语法解析；Mac 上先跑 `bash Scripts/verify_xcode.sh`（编译 + 单测 + 未签名 IPA + 检查 `.appex` 嵌入），遇到个别 API 签名差异通常是小修；真机分享扩展唤起与剪贴板授权需实测。

---

## 7. CI（可选）

`.github/workflows/ios.yml`：推到 GitHub 后，Actions 在 `macos-26` runner 上执行：

```
xcodebuild build -project XiaoManLedger.xcodeproj -scheme XiaoManLedger -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
xcodebuild test  -project XiaoManLedger.xcodeproj -scheme XiaoManLedger -destination 'platform=iOS Simulator,name=iPhone 16'
```

没有 Mac 时可以作为「云 Xcode」使用；如需把 `.ipa` 装到自己的免费账号 iPhone，仍需在本地 Mac / 或配置付费证书 + `xcodebuild archive`。

---

## 8. 数据与隐私

- 所有账本数据只存在本机 SwiftData 数据库 + 小组件共享 JSON 快照 + `Application Support/Ledger/*.json`（投资交易 / 家庭 / 自动规则 / 年度预算），无账号、无强制网络请求、无第三方 SDK。
- 备份仅在你主动点击「导出」时生成本地 JSON / CSV 文件（CSV 带 UTF-8 BOM）。

## 9. 版本

- 3.6.0 (360) —— 「资产 2.0 + 规则引擎 + 家庭 2.0 + 数据搬家 + 预算与报告 2.0 + 鱼干商店」：净资产与信用卡体检、投资交易与收益分析、可视化自动规则 / 退款配对 / 涨价提醒、家庭角色与 AA 最少转账、CSV 搬家与撤销、年度 / 季度 / 共同月预算、A4 PDF 月报与周报长图、鱼干商店 6 件配饰、Share Extension（4 target）、4 个新 AppIntent 与深链；`InsightsV36Tests`；版本号 3.6.0 (360)。
- 3.8.0 (380) —— 「同步 Schema 3.0 + 安全备份 2.0 + 完整双语 2.0 + 自然语言记账 2.0 + 提醒中心 + 预算 4.0 + 规则 3.0 + 报告 3.0 + 多场景账本 + 索引与自动锁定 + 自动验收包」：12 项生态工程全部落地，`Localizable.xcstrings` 483 条，`InsightsV38Tests` / `PerformanceV38Tests`，CoreBench 新增 10 万笔基准；版本号 3.8.0 (380)。
- 3.7.0 (370) —— 「订阅 2.0 + 还款规划 2.0 + 家庭贡献榜 + 问问小账 + 行情/汇率 2.0 + 控制中心/小组件 2.0 + 英文核心 UI + 提审套件」：订阅价格历史与年度账单、雪球/雪崩还款计划与到期提醒、离线自然语言查账、批量行情更新与外币持仓折算、汇率历史快照、问问小账小组件与 5 个控制中心按钮、独立 AppIntents、`Localizable.xcstrings` 401 条、`InsightsV37Tests`、1 万笔性能基准；版本号 3.7.0 (370)。
- 3.5.0 (350) —— 「云同步 + 家庭共享 + 投资资产 + 截图自动记账」：CloudKit 私有库双向合并、6 位共享码 AES-256 家庭共享账本、基金 / 股票 / 定期存款估值与资产配置、快捷指令 / 剪贴板截图 OCR 自动记账、同步中心与兜底入口、`InsightsV35Tests`、`verify_xcode.sh` 与 fastlane `beta`；版本号 3.5.0 (350)。
- 3.4.0 (340) —— 「现金流与预算 2.0 + 趣味生态」：未来 30 天现金流日历与放心花、订阅自动发现与健康分、50-30-20 信封预算与结余滚存、互动翻页月报 3 模板、SceneKit 3D 小鲸鱼、主题编辑器 4 色自调 + 三套备选图标、语音记账、PDF 银行账单与商户纠错记忆、附近设备 / 文件账本合并、预算与现金流 Siri / 控制中心、Watch 小鲸鱼快照、`InsightsV34Tests`、未签名 IPA 构建脚本与 CI/fastlane 升级；版本号 3.4.0 (340)。
- 3.3.0 (330) —— 「生活系统大满贯」：灵动岛 / 锁屏小鲸鱼养成与一键投喂、365 天 / 52 周 / 盲盒存钱挑战 + 心愿单、10 张截图批量 OCR 自动记账、15 秒年度回顾竖版短片（本地 AVAssetWriter 渲染 MP4）、年度消费热力地图与时光回放、报销 / 退款四态管理、订阅年度成本 / 涨价提醒 / 取消指南、IRR 真实利率计算器、多币种汇率目标提醒、AA 分账海报、Siri「今天花了多少」与「打开小鲸鱼」、金额隐私遮罩 + 后台隐身幕布 + 脱敏月报、AES-256 `.lgb` 加密隔空传输、动态字体与无障碍补齐；`InsightsV33Tests` 单测；版本号 3.3.0 (330)。
- 3.2.0 (320) —— 「趣味生态」：8 套主题皮肤商店、小鲸鱼养成（Lv.1–Lv.7 + 6 配饰 + 连续打卡 + 投喂）、22 枚成就徽章（含 3 隐藏）+ 3 个每日小任务、账单贴纸与 8 种心情打卡（独立 Decorations.json）、5 套海报模板 2.0、小鲸鱼多形态小组件、撒糖粒子 / 金额滚动 / 液体进度环 / 庆祝弹层 + 触感音效、每日省钱冷知识 + 7 个节日彩蛋、11 种消费人格测试与可分享人格海报；`InsightsV32Tests` 单测；版本号 3.2.0 (320)。
- 3.1.0 (310) —— 「更亮更有趣的生态」：糖果蓝提亮视觉、趣味中心 9 大功能（多账本、借还款 / AA、分期订阅、标签搜索、周报对比、13 种货币离线折算、CSV 导入与自动备份、营销截图生成器、Apple Watch 伴侣源码）、中英双语首批覆盖。
- 3.0.0 (300) —— 「智能全家桶」：智能导入（微信/支付宝 CSV + 截图 OCR）、灵动岛 & 锁屏实时预算（Live Activity）、交互式小组件 + 控制中心「记一笔」、交互式统计（点选每日柱子 / 支出预测 / 年度账单长图）、Face ID 应用锁、AES-256 加密备份、本地通知（每日提醒 / 目标到期 / 周期扣款 / 预算 90% 警告）；fastlane、CI 未签名 IPA、发布物料与隐私政策文档；版本号升至 3.0.0 (300)。
- 2.1.0 (210) —— 品牌更名为 **Ledger**（App 显示名、桌面图标、小组件、Siri 快捷指令短语、月报与备份文件名全量同步）；焕新趣味化 App 图标（眨眼微笑的液态玻璃小钱袋 + ¥ 硬币 + 云朵气泡，白蓝渐变）；新增 App 与小组件两份 `PrivacyInfo.xcprivacy` 隐私清单（声明 UserDefaults CA92.1，无追踪、无数据收集）。
- 2.0.0 (200) —— 原生重写首版：SwiftUI + SwiftData + Liquid Glass + WidgetKit + AppIntents + Charts + 月报长图 + 全套测试。
- 网页版 1.1 —— `../小满账本.html`（历史交付，已上线）。