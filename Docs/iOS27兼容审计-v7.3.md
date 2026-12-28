# Ledger v7.3.0 · iOS 27 兼容审计

审计日期：2026-12-28
适用范围：`com.xiaoman.ledger` 主 App、`XiaoManWidgets` 小组件、`XiaoManShare` 分享扩展、`LedgerWatch` 手表 App、`LedgerWatchWidgets` 表盘小组件。

## 1. 结论摘要

| 项目 | 状态 |
| --- | --- |
| 最低部署目标 | iOS 18.0（iPhone 竖屏、无 iPad 目标） |
| 当前编译 SDK | Xcode 26.3 / iOS 26.x SDK（CI macOS-15） |
| iOS 26 兼容 | 已通过模拟器回归与 Liquid Glass 条件分支验证 |
| iOS 27 兼容 | **代码级条件兼容**：所有新材质/API 使用 `#available(iOS 26.0, *)` 守卫，未使用废弃 API，未锁定 `UIDesignRequiresCompatibility`；**尚缺 iOS 27 运行时实测**（当前环境无法安装 iOS 27 runtime / 真机） |
| 构建产物 | `Ledger-iOS-v7.3.0-unsigned.ipa`，含主 App + 2 扩展 + Watch App + Watch Widgets |

## 2. API 与行为审计

### 2.1 液态玻璃与视觉降级

- `DesignSystem/Glass.swift` 中 `GlassBackground`、`GlassPrimaryButton`、`GlassSecondaryButton`、`GlassGroup` 等全部以 `if #available(iOS 26.0, *)` 包裹 `glassEffect(_:in:)`、`Glass.regular`、`GlassEffectContainer`。
- 当系统开启「降低透明度」、「增强对比度」或 App 内无障碍开关打开时，玻璃退化为白底 + 浅蓝/深蓝描边实色卡片，避免 iOS 27 新材质对比度变化导致文字不可读。
- 未调用任何 iOS 26 beta 专属私有 API；`Color(hex:)`、`AuroraBackground` 等自绘背景不依赖系统版本。
- `App/XiaoManLedgerApp.swift` 中 `A11yRootView` 注入 `\.legibilityWeight` 粗体环境值与系统动态字体 modifier；iOS 27 上系统仍按标准 SwiftUI Environment 传递。

### 2.2 版本判断与降级保护

- `Core/ReleaseV7.swift` 版本元数据为 `7.3.0 (730)`，`Core/V73Engineering.swift` 中 `schema.future` 检查会拦截来自更新 schema 的账本，避免旧版本打开新数据时覆盖。
- `Services/AppUpdateChecker.swift` 版本比较按语义化段位逐段比较，不依赖系统版本字符串格式。
- Watch 同步载荷 `WatchSnapshot` 同时兼容旧字段缺失与 `{}` 空对象；iOS 27 即使调整 WatchConnectivity 后台唤醒策略，载荷解码不会崩溃。

### 2.3 系统能力与权限

| 能力 | 使用方式 | iOS 27 风险 | 缓解 |
| --- | --- | --- | --- |
| 本地通知 / 灵动岛 | `ActivityKit`、`UNUserNotificationCenter` | 未使用已废弃通知 API | 失败仅本地提示，不崩溃 |
| Face ID | `LocalAuthentication` | 无 | 失败回退密码/跳过 |
| 相册 / 相机 / OCR | `PhotosUI` + `Vision` | 系统权限文案不变 | 本地处理，不上传 |
| 语音记账 | `Speech` / `AVAudioEngine`（如可用） | 可能要求新权限声明 | 已有 `NSMicrophoneUsageDescription` / `NSSpeechRecognitionUsageDescription`；不可用则回退文本 |
| 本地网络 | Bonjour `_ledger-merge._tcp` | 无 | 已有 `NSLocalNetworkUsageDescription` |
| 小组件 / Watch | WidgetKit、WatchConnectivity | 无 | 旧载荷兼容解码 + 兜底默认值 |
| 文件导出 | `.fileExporter` / UIDocumentPicker | 无 | 失败保留原账本 |
| OpenURL 深链 | 自定义 scheme `xiaoman://` | 无 | 未识别路由安全回首页 |

### 2.4 工程配置审计

- `project.pbxproj`：14 个 Build Configuration 全部 `MARKETING_VERSION = 7.3.0`、`CURRENT_PROJECT_VERSION = 730`；`IPHONEOS_DEPLOYMENT_TARGET = 18.0`；无 `UIDesignRequiresCompatibility` 或旧版 SDK 强制开关。
- `Config/Info.plist` 使用 `$(MARKETING_VERSION)` / `$(CURRENT_PROJECT_VERSION)`，声明竖屏方向与全部隐私用途；`CFBundleLocalizations = [zh-Hans, en]`。
- `PrivacyInfo.xcprivacy` 已随包嵌入；所有扩展 Info.plist 与主 App 版本一致。
- 零第三方依赖（无 SPM / CocoaPods / Carthage），避免 iOS 27 上第三方二进制 SDK 未更新导致的链接或运行时风险。

## 3. 当前无法完成项与补测清单

当前环境没有 iOS 27 模拟器运行时（Xcode 26.3 仅带 iOS 26.x），也不能连接真机。待条件具备时按以下顺序补测：

1. 安装 iOS 27 SDK / 模拟器，执行 `bash Scripts/check.sh` 与 `xcodebuild test`（全部单元/回归 + 26 条 XCUITest）。
2. 真机覆盖安装 v7.3.0：验证从 v3.8 / v7.2 旧版升级后账本、旧版备份恢复、Watch 载荷刷新。
3. 视觉验收：白 → 冰蓝渐变、Liquid Glass 卡片、底部 Tab 收起/展开、粗体文字、高对比度、降低透明度。
4. 系统能力回归：Face ID 应用锁、通知/灵动岛、截图 OCR、语音记账、本地网络合并、Watch 配对同步与表盘小组件。
5. 7 天免费签名续签：到期前用 `Tools/LedgerRenewal.ps1 -VerifyOnly` 校验新 IPA，再通过 Sideloadly 覆盖安装并确认数据保留。

> 上述未执行项已在交付说明中列为阻塞/待实测，不将“代码级兼容”表述为“真机已通过”。
---

## v7.5.0 更新（2026-12-28）：iOS 27 构建与验收补强

> 本节取代上方 v7.3 时期“尚无 iOS 27 运行时”的旧结论。

- CI 已从 `macos-15` / `Xcode_26.3.app` 迁移到 `xcode-27` runner，自动选择 Xcode 27.3 与 iOS 27.2 iPhone 模拟器（`SIM_UDID`）；单元测试、XCUITest 与 53 条深链冒烟全部运行在 iOS 27 运行时。
- `Verify IPA` 增加 `DTSDKName` 以 `iphoneos27` 开头、`DTPlatformVersion` 以 `27` 开头的强断言，确保交付 IPA 真正由 Xcode 27 / iOS 27 SDK 构建。
- App 内新增「工程收官 7.5 → iOS 27 验收 2.0」：实时读取系统版本、`DTSDKName`、Liquid Glass 可用性与 schema / 备份状态；3 项物理真机 P0 仍需连接 iPhone 手动勾选，不夸大为已通过。
- 真机、Sideloadly 安装与 7 天续签仍以物理设备连接状态为准。
