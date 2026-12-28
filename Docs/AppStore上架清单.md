# Ledger v3.7 · App Store 上架前检查清单

> 目标：在 Mac + Xcode 26+ 上跑通一次完整构建与单测后，按本清单逐项勾选；全部完成后即可归档 / TestFlight / 提交审核。免费 Apple ID 侧载不需要 App Store 上架，但本清单同样适用于真机验收。

## 1. 工程与构建

- [ ] `bash Scripts/check.sh` 输出 `ALL CHECKS PASSED`（4 targets、3.6.0 (360)、全部 Swift parse、Core 冒烟）。
- [ ] `bash Scripts/verify_xcode.sh` 通过：模拟器编译 → `InsightsV33–V36` 单测 → 未签名 IPA，并打印 `ok  IPA 已嵌入 XiaoManShare.appex`。
- [ ] Xcode 打开 `XiaoManLedger.xcodeproj`，4 个 target 均可编译：`XiaoManLedger` / `XiaoManWidgets` / `XiaoManTests` / `XiaoManShare`。
- [ ] 若修改 Bundle ID，同步修改：主 App、`XiaoManWidgets`、`XiaoManShare`，保持 Share / Widget 前缀与主 App 一致；更新 `Shared/LedgerShared.swift` 中的 App Group / CloudKit 常量（如启用付费能力）。
- [ ] 默认**不要**给 App target 添加 `CODE_SIGN_ENTITLEMENTS = Config/XiaoManLedger.icloud.entitlements`（保护免费签名路径；付费上架 iCloud 时再按 `Docs/iCloud同步.md` 开启并 Deploy Schema）。
- [ ] Archive 使用 Release 配置，`MARKETING_VERSION = 3.6.0`、`CURRENT_PROJECT_VERSION = 360`，无签名警告 / 缺失图标警告。
- [ ] 若上架 iCloud：在 CloudKit Console 将 `LedgerSnapshot`、`FamilySnapshot` 两个 Record Type **Deploy 到 Production**。

## 2. App Store Connect 元数据

- [ ] App 名称：`Ledger - 极简记账与预算`（≤30 字符；若被占用备选：`Ledger 记账 · 小得盈满`）。
- [ ] 副标题、关键词、推广文本：见 `Docs/发布物料.md` v3.6 段落。
- [ ] 英文元数据（Name / Subtitle / Keywords / Description / What's New / Promotional Text）：见 `Docs/英文文案.md`。
- [ ] 主分类：财务；年龄分级回答全部「无」→ 4+；无 App 内购买；无广告。
- [ ] 隐私政策 URL：填写线上隐私页地址（`Docs/隐私政策.md` v3.6 内容；本地 `Ledger-privacy.html` 发布后获取）。
- [ ] 支持 URL：填写落地页地址（本地 `Ledger-landing.html` 发布后获取）。
- [ ] 版本号 `3.6.0`，版本说明直接复制 `Docs/发布物料.md` 的 v3.6「此版本的新增内容」。

## 3. App 隐私（Nutrition Label）

- [ ] 在 App Store Connect 的「App 隐私」选择 **不收集数据（Data Not Collected）**。
- [ ] 确认未引入第三方统计 / 广告 / 崩溃 SDK（工程只有 Apple 系统框架）。
- [ ] `XiaoManLedger/Resources/PrivacyInfo.xcprivacy` 与 `XiaoManWidgets/PrivacyInfo.xcprivacy` 随包提交；当前声明：
  - `NSPrivacyTracking = false`，无追踪域；
  - `NSPrivacyCollectedDataTypes = []`；
  - 访问的 API：`UserDefaults`（原因 `CA92.1`）。
- [ ] 若后续新增读取文件时间戳 / 磁盘空间 / 活跃键盘等 API，需同步补充 `NSPrivacyAccessedAPITypes` 对应原因码，否则可能收到 ITMS-91053 邮件。
- [ ] 隐私政策文本与 App 内实际行为一致：默认离线、不上传；v3.6 本地新增 `InvestmentTrades.json`、`Family.json`、`AutomationRules.json`、`BudgetPlan.json`；Share Extension 只处理用户分享的单张图片并写入系统剪贴板，由 App 本机 Vision OCR。

## 4. 出口合规与加密

- [ ] `Config/Info.plist` 已设置 `ITSAppUsesNonExemptEncryption = false`：App 使用的 AES-256-GCM（CryptoKit）、SHA-256 属于 Apple 操作系统内置加密，符合出口合规豁免（Category 5 Part 2 Note 4）。
- [ ] App Store Connect 出口合规问卷按实际情况选择「仅使用 Apple 系统内置加密 / 豁免」。

## 5. 权限文案核对（Info.plist）

- [ ] 相机 / 相册 / 相册写入、Face ID、麦克风、语音识别、本地网络（Bonjour `_ledger-merge._tcp`）均有中文用途说明，且与首次触发场景一致。
- [ ] Share Extension 不需要单独申请相册权限（只读取系统分享进来的 `NSItemProvider` 图片）；`UIPasteboard.general.image` 跨扩展写入 App 首次读取可能弹「允许粘贴」，在 `Docs/发布物料.md` / 真机验收中向用户说明属系统隐私行为。
- [ ] 通知权限只在用户打开「每日提醒」等开关时请求，不在冷启动弹窗。

## 6. 截图与预览

- [ ] 6.9" / 6.5" 截图按 `Docs/发布物料.md` v3.6 截图顺序导出 6 张：首页主视觉、净资产+信用卡、自动规则/退款配对、家庭账本 2.0、数据搬家、报告工作室 + 鱼干商店（可选第 7 张预览视频）。
- [ ] 截图只使用示例数据，不出现真实姓名 / 手机号 / 真实账单号。
- [ ] 可录制 15–20 秒预览：记一笔 → 自动规则归类 → 生成 PDF 月报。

## 7. 无障碍与本地化

- [ ] 动态字体：系统字号调到最大，首页 / 记账 / 净资产 / 报告工作室 / 鱼干商店按钮不被截断；`XMFont.scaled` 上限 1.28x。
- [ ] VoiceOver：底部 5 个 Tab、Hub 33 项卡片、鱼干商店购买 / 佩戴按钮、Share Extension 按钮均有可朗读标签。
- [ ] 对比度：白蓝渐变上文字使用深蓝主文本 / 白色 Hero 文本；关闭「增强对比度」时仍可读。
- [ ] 完整英文 UI 本地化未完成（当前只有部分词表 `Core/L10n.swift`）；App Store 主语言选「简体中文」，英文仅提供商店元数据。若主语言填英文，审核可能要求全量英文界面——建议主语言选简体中文。

## 8. 审核备注（App Review Notes）

建议在审核信息中写明：

> Ledger 是纯离线记账 App，默认不注册、无服务器、不收集数据。
> 「智能导入 / 截图记账」使用 Apple Vision 在设备端离线 OCR；Share Extension 仅接收用户主动分享的一张图片写入剪贴板并唤起 App，不会读取其他相册内容。
> iCloud / CloudKit 同步与家庭共享为可选能力，默认不启用；不登录也可使用全部核心记账功能。
> 家庭共享使用 6 位共享码 + AES-256-GCM 加密，仅在用户主动开启付费 iCloud 能力时经 CloudKit 公共库同步密文。

## 9. 提审前回归 smoke（10 分钟）

- [ ] 冷启动 → 首页白蓝渐变正常，无白屏 / 崩溃。
- [ ] 记一笔支出 → 自动规则命中 → 账单与预算更新 → 首页 Hero 刷新。
- [ ] 新建投资交易 → 净资产 / 投资交易 Hero 更新；新建信用卡消费 → 信用卡体检更新。
- [ ] 家庭账本添加成员 + AA 记录 + 结清 → 重开 App 数据仍在。
- [ ] 数据搬家示例 → 预检 → 导入 → 撤销。
- [ ] 报告工作室生成 PDF + 周报长图 → 分享面板可打开。
- [ ] 鱼干商店买一件配饰 → 衣柜佩戴 → 小鲸鱼显示正常。
- [ ] 相册分享截图到 Ledger → 扩展唤起 → OCR 识别页出现金额候选。
- [ ] 深链 `xiaoman://networth` / `xiaoman://report` 正常弹层。
- [ ] 离线模式全部核心功能正常；无网络请求弹窗。

## 10. 审核被拒常见点与应对

| 可能问题 | 应对 |
| --- | --- |
| 5.1.1 隐私权限描述不清 | 核对所有 `NS*UsageDescription` 写明具体用途；Share Extension 不额外申请权限 |
| 5.1.2 数据使用与隐私标签不一致 | 保持「不收集数据」；若开启 CloudKit 同步仍为可选且仅用户 iCloud，不卖给第三方 |
| 2.1 性能 / 崩溃 | 先在真机跑 `verify_xcode.sh` 与第 9 节回归；报告 PDF 大账本生成耗时 < 3 秒 |
| 4.2 最小功能 | 核心记账、预算、资产、报表、导入导出全部离线可用，不依赖登录 |
| 5.2.5 使用第三方框架 | 工程 0 第三方依赖，仅 Apple 系统框架 |
| 2.3 隐藏功能 | 所有入口均在「趣味中心」33 项或页面内可见，无远程开关 |


## 11. v3.7 提审增量（与 `Docs/AppStore提审包.md` 配套）

- 版本 3.8.0 (370)，4 targets：`XiaoManLedger` / `XiaoManWidgets` / `XiaoManTests` / `XiaoManShare`。
- 本地化：`Localizable.xcstrings` 483 条英文核心 UI（384/384 短控件覆盖）；Info.plist 声明 `zh-Hans` + `en`；长说明段落存在中文回退，提审备注已如实说明。
- 新增能力：订阅 2.0、还款规划 2.0、家庭贡献榜 / 月报、问问小账（含 Siri 查账）、批量行情 / 多币种 / 汇率历史、问问小账小组件、控制中心 3 个新控件（连同现金流共 4 个新控件注册）。
- 审核备注：直接使用 `Docs/AppStore提审包.md` 第 5 节英文 Review Notes；如被问到 CKShare / Family Sharing，按第 6 节第 6 条回答。
- 元数据：App Name / Subtitle / Promotional Text / Keywords / Description / What's New 均在 `Docs/AppStore提审包.md`；6 张 6.7" 截图脚本与中英文标题见第 2 节。
- 仍需人工在 Mac 上完成：Xcode 真机编译、XCTest / UI 冒烟、免费签名双机验证；清单见 `Docs/Mac真机验收与双机测试.md`。

---

## v7.5.0 更新（2026-12-28）：iOS 27 构建与验收补强

> 本节取代上方 v7.3 时期“尚无 iOS 27 运行时”的旧结论。

- CI 已从 `macos-15` / `Xcode_26.3.app` 迁移到 `xcode-27` runner，自动选择 Xcode 27.3 与 iOS 27.2 iPhone 模拟器（`SIM_UDID`）；单元测试、XCUITest 与 53 条深链冒烟全部运行在 iOS 27 运行时。
- `Verify IPA` 增加 `DTSDKName` 以 `iphoneos27` 开头、`DTPlatformVersion` 以 `27` 开头的强断言，确保交付 IPA 真正由 Xcode 27 / iOS 27 SDK 构建。
- App 内新增「工程收官 7.5 → iOS 27 验收 2.0」：实时读取系统版本、`DTSDKName`、Liquid Glass 可用性与 schema / 备份状态；3 项物理真机 P0 仍需连接 iPhone 手动勾选，不夸大为已通过。
- 真机、Sideloadly 安装与 7 天续签仍以物理设备连接状态为准。
