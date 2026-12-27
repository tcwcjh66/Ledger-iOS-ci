# Ledger v3.8.0 · Mac / Xcode 真机验收、双机测试与签名验证手册

> 说明：当前工程在 Linux 环境只能完成 `swiftc -parse`、Core 编译冒烟与 bench；**Xcode 类型检查、模拟器 / 真机运行、双机互传、免费 / 付费签名验证必须在 Mac + Xcode 26+ 与真机上执行**。本手册把原先「说要做但没设备」的 3 项工程变成可照着勾的步骤与记录表。

---

## 1. Mac + Xcode 首次编译（15 分钟）

```bash
cd XiaoManLedger
SWIFTC=/usr/bin/swiftc bash Scripts/check.sh          # 1) 体检 + Core 冒烟
bash Scripts/core_bench.sh                             # 2) 1 万笔性能基准（Linux 实跑参考：monthStats 0.80ms / naturalQuery 0.21ms / histories 3.87ms / netWorth trend 5.23ms）
open XiaoManLedger.xcodeproj
# Xcode: Scheme XiaoManLedger → iPhone 16 Pro Simulator → Run (⌘R)
```

通过标准：
- [ ] 0 个 Swift 编译错误（`swiftc -parse` 查不出类型错误，这里才是真正编译）。
- [ ] `XiaoManLedger`、`XiaoManWidgets`、`XiaoManShare`、`XiaoManTests` 均编译通过。
- [ ] 模拟器能打开首页并显示示例账本；`Ctrl+Shift+K` 清空后首页不空白。
- [ ] 运行单测：`⌘U`，`InsightsV33–V37`、`PerformanceV37Tests` 全部通过（性能基线可先记录在表里，不设硬门槛）。

首次编译若报类型错误，优先检查 v3.7 新增文件：
`Features/Hub/SubscriptionPlusSection.swift`、`Features/Hub/DebtPlannerSection.swift`、`Features/Hub/FamilyBoardSection.swift`、`Features/Hub/QueryCenterView.swift`、`Features/Assets/InvestmentView.swift`（QuoteImportSheet）、`XiaoManWidgets/LedgerWidgetsPlus.swift`、`Intents/LedgerIntents.swift`。

---

## 2. 真机安装 + 免费签名验证（Apple ID 个人 Team）

1. Xcode → Settings → Accounts → 添加你的 Apple ID（免费即可）。
2. 工程 → Target `XiaoManLedger` → Signing & Capabilities → 勾选 Automatically manage signing，Team 选 Personal Team；把 Bundle Identifier 改成唯一值（如 `com.yourname.ledger`，同时改 `XiaoManWidgets` 为 `.widgets`、`XiaoManShare` 为 `.share`）。
3. 不要加入 `Config/XiaoManLedger.icloud.entitlements`（付费能力）。检查 Build Settings 中 `CODE_SIGN_ENTITLEMENTS` 为空。
4. iPhone 用数据线连 Mac → 信任电脑 → Xcode 顶部选该 iPhone → Run（⌘R）。
5. iPhone → 设置 → 通用 → VPN 与设备管理 → 信任你的开发者证书。
6. 首次启动允许：通知（可选）、Face ID（可选）、本地网络（附近合并时）、麦克风/语音（语音记账时）。

通过标准：
- [ ] 安装成功、桌面出现 Ledger 趣味图标、能启动并进入首页。
- [ ] 7 天后重新 ⌘R 仍可覆盖安装（免费签名续期）；如过期，删除旧 App 后重新运行会丢失本地数据——验收前先在 App 内「导出 JSON 备份」。
- [ ] Widget、控制中心、Live Activity、Siri 快捷指令在免费签名下可用（App Intents 属本机能力，不依赖付费账号）。
- [ ] `XiaoManShare`（分享扩展）若因免费签名无法安装扩展，记录为已知边界：主 App 的「智能导入 → 粘贴 / 选图」仍可用。

### 付费签名（仅当你以后愿意付费时验证，不是必需）

- 付费 Team 可开启 iCloud/CloudKit（`Docs/iCloud同步.md`）与原生 CKShare；如仍不想付费，保持默认免费路径。
- 验证付费包只做一件事：真机安装后能进 App，不强制登录、不把 CKShare 作为入口条件。

---

## 3. 双机实测（iPhone A + iPhone B，约 30 分钟）

两台都先安装 Ledger，并在「我的」里导出一次备份，避免测试数据互相污染。

### 3.1 加密传输（无需网络 / iCloud，最推荐免费用户）

1. A：「趣味中心 → 加密传输」→ 设置 4 位以上口令 → 发送我的账本（生成 `.lgb` / 分享面板）。
2. 用 AirDrop / 微信 / QQ 文件面对面把 `.lgb` 发到 B。
3. B：保存文件 → 加密传输 → 选择加密账本文件 → 输入同一口令 → 解密并预览 → 解密并恢复。
4. 通过标准：
   - [ ] B 恢复后流水、投资、家庭成员与 AA 记录、汇率历史与 A 一致。
   - [ ] 输错口令无数据变化并给出错误提示。
   - [ ] 恢复后 A/B 的汇总金额一致（允许格式化四舍五入差异 ≤ ¥0.01）。

### 3.2 附近设备直连合并

1. 两台 iPhone 同一 Wi‑Fi / 开蓝牙，均打开「加密传输 → 附近设备直连」。
2. A 点「发送我的账本」，B 点「寻找附近账本」→ 授权本地网络 → 连接 → 传输。
3. B 收到后点「合并到当前账本」。
4. 通过标准：
   - [ ] 两台能互相发现并完成传输（无网络也可）。
   - [ ] 重复流水按 ID 去重，不出现双倍流水。
   - [ ] B 独有的记录保留，A 独有的记录被补入 B。
   - [ ] 取消/断开后无崩溃，按钮恢复可点。

### 3.3 6 位共享码家庭账本（云端需配置 CloudKit，否则用本机合并）

1. A：「云同步与家庭账本」→ 生成新共享码（6 位）→ 把码告诉 B。
2. B：输入共享码 → 同步共享账本（拉取合并 + 回传）。
3. 双方分别添加一笔家庭 AA（A 垫付 ¥100 火锅，B 应付）。
4. 通过标准：
   - [ ] 双方都能看到 2 条成员 + 1 条 AA；家庭贡献榜 B 排名取决于垫付方，金额正确。
   - [ ] 家庭月报金额、待结清、人均与预期一致。
   - [ ] 未配置 iCloud 时给出可理解提示，不崩溃；改用 §3.1 加密传输仍可同步家庭数据。

### 3.4 iCloud 私有库双向同步（可选，付费/自配容器）

按 `Docs/iCloud同步.md` 开启容器后：
- [ ] A 记一笔 → 2.5 秒防抖后 B 下拉/回前台能拉到；同 ID 取较新。
- [ ] 投资持仓按 `updatedAt` 取较新；交易、家庭、汇率历史、债务到期日都能同步。
- [ ] 故意在 A/B 同时记不同账 → 合并后两边条数 = 并集、无覆盖丢失。

---

## 4. Watch App 正式 target（Xcode 手动 5 步）

`WatchApp/LedgerWatch/` 已有完整 Watch 源码（`LedgerWatchApp.swift`、快照同步、今日支出、快捷记账），但 Linux 上无法安全生成 watchOS target 并装入 pbxproj，故本版保持源码 + 以下 5 步手动接入，避免破坏 iOS 工程：

1. Xcode → File → New → Target → watchOS → **App**，名称 `LedgerWatch`；取消勾选 “Include Notification Scene”等不需要项。
2. 删除模板生成的 `ContentView.swift` / `LedgerWatchApp.swift`（若同名冲突），把 `WatchApp/LedgerWatch/` 下全部 `.swift` 拖入 target（Create groups，不 copy）；Bundle ID 设为 `com.xiaoman.ledger.watchkitapp`。
3. 通用设置：Deployment Target watchOS 11+，取消「Support Running Without iOS App」，选中 `LedgerWatch` target 的 Watch App 设置 → 选择 `XiaoManLedger` 作为 companion。
4. 将 `Shared/LedgerShared.swift`（以及 Watch 需要的 Core 模型文件）加入 `LedgerWatch` target 的 Compile Sources；把 `WatchApp/LedgerWatch/Info.plist` 设到 target 的 Info → 合并 `WKApplication`/`WKWatchKitApp` 配置（如模板已有则保留模板）。
5. 在 iPhone target → General → Frameworks, Libraries... 不强制加 Watch App 嵌入条目（Xcode 自动生成 `Embed Watch Content` copy phase）；连 Apple Watch 配对真机 Run，验收：今日支出、快捷记账、连续天数与 iPhone 一致。

> 已知边界：免费 Apple ID 也可装 Watch App；如果签名报错，先在 Xcode 将 Watch target 的 Team 与 Bundle ID 改成与 App 同一 Team 的唯一反向域名。

---

## 5. UI Test target 与自动化（可选，Xcode 5 步）

本版新增了 `XiaoManTests/InsightsV37Tests.swift` 与 `PerformanceV37Tests.swift`（XCTest 单测/性能，已 parse 通过）；没有在 Linux 生成 UI Test target，避免破坏 4-target 工程。Mac 上可按下面 5 步加入 UI 冒烟：

1. Xcode → File → New → Target → iOS → **UI Testing Bundle**，名称 `XiaoManUITests`，Target 选 `XiaoManLedger`。
2. 删除模板 `XiaoManUITests.swift` 内容，贴入 3 条冒烟：
   - `app.launch()` → 断言首屏有「本月支出」「记一笔」。
   - 点 Tab 「问问小账」若在根导航不可达则从「我的/趣味中心」进入，输入 `本月支出多少`，点「问一问」→ 断言答案文本包含 `支出`。
   - 点「趣味中心」→ 下滑找到「家庭账本 2.0」→ 进入后断言「家庭贡献榜」「家庭月报」存在。
3. Scheme → Test → 勾选 `XiaoManUITests`。
4. 运行前给 App 加 launch argument `-uiTesting`（在 App 启动处可跳过 Face ID 锁；当前默认不锁，可不加）。
5. `⌘U` 全跑；通过后把结果写入 `Docs/验收记录-v3.7.md`。

---

## 6. 验收记录表（复制到自己的验收文档里勾）

| 项 | 设备 / 环境 | 结果 | 备注 |
| --- | --- | --- | --- |
| Linux check.sh（v3.8.0/370 + 483 条 xcstrings + CoreSmoke v3.8） | Linux Swift 6.1 | ✅ | 2026-12-27 已跑 |
| Linux 1 万笔性能基准 | Linux Swift 6.1 -O | ✅ | monthStats 0.80ms、naturalQuery 0.21ms、top 分类 1.88ms、histories 3.87ms、netWorth trend 5.23ms |
| Mac 首次编译 + 模拟器运行 | macOS 26 + Xcode 26 | ☐ | 待真机环境 |
| XCTest（V33–V37 + Performance） | Mac / iPhone | ☐ | 待 Mac |
| 免费 Apple ID 真机安装 + 7 天续签 | iPhone | ☐ | 待真机 |
| 付费签名（可选） | Apple Developer | ☐ | 非必需 |
| 双机加密传输 / AirDrop 合并 | iPhone A/B | ☐ | 待真机 |
| 双机附近设备直连 | iPhone A/B | ☐ | 待真机 |
| 6 位共享码家庭账本 | iPhone A/B | ☐ | 待真机 |
| iCloud 私有同步（可选） | iPhone A/B + CloudKit | ☐ | 待自配容器 |
| Watch App target + 真机 | Apple Watch + Xcode | ☐ | 手动 5 步 |
| UI Test target（可选） | Xcode | ☐ | 手动 5 步 |
