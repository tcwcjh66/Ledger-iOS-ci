# Ledger · Apple Watch 伴侣（watchOS 10+）

本目录是已经写好的 watchOS 源码，**不在主 App 的 Xcode target 里**（手表 App 必须是独立的 watchOS target，无法在 Linux 上生成并验证）。

## 文件

| 文件 | 作用 |
| --- | --- |
| `LedgerWatch/LedgerWatchApp.swift` | watchOS App 入口 |
| `LedgerWatch/WatchPayload.swift` | `WatchSnapshot` 快照模型、本地待同步队列、`WatchModel`（WatchConnectivity 收发） |
| `LedgerWatch/WatchHomeView.swift` | 手表首页：预算进度环 + v3.4 小鲸鱼等级 / 连续天数 / 鱼干信息条 + 净资产 / 日均可用 + 「记一笔」 |
| `LedgerWatch/WatchQuickAddView.swift` | 手表数字键盘 + 6 个常用分类，三秒记一笔 |
| `LedgerWatchWidgets/LedgerWatchWidgets.swift` | 表盘 Circular / Rectangular 预算进度小组件 |

## 在 Xcode 里集成（3 步）

1. File → New → Target → **watchOS** → App，Product Name 填 `LedgerWatch`，Interface 选 SwiftUI，取消勾选「Include Notification Scene」。
2. 把 `WatchApp/LedgerWatch/` 下 4 个文件加入 `LedgerWatch` target；把 `WatchApp/LedgerWatchWidgets/LedgerWatchWidgets.swift` 与 `WatchPayload.swift` 加入新建的 Watch Widget Extension target。
3. iPhone 端同步（在 `XiaoManLedgerApp.swift` 里调用）：
   ```swift
   // 需要给 iPhone target 加 WatchConnectivity，并由 WCSessionDelegate 接收 "quickExpense" 消息 → store.saveTransaction
   // 数据下行：把 LedgerSnapshot 转成 WatchSnapshot 后
   // WCSession.default.sendMessage(["snapshot": encoded], replyHandler: nil)
   // 或 updateApplicationContext(["snapshot": encoded]) 让手表后台也能刷新
   ```
   完整的 iPhone 端 `WatchSyncManager` 已按同样协议写在 `WatchSyncManager.swift`（加入 App target 即可，Xcode 会自动识别）。

## v3.4 更新

- `WatchSnapshot` 新增可选字段 `mascotLevel`、`streakDays`、`fishCount`，旧快照解码时自动为 `nil`，表盘首页显示为 `Lv.1 / 0 天 / 0`，不会崩溃或丢历史数据。
- iPhone 端 `WatchSyncManager.snapshot(from:)` 已填充 `FunStore.shared` 的小鲸鱼等级、连续记账天数与鱼干数量。
- 手表端「安全可花 / 预算剩余」由 `WatchSnapshot.dailyAvailable` 与 `budgetRemaining` 计算，与 iPhone 端现金流日历里的「放心花」逻辑同源（预算 − 本月已花 ÷ 剩余天数）。

## 限制

- 免费 Apple ID 无法真机安装 Watch App 扩展，需要付费开发者账号或 Mac 模拟器预览。
- 手表端记账先写本地待同步队列，iPhone 可达时实时发送，否则通过 `transferUserInfo` 离线排队。
