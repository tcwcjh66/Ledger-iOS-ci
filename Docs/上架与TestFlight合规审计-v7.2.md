# Ledger v7.2.0 上架 / TestFlight 合规审计（可选路线）

> 审计日期：2026-12-28 · 目标版本 7.2.0 (720) · Bundle ID `com.xiaoman.ledger`
> 结论：**技术侧合规项基本就绪；当前唯一硬门槛是没有付费 Apple Developer Program 账号（无法上传 App Store Connect / TestFlight）**。在继续免费 Apple ID + Sideloadly 侧载的前提下，本文件作为将来切换到付费账号时的一次性对照清单。

## 1. 账号与工程硬门槛

| 项目 | 当前状态 | 说明 / 动作 |
| --- | --- | --- |
| Apple Developer Program（$99/年） | ❌ 未开通 | TestFlight 与 App Store 上架的前置条件；免费 Apple ID 无法创建 App Store Connect 记录或上传构建 |
| App Store Connect App 记录 | ❌ 未创建 | 开通后新建 iOS App，Bundle ID `com.xiaoman.ledger`，SKU 自定，主语言简体中文 |
| 签名证书与描述文件 | ⚠️ 仅免费侧载 | 工程现以 `CODE_SIGNING_ALLOWED=NO` 产出未签名 IPA；上架需在 Xcode 用团队证书 Archive，或配 App Store Connect API Key 到 `fastlane/` |
| 版本号 / Build | ✅ 7.2.0 (720) | 所有 target 已统一；每次上传 Build 号必须递增 |
| 最低系统 | ✅ iOS 18+ / watchOS 11+ | 部署目标在 pbxproj；iOS 27 方向通过系统 API 条件化与 Liquid Glass 可用性判断兼容，尚无 iOS 27 SDK 实机实测 |
| 第三方依赖 | ✅ 0 个 | 无 CocoaPods / SPM 包，无统计 / 广告 / 推送 SDK，无 `Package.resolved`、无 `Podfile` |
| 账号体系 | ✅ 不需要 | 纯本地账本，无登录、无第三方登录，不触发 Sign in with Apple 要求；无账号删除要求 |
| 内购 / 订阅 | ✅ 无 | 无付费内容或 IAP；如需变现，后续新增必须走 StoreKit 与 Apple 的 IAP 审核规则 |
| 广告 / 追踪 | ✅ 无 | `PrivacyInfo.xcprivacy` 中 `NSPrivacyTracking=false`，无 `NSPrivacyTrackingDomains`，不触发 ATT |

## 2. 隐私与权限

| 检查项 | 当前证据 | 结论 |
| --- | --- | --- |
| 隐私清单 | `XiaoManLedger/Resources/PrivacyInfo.xcprivacy`，声明 `NSPrivacyAccessAPICategoryUserDefaults` 理由 `CA92.1`，已嵌入 IPA | ✅ 通过 |
| 权限用途文案 | `Config/Info.plist` 含相机、Face ID、相册写入（仅保存分享图）、麦克风、语音识别、本地网络 / Bonjour `_ledger-merge._tcp` 的用途说明 | ✅ 通过 |
| 隐私政策 | `Docs/隐私政策.md` | ✅ 已有；上架时填 URL |
| App Privacy 营养标签 | 数据仅存本地；用户主动导出备份 / WebDAV 同步时数据才离开设备，开发者不收集 | ⚠️ 待填：「Data Not Collected」；如未来接入任何云服务需重报 |
| 用户数据删除 | 我的 → 清空全部数据 / 删除 App 即清除本地数据 | ✅ 满足 |
| 敏感 API | 仅 UserDefaults；未调用系统开机自启、文件时间戳等需额外理由的 API | ✅ 通过 |
| 加密出口合规 | `ITSAppUsesNonExemptEncryption=false`（本地 AES-256 备份仅用于用户自有数据保护，属豁免；HTTPS/系统网络加密除外） | ✅ 通过；上传时按此回答出口合规问卷 |
| 本地通知 / 提醒 | 仅用户主动开启，权限运行时申请 | ✅ 通过 |

## 3. App 审核要点（App Review Guidelines）

| 规则 | 风险点 | 当前结论 / 建议 |
| --- | --- | --- |
| 4.2 最低功能 | 纯记账工具易被质疑同质化 | ✅ Ledger 具备对账、预算、订阅、债务、旅行外币、家庭共享、备份加密、Watch 扩展等完整闭环，审核备注附演示路径 |
| 3.1.2 支付 | 无解锁付费功能、无外部支付引导 | ✅ 通过 |
| 2.1 完整性 | Watch App / Watch Widgets 需真机或模拟器演示正常 | ⚠️ 待真机验证后填写审核备注；免费签名不支持可改为付费签名后验证 |
| 5.1.1 数据收集 | 仅本地存储，无后台上传 | ✅ 通过 |
| 5.1.2 数据使用 | WebDAV 地址与密码由用户自填并存本地钥匙串 / 本地配置 | ✅ 通过；审核备注说明为可选同步 |
| 5.1.5 定位 | 未申请定位权限 | ✅ 通过 |
| 1.2 用户生成内容 | 账本备注 / 分类名为用户自填，仅本地 | ✅ 无公开 UGC 社区，不触发 EULA / 举报机制要求 |
| 5.1.4 儿童 | 非儿童类 App，无第三方分析 / 广告 | ✅ 年龄分级建议 4+ |
| 3D / 增强现实（ARKit 小鲸鱼） | 如使用相机 / 运动传感器需用途文案 | ⚠️ 若 AR 功能调用相机，确认 `NSCameraUsageDescription` 覆盖；无设备降级路径需可在模拟器运行 |

## 4. 中国区上架额外要求

| 项目 | 状态 | 说明 |
| --- | --- | --- |
| 工信部 App 备案 | ❌ 未办理 | 中国大陆区上架必须提供 App 备案号（接入服务商 / 工信部平台办理），个人主体可办但需主体与域名/包信息一致 |
| 软著 / 商标 | 可选 | 备案与品牌保护建议保留软著；App 名称「Ledger」可能重名，上架前在 App Store Connect 预留名称并准备备用名 |
| 数据出境 | ✅ 无 | 无服务器、无境外 SDK；WebDAV 由用户自行配置 |
| 隐私合规双清单 | ✅ 无 SDK | 无第三方 SDK 共享清单；自研收集清单即「不收集」 |

## 5. TestFlight 可选路线步骤（开通付费账号后）

1. 加入 Apple Developer Program（个人 $99/年），在 App Store Connect 新建 App：Bundle ID `com.xiaoman.ledger`，名称建议 `Ledger · 轻记账`，类别「财务」。
2. 为 `XiaoManLedger`、`XiaoManShare`、`XiaoManWidgets`、`LedgerWatch`、`LedgerWatchWidgets` 统一配置 Team 与 Bundle ID，开启 App Group（可选，用来打通 Watch 小组件数据）并配置 watchOS 扩展签名。
3. Xcode → Product → Archive → Organize → Distribute App → TestFlight Internal Testing；等待处理完成（通常 10–30 分钟），填写出口合规（`ITSAppUsesNonExemptEncryption=false`）与「测试信息」。
4. TestFlight 外部测试需通过 Beta App Review：提供审核账号（无需登录）、演示视频或步骤、说明手表端与小组件功能。
5. 正式提审前准备：6.9" / 6.5" iPhone 截图、App 预览视频（可选）、隐私政策 URL、App 隐私标签「Data Not Collected」、中国区 App 备案号、年龄分级 4+。
6. 审核通过后手动发布或定时发布；保留 7.2.0 (720) 的 Git tag 与 IPA SHA256 记录（见 `Tools/LedgerRenewal.ps1 -VerifyOnly`）。

## 6. 当前阻塞与明确未完成项

- ❌ 无付费 Apple Developer Program 账号：**无法**上传 TestFlight 或提交 App Store Connect。
- ❌ iOS 27 SDK / 系统 runtime 尚不可用：兼容性只能依据 iOS 26.x SDK 编译与 iOS 26.x 模拟器回归，待 Xcode 支持后补 iOS 27 模拟器全量回归。
- ⚠️ 真机安装验收（含 Watch App / Watch Widgets 在真机上的签名与展示）因本机 `usbmux` 未发现 iPhone 尚未完成；连接 iPhone 后执行 `Tools/LedgerRenewal.ps1 -VerifyOnly` 与 Sideloadly 真机复测。
- ⚠️ 中国区 App 备案、隐私政策托管 URL、App Store 截图与名称占位需在开通账号后补齐。

## 7. 审计参考

- `Config/Info.plist`（权限文案、出口合规布尔值、Finance 类别、竖屏）
- `XiaoManLedger/Resources/PrivacyInfo.xcprivacy`
- `Docs/隐私政策.md`、`Docs/AppStore上架清单.md`、`Docs/AppStore提审包.md`
- `Tools/LedgerRenewal.ps1`（`-VerifyOnly` 一键校验 v7.2.0 IPA 并写续期记录）