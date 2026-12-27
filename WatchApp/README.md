# Ledger · Apple Watch 伴侣（watchOS 11+）

本目录的 watchOS 独立 App 已经接入 `XiaoManLedger.xcodeproj` 的 `LedgerWatch` target，并通过主 App 的 **Embed Watch Content** 阶段嵌入到 `XiaoManLedger.app/Watch/LedgerWatch.app`，随 iOS 未签名 IPA 一起产出。

## 文件

| 文件 | 作用 |
| --- | --- |
| `LedgerWatch/LedgerWatchApp.swift` | watchOS App 入口 |
| `LedgerWatch/WatchPayload.swift` | `WatchSnapshot` 快照模型、本地待同步队列、`WatchModel`（WatchConnectivity 收发） |
| `LedgerWatch/WatchHomeView.swift` | 手表首页：预算进度环 + 小鲸鱼等级 / 连续天数 / 鱼干信息条 + 净资产 / 日均可用 + 「记一笔」 |
| `LedgerWatch/WatchQuickAddView.swift` | 手表数字键盘 + 6 个常用分类，三秒记一笔 |
| `LedgerWatchWidgets/LedgerWatchWidgets.swift` | 表盘 Circular / Rectangular 预算进度与今日可花小组件（v7.2 起为独立扩展 target `LedgerWatchWidgets`） |
| `LedgerWatchWidgets/WatchWidgetPayload.swift` | 扩展专用的无 WatchConnectivity 依赖最小快照模型与读取器（优先 App Group，回退标准 UserDefaults） |

## 已接入工程

- Target：`LedgerWatch`（`PRODUCT_BUNDLE_IDENTIFIER = com.xiaoman.ledger.watchkitapp`，`WKCompanionAppBundleIdentifier = com.xiaoman.ledger`，`WKApplication = YES`，`WKWatchOnly = NO`，`WATCHOS_DEPLOYMENT_TARGET = 11.0`）。
- Target：`LedgerWatchWidgets`（`com.apple.product-type.app-extension`，`PRODUCT_BUNDLE_IDENTIFIER = com.xiaoman.ledger.watchkitapp.widget`，`Config/WatchWidgetInfo.plist`，扩展点 `com.apple.widgetkit-extension`，`WATCHOS_DEPLOYMENT_TARGET = 11.0`），由 `LedgerWatch` 通过 **Embed Watch Extensions**（`PlugIns/LedgerWatchWidgets.appex`）嵌入。
- Scheme：`LedgerWatch` 可单独编译验证；主 Scheme `XiaoManLedger` 通过 `Embed Watch Content` 自动构建并嵌入 Watch App。
- iPhone 端同步：`XiaoManLedger/Services/WatchSyncManager.swift` 已在主 App target，负责快照下行与手表 `quickExpense` 待入账队列上行；v7.2 起快照同时尝试写入 App Group `group.com.xiaoman.ledger` 与标准 UserDefaults。
- CI：`ios-acceptance.yml` 会编译 `LedgerWatch`，并在 `Verify IPA` 阶段校验 `Watch/LedgerWatch.app/LedgerWatch`、`Watch/LedgerWatch.app/PlugIns/LedgerWatchWidgets.appex/LedgerWatchWidgets` 与两者的 `Info.plist` / 版本号 `7.2.0 (720)`。

## 说明

- 免费 Apple ID + Sideloadly 侧载时，嵌套的 Watch App 与 Watch Widgets 会被一并签名；如果账号的免费签名不支持 watchOS 扩展，iPhone 端主 App 仍可正常使用，不影响主账本功能。
- 手表端记账先写本地待同步队列，iPhone 可达时实时发送，否则通过 `transferUserInfo` 离线排队。
- 未声明 App Group entitlements 时扩展读取标准 UserDefaults 可能为空：此时小组件会显示空账本占位，不影响主 App；若后续升级为付费开发者账号，应同时为 iPhone / Watch App / Watch Widgets 三个 target 配置 App Group 以启用真正共享。