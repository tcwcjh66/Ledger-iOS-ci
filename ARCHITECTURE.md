# Ledger · 架构说明（ARCHITECTURE）

## 1. 分层原则

```
Core（纯 Foundation 值类型）  ←  Data（持久化 + 状态仓库）  ←  Features（SwiftUI）
                                                      ↖  DesignSystem（无业务状态）
                                                      ↖  Intents / Widgets（独立入口，复用 Core + Shared）
```

1. **Core 不知道 UI、不知道 SwiftData**：只依赖 Foundation。任何账务规则（余额、净资产、预算、洞察、周期补记、存钱目标、解析、编解码）都在这里，是唯一事实来源。
2. **Data 不依赖 SwiftUI**：`LedgerStore` 只 import Observation / Foundation（`#if canImport(WidgetKit)` 才顺便通知小组件刷新），因此 Store 也能在单元测试里脱离界面跑。
3. **Features 不写业务计算**：View 只做三件事——读 `store` 的派生属性、把用户动作转成 `store.xxx(...)` 调用、把 `TxDraft` / 表单状态交给 Store 校验。
4. **DesignSystem 无状态**：玻璃、渐变、按钮、分段、进度条等全部是纯视觉组件，不持有 Store。
5. **Shared 只放跨 target 的极简协议**：`LedgerSnapshot`（Codable 值类型）+ `SnapshotStore`（App Group 容器读写）。

## 2. 数据模型

### 2.1 领域值类型（`Core/Domain.swift`）

| 类型 | 关键字段 | 说明 |
| --- | --- | --- |
| `LedgerData` | `schemaVersion`、`settings`、`accounts`、`categories`、`transactions`、`goals`、`recurring` | 全库快照，`Codable + Hashable`；整体替换式写入 |
| `LedgerSettings` | `nickname`、`isSample`、`lastAccountId`、`recurringSinceYM`、`totalBudget`、`createdAt` | 用户偏好 + 记账上下文 |
| `LedgerAccount` | `id/name/type/icon/colorHex/initial/creditLimit` | `kind`：`debit / wallet / alipay / credit / other`；`credit` 为信用卡（余额 = 已用额度，计入净资产为负） |
| `LedgerCategory` | `id/name/icon/colorHex/type/budget` | `type`：`expense / income`；`budget` 为分类月预算（0 = 未设） |
| `Tx` | `id/type/amount/categoryId?/accountId/toAccountId?/date/note/goalId?/recurringId?/createdAt` | `type`：`expense / income / transfer`；存钱到目标是 `transfer` 且 `goalId != nil`（不计支出） |
| `Goal` | `id/name/target/icon/colorHex/deadline?/createdAt` | 存钱目标；进度 = 该目标关联流水金额合计 |
| `RecurringRule` | `id/type/amount/categoryId/accountId/day/note/enabled/sinceYM/createdAt` | 周期规则；`RecurringEngine.materialize` 按账期幂等补记 |
| `Vault` | `id = "vault"` | 存钱罐虚拟账户：只在「目标 ↔ 存钱罐」之间转账，不计入可用资产，但计入净资产 |

### 2.2 持久化实体（`Data/SwiftDataEntities.swift`）

- `SettingsEntity`、`AccountEntity`、`CategoryEntity`、`TxEntity`、`GoalEntity`、`RecurringEntity`，各自带 `var domain: X` 与 `init(domain:)`。
- **不使用 `@Attribute(.unique)`**：避免 SwiftData 在整库删除 + 插入时唯一约束与 CloudKit 兼容性问题；主键语义由 `domain.id`（String）在仓库层保证。
- `LedgerModelContainer.make(inMemory:)`：`ModelConfiguration("XiaoManLedger", schema: schema, isStoredInMemoryOnly: inMemory)`。
- `SwiftDataLedgerRepository.save`：先 `try context.delete(model: XxxEntity.self)` 清空 6 张表，再插入新值并 `try context.save()`——把「值类型快照」当作唯一写入粒度，天然事务化、无局部脏数据。

### 2.3 状态仓库（`Data/LedgerStore.swift`）

- `@MainActor @Observable final class LedgerStore`。
- 写路径：`saveTransaction(TxDraft) -> String?`（返回错误文案，nil 表示成功）、`deleteTransaction(id:)`、`saveGoal` / `deleteGoal`、`saveToGoal` / `withdrawFromGoal -> GoalMoveResult`、`saveAccount` / `deleteAccount`、`saveCategory` / `deleteCategory`、`setTotalBudget` / `setCategoryBudget` / `removeCategoryBudget`、`saveRecurring` / `toggleRecurring` / `deleteRecurring`、`refreshRecurring`、`setNickname`、`clearSample`、`resetSample`、`importJSON`。
- 读路径：`balance`、`netWorth`、`monthStats`、`insights`、`homeInsight`、`goalSaved`、`goalsSummary`、`monthlyTrend`。
- 每次写成功后 `persist()`：`repository.save(data)` → `publishSnapshot()` → 视情况 `showToast`。
- Toast：`showToast(_:style:)` 写入 `toast`，并在一个 `toastTask` 里 2.2s 后自动清空（新 toast 会取消旧任务）。
- 初始化：`load()` 为空或没有账户 → 种入 `Defaults.sampleState(now:)`（示例账本）；随后 `refreshRecurring(silent: true)` 幂等补齐周期流水并持久化。

### 2.4 小组件快照（`Shared/LedgerShared.swift`）

```
LedgerSnapshot {
  monthTitle, monthExpense, monthIncome, monthCount,
  totalBudget, netWorth,
  goalSaved, goalTarget, goalCount, goalDoneCount,
  topCategoryName, topCategoryIcon, topCategoryAmount,
  isSample, updatedAt
}
```

- 路径：`FileManager.containerURL(forSecurityApplicationGroupIdentifier: "group.com.xiaoman.ledger")/ledger-snapshot.json`；并开启 `isExcludedFromBackup`。
- 没有 App Group 权限（免费账号）时 `save` 直接返回、`load` 返回 nil → 小组件用 `LedgerSnapshot.placeholder`。「Ledger」字样的占位数据是确定性的，不会出现 0 或空白。
- `WidgetCenter.shared.reloadTimelines(ofKind: "XiaoManLedgerWidget")` 在快照写入成功后触发。

## 3. 核心算法（`Core/LedgerMath.swift`）

| 函数 | 规则 |
| --- | --- |
| `accountBalance` | `initial + Σ(income to acc) − Σ(expense from acc) − Σ(transfer from acc) + Σ(transfer to acc)`；信用卡余额为负（欠款），显示时取绝对值配「已用额度」文案 |
| `netWorth` | 所有非存钱罐账户余额之和 + 存钱罐余额；存钱罐不计入 `spendableAccounts` |
| `goalSaved` | 该 `goalId` 关联的 `tx.amount` 合计（存钱 `+`，取回 `−`；取回也是一笔 `transfer` 反向流水） |
| `goalsSummary` | `total / saved / count / doneCount`（`saved >= target` 记完成，含超额） |
| `monthStats(ym)` | 支出（仅 `.expense`）、收入（仅 `.income`）、笔数（不含存钱目标内部转账）、预算使用率 `spent/totalBudget`、剩余、`daysLeft`（含今天）、日均可用 |
| `slices` / `expenseSlices` / `incomeSlices` | 按分类聚合、金额降序、带占比；环形图直接消费 |
| `monthlyTrend(endYM, months)` | 近 N 月 `(ym, expense, income)` |
| `insights(ym)` | 环比文案（降 / 升 / 持平）、最大开销分类、预算进度 + 剩余 + 天数 + 日均、最大单笔（含日期 / 分类 / 备注）、结余与储蓄率、无数据引导 |
| `streak` | 连续记账天数 |
| `RecurringEngine.materialize` | 对每个启用规则，从 `sinceYM` 到当前账期逐月生成 `date = yyyy-MM-min(day, 当月天数)` 的流水；用 `recurringId + ym` 去重，幂等 |

数值舍入统一 `Money.round2`（两位小数、四舍五入），显示 `Money.symbol` / `Money.plain` / `Money.compact`。

## 4. 设计系统与 Liquid Glass

### 4.1 令牌（`DesignSystem/Theme.swift`）

- 主色 `XMColor.blue = #0A7CFF`，辅色冰蓝 `#5AC8FA`，玻璃白 `#FFFFFF` 不同透明度。
- 浅色底板：`heroGradient` = 白 `#FFFFFF` → `#EAF4FF` → `#D6E9FF` 的对角渐变；深色底板：`#050B1A → #0A1A3A → #0E2B5C`。
- `Color(light:dark:)` 用 `UIColor { trait in ... }` 动态色，跟随系统深浅色自动切换。
- 字体：`XMFont.rounded(_:weight:)` = `.system(size:, weight:, design: .rounded)`，数字用 `.monospacedDigit()`。
- 外观：`XMAppearance.system / light / dark`，存 `@AppStorage("xm.appearance")`，在 `WindowGroup` 根上 `.preferredColorScheme(...)`。

### 4.2 玻璃封装（`DesignSystem/Glass.swift`）

```swift
struct GlassBackground: ViewModifier {
    var radius: CGFloat = 26
    var tint: Color?
    var interactive: Bool = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if #available(iOS 26.0, *) {
            content.glassEffect(glass, in: shape)            // iOS 26 / 27 原生 Liquid Glass
        } else {
            content.background {                             // iOS 18–25 回退
                shape.fill(.ultraThinMaterial)
                    .overlay { /* 顶部高光渐变 */ }
                    .overlay { shape.strokeBorder(Color.white.opacity(0.62), lineWidth: 0.8) }
                    .shadow(color: Color(hex: 0x0A3C8C).opacity(0.10), radius: 18, y: 8)
            }
        }
    }
    @available(iOS 26.0, *)
    private var glass: Glass {
        var g = Glass.regular
        if let tint { g = g.tint(tint) }
        if interactive { g = g.interactive() }
        return g
    }
}
```

- `glassCard(radius:tint:interactive:)`：统一玻璃卡底（只画底、不裁剪、不负责内边距，圆角 22–28 连续曲率）；需要内边距的容器卡用 `GlassCard(radius:padding:)`。
- `heroBlue(radius:gradient:glow:)`：首页 / 资产页蓝色玻璃 Hero 卡（渐变 + 高光描边 + 蓝色投影）。
- 按钮：`GlassPrimaryButton`（iOS 26 `.buttonStyle(.glassProminent)` + `.buttonBorderShape(.capsule)`；低版本 `FallbackProminentButtonStyle` 蓝渐变胶囊）、`GlassSecondaryButton`（`.glass` / `FallbackGlassButtonStyle`）、`GlassIconButton`（圆形玻璃图标按钮）、`PressableGlassStyle`（按压缩放 0.97 + 降透明度）。
- `GlassGroup`：`GlassEffectContainer(spacing:)` 的薄封装，让多个玻璃元素在 iOS 26 上正确融合 / 形变。

### 4.3 通用组件（`Components.swift` / `SubHeader.swift`）

`AuroraBackground`（白蓝渐变底板 + 两团柔和蓝 / 青极光光晕，可关闭动画）、`LogoBadge`（玻璃圆角方块 + ¥）、`GlassCard`、`SectionHeader`、`ProgressBar`、`TrackBar`（分段刻度条）、`ProgressRing`（渐变描边进度环）、`CategoryIconBadge`、`GlassSegmented`（matchGeometry 滑动选中胶囊）、`MonthSwitcher`、`EmptyStateView`、`ToastOverlay`、`TxRow`（分类图标 + 名称 / 备注 + 金额着色，存钱 / 转账特殊标注）、`SubHeader`（大标题 + 返回玻璃按钮 + 右侧插槽）。

## 5. 功能模块（`Features/`）

| 文件 | 结构要点 |
| --- | --- |
| `Home/HomeView.swift` | `ScrollView` + `GlassCard` 堆叠；Hero 卡（本月支出 / 收入 / 结余 + 预算环）；洞察卡；存钱目标横向卡；净资产卡；最近 5 笔；示例数据提示条 + 清空确认 |
| `Bills/BillsView.swift` | 月切换 + 筛选分段 + 按日分组 `LazyVStack`；`contextMenu` / 左滑删除；点击行 `router.presentEdit` |
| `Add/AddTransactionSheet.swift` | 三段（支出 / 收入 / 转账）→ 分类九宫格 / 转账账户选择 → 金额显示 + 数字键盘（`TxDraft.press`）→ 账户胶囊 → 日期行 → 备注 → 保存 / 删除 |
| `Add/QuickAddSheet.swift` | 多行输入 + 实时解析预览（金额、分类、账户、日期）+ 一键保存 |
| `Stats/StatsView.swift` | 月切换；环形 `Chart` + 分类图例；`AreaMark + LineMark` 6 月趋势；每日 `BarMark`；洞察列表；右上「月报」入口 |
| `Report/MonthlyReport.swift` | `MonthlyReportModel.make(store:ym:)` 生成纯数据；`MonthlyReportPoster` 固定 375pt 宽；`ImageRenderer` 3x 输出 UIImage；`ShareLink(item: Image(uiImage:), preview: SharePreview(...))`；poster 内强制浅色与显式色值，保证长图在任何外观下一致 |
| `Assets/AssetsView.swift` `AccountDetailView.swift` `AccountSheets.swift` | 净资产卡；账户行（余额 / 信用卡已用）；账户详情流水；`TransferSheet`（转出 / 转入、金额键盘、余额校验）；`AccountEditorSheet`（名称、类型分段、图标、颜色、初始余额 / 额度） |
| `Budget/BudgetView.swift` | 总预算卡（环 + 已用 / 剩余 / 日均）+ 编辑 alert；分类预算列表 + `Menu` 添加 + 删除 |
| `Categories/CategoriesView.swift` | 支出 / 收入分段；图标九宫格、12 色调色板、月预算输入；删除时检查是否有流水引用并走降级策略 |
| `Recurring/RecurringView.swift` | 规则列表（开关、下一次记账日、分类、账户）+ 编辑器（类型、金额、分类、账户、每月几号、备注） |
| `Goals/GoalsView.swift` | 目标列表（进度环、已存 / 目标、到期警示）+ `GoalEditorSheet`（名称、目标金额、图标、颜色、可选截止日）+ `GoalMoveSheet`（存入 / 取回、账户选择、完成庆祝 1.4s 后自动关闭） |
| `Profile/ProfileView.swift` | 资料卡（昵称编辑 alert）；外观分段；数据卡（导出 JSON 分享、导出 CSV 分享、复制备份文本、文件导入 `fileImporter`）；示例数据管理；关于 |

## 6. 路由

- `AppTab`：`home / bills / add / stats / me`；`add` 是动作而不是页面——`RootView.onChange(of: tab)` 拦截后弹出 `AddTransactionSheet` 并回退 `lastTab`。
- `AppRoute`：`assets / budget / categories / recurring / goals / account(String)`，由 `.appRoutes()`（`RouteDestinations` modifier）在每个 Tab 的 `NavigationStack` 上统一注册 `navigationDestination(for:)`。
- 弹层由 `UIRouter`（`@MainActor @Observable`，`RootView` 用 `@State` 持有并 `.environment(router)` 注入）统一管理：`presentAdd` / `presentEdit` / `presentQuick`。
- 深链（`onOpenURL`）：`xiaoman://add`、`xiaoman://quick`、`xiaoman://bills`、`xiaoman://stats`、`xiaoman://me`；小组件 `widgetURL("xiaoman://home")`；Intent 打开 App 时走同一 scheme。

## 7. 小组件与 App Intents

- `XiaoManWidgets.swift`：`StaticConfiguration(kind: "XiaoManLedgerWidget")` + `LedgerProvider`（读 `SnapshotStore.load() ?? .placeholder`）；4 个视图：
  - `Small`：净资产 / 本月支出 + 预算环；
  - `Medium`：本月支出、收入、预算进度条、最大分类；
  - `AccessoryRectangular`（锁屏矩形）：本月支出 + 预算剩余；
  - `AccessoryCircular`（锁屏圆形）：预算使用率环 + 百分比（`.widgetAccentable()`）。
  - 全部用 `.containerBackground(for: .widget)` 适配 iOS 17+ 小组件背景要求；iOS 26 上系统会给小组件自动套用 Liquid Glass。
- `LedgerIntents.swift`：`AddExpenseIntent`（`amount: Double?`、`note: String?`、`account: String?`），在 `MainActor.run` 内新建 `ModelContainer` → `SwiftDataLedgerRepository` → `LedgerStore`，用 `QuickParser` 解析后 `saveTransaction`，返回 `IntentDialog`；`XiaoManShortcuts: AppShortcutsProvider` 注册 3 个短语。

## 8. 测试策略

- **纯函数层**：`LedgerEngineTests` 直接用 `QuickParser` / `LedgerMath` / `BackupCodec` / `TxDraft`，不依赖 UI 与持久化；`InsightsV3Tests` 覆盖账单解析 / OCR 文本 / 预测 / 年度账单 / 设置兼容 / 加密备份 / 快捷记账桥。
- **Core 冒烟**：`Scripts/core_smoke.sh` 用 `swiftc` 直接编译 `Core/*.swift` + `Scripts/CoreSmoke/main.swift`，不依赖 Xcode，Linux 也能跑。
- **Store 层**：`LedgerStoreTests` 用 `inMemory` SwiftData 容器 + 固定 `now = 2026-12-27 10:30`，覆盖空库首启种子、目标全生命周期与退款、预算、周期补记、备份往返。
- **UI**：SwiftUI 原生视图靠 Preview + 真机验收；关键辅助文案（余额、金额着色）由 `TxRow` 等小组件单点实现，避免散落。
- Linux 对拍 harness（历史验证）：把 `Core/*.swift` 与一份 `main.swift` 用 Swift 6.1 工具链编译运行，输出与 Node 加载网页版脚本得到的 oracle 完全一致。

## 9. 工程配置要点（`project.pbxproj`）

- `objectVersion = 77`，`preferredProjectObjectVersion = 77`；三个 `PBXFileSystemSynchronizedRootGroup`：`XiaoManLedger`、`XiaoManWidgets`、`XiaoManTests`（在工程根下，与 `XiaoManLedger/` 同级），往对应文件夹丢新 `.swift` 即自动加入 target。
- `Shared/` 不在同步组内：`LedgerShared.swift` 与 `LedgerActivity.swift` 各自由显式 `PBXFileReference` + 两个 `PBXBuildFile` 分别进 App / Widget 的 Sources。
- App 内嵌扩展：`PBXCopyFilesBuildPhase`（`dstSubfolderSpec = 13`，Embed Foundation Extensions）+ `PBXTargetDependency` / `PBXContainerItemProxy`。
- 测试 target：`productType = bundle.unit-test`，`TEST_HOST = $(BUILT_PRODUCTS_DIR)/XiaoManLedger.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/XiaoManLedger`、`BUNDLE_LOADER = $(TEST_HOST)`。
- 公共构建配置：`IPHONEOS_DEPLOYMENT_TARGET = 18.0`、`TARGETED_DEVICE_FAMILY = 1`、`SWIFT_VERSION = 5.0`、`SWIFT_STRICT_CONCURRENCY = minimal`、`CODE_SIGN_STYLE = Automatic`、无 `DEVELOPMENT_TEAM`、无 entitlements。
- `GENERATE_INFOPLIST_FILE = YES` 与手写 `INFOPLIST_FILE` 合并：手写 plist 提供显示名、场景配置、方向、URL scheme、`UIDesignRequiresCompatibility=false`；系统自动补 `CFBundleExecutable / CFBundleIdentifier / 版本` 等。

## 10. 品牌与版本

- 3.0.0：新增 `Core/StatementImport.swift`、`Core/InsightsPlus.swift`、`Core/BackupCrypto.swift`；Settings 实体新增 `faceIDLock / reminderEnabled / reminderHour / liveActivityEnabled / lastBudgetAlertYM`（默认值 + 兼容旧备份的自定义解码）；`LedgerSnapshot.make(from:)` 抽为工厂方法供实时活动复用；版本号 3.0.0 (300)。
- 2.1.0：App 显示名、小组件、Siri 短语、月报与导出文件名统一为 **Ledger**；App 图标换成趣味化的液态玻璃小钱袋（1024 单尺寸）；App 与小组件各自带 `PrivacyInfo.xcprivacy`（随同步文件夹组自动进入 Resources，无追踪 / 无收集数据 / UserDefaults 理由 CA92.1）。

## 11. v3.0 新增系统（已实现）

| 子系统 | 位置 | 设计要点 |
| --- | --- | --- |
| 账单导入 | `Core/StatementImport.swift` + `Features/Import/StatementImportView.swift` | 纯字符串解析：`decode` 支持 UTF-8 / UTF-16 / GB18030；`splitCSV` 兼容引号与 Tab；按表头动态定位列；跳过「退款 / 已关闭 / 失败 / 不计收支」；微信商品为 `/` 时用「交易类型」兜底；`StatementImporter` 把支付方式映射为 wx / alipay / credit / bank / cash，分类走 `QuickParser.guessCategoryId`；`forImport` 按「日期 + 金额 + 类型 + 备注」去重 |
| 截图 OCR | `Services/ReceiptOCRService.swift` + `ReceiptTextParser` | Vision `VNRecognizeTextRequest`（accurate，zh-Hans + en-US）在 `Task.detached` 离线执行；文本解析优先取「实付 / 合计 / 总计」行金额，退化为任意 ¥/元 候选（最多 8 条） |
| 支出预测 & 年度账单 | `Core/InsightsPlus.swift` + `Features/Report/YearlyReport.swift` | `forecast(ym:txs:now:)`：历史月返回实际值，当月按「月支出 ÷ 已过天数 × 总天数」外推；`yearStats(year:data:)` 汇总 12 个月收支、分类切片、最大单笔；年度海报 `ImageRenderer` 3x 渲染后 `ShareLink` 分享 |
| 交互式统计 | `Features/Stats/StatsView.swift` | `chartXSelection(value: $selectedDay)` 点选每日柱子，高亮该日并显示金额；洞察列表首位固定为预测洞察 |
| 灵动岛 / 锁屏实时预算 | `Shared/LedgerActivity.swift` + `Services/LedgerLiveActivityManager.swift` + `Widgets/LedgerWidgetsPlus.swift` | `LedgerActivityAttributes` 双 target 共享；`ActivityConfiguration` 提供锁屏卡片与灵动岛展开 / 紧凑 / 最小态；`LedgerLiveActivityManager.sync` 在设置变更、数据变更与回后台时刷新或结束 |
| 交互式小组件 & 控制中心 | `XiaoManWidgets/LedgerWidgetsPlus.swift` + `Shared/QuickAddBridge` | `QuickAddIntent(amount:)`（`openAppWhenRun=true`）把金额写入共享 UserDefaults，App 激活时 `UIRouter.consumeQuickAddRequest()` 带预设金额弹出记账面板；`ControlWidgetButton` 从控制中心直接触发；小 / 中号小组件底部放「＋记一笔」「¥15」按钮 |
| 应用锁 | `Services/AppLock.swift` + `Features/Profile/AppLockView.swift` | `AppLockManager`（@MainActor @Observable）用 `LAContext.deviceOwnerAuthentication`（生物识别回退设备密码）；`RootView` 按 `scenePhase` 进入后台加锁、回前台自动验证，锁定时 TabView 模糊 24pt 并覆盖锁屏层 |
| 加密备份 | `Core/BackupCrypto.swift` + `Features/Profile/EncryptedBackupSheet.swift` | `LGB1` 魔数 + 16 字节随机盐 + 5000 轮 SHA-256 派生 256 位密钥，AES-256-GCM 封装；导出 `.lgb`，导入时 `isEncrypted` 识别后弹出 SecureField 口令解密 |
| 本地通知 | `Services/NotificationScheduler.swift` | 全量重算式 `sync(store:)`：每日提醒（`UNCalendarNotificationTrigger` repeats）、目标截止日前 1 天 10:00、周期规则下一次当天 09:00；`alertBudgetIfNeeded` 达 90% 立即提醒并写 `lastBudgetAlertYM` 保证每月一次 |
| 工程加固 | `Scripts/check.sh`、`Scripts/core_smoke.sh`、`fastlane/`、`.github/workflows/ios.yml`、`Docs/` | check 四步体检；fastlane 四 lane（check / build_debug / test / unsigned_ipa）；CI 自动挑选可用 iPhone 模拟器并上传未签名 `.ipa` Artifact；发布物料与隐私政策成文 |

## 12. 后续可扩展路线

1. **iCloud 同步**（付费账号 + CloudKit 容器；`LedgerData` 已是纯 Codable，可整库镜像）。
2. **多币种 / 汇率**：在 `Money` 之上加 `Currency` 维度，`Tx` 增加原币金额与汇率。
3. **多账本**（旅行账本 / 家庭账本）与账本切换。
4. **Apple Watch 伴侣 App**：手表端快速记账 +  complication 显示本月剩余日均（需付费账号才能真机配对安装）。
5. **完整中英双语本地化**（String Catalog）。
6. **深度链接到目标**：`xiaoman://goals/<id>`。

---

## 9. v3.1 架构增量

### 9.1 Core 新模块（仍只依赖 Foundation，Linux 可直接编译冒烟）

| 文件 | 职责 |
| --- | --- |
| `Core/Books.swift` | `LedgerBook` / `BookShelfFile` / `BookShelfCodec`（ISO8601 JSON 原子写）/ `BookFactory`（默认账本、新账本空白数据）/ `BookShelfLocations` |
| `Core/Currency.swift` | `CurrencyInfo` 13 种货币离线汇率表、`CurrencyBook` 覆盖汇率解析与换算格式化、`Tx` 外币展示扩展 |
| `Core/Debts.swift` | `DebtDirection` / `Debt` / `DebtEngine`（总额、净应收、还款封顶）/ `AACalculator`（分账与生成借出记录） |
| `Core/Subscriptions.swift` | `InstallmentPlan`（月供、已还、剩余、进度、结束账期）/ `SubscriptionItem` / `SubscriptionEngine`（订阅汇总、固定月支出、下次扣款天数） |
| `Core/TagsSearch.swift` | `TagEngine`（#标签提取 / 去重 / 剥离 / 词频）/ `SearchFilter` / `LedgerSearch.filter` |
| `Core/CSVImport.swift` | 通用 CSV 解析（BOM、引号、Tab、负数金额、跳过转账、分类与账户映射兜底）/ 导入模板 |
| `Core/WeeklyDigest.swift` | `WeekStats`、`MonthCompare`、`BudgetSuggestion`；`DigestEngine` 周报、环比、异常消费、预算建议、本周洞察 |
| `Core/AutoBackup.swift` | 每日自动备份文件名、写入（同日覆盖）、列表、滚动清理（保留 7 天） |
| `Core/L10n.swift` | `AppLanguage`、中英词表、`L10n.t(_:_:)` |

`Domain.swift`：`Tx` 新增 `currency` / `originalAmount`（`amount` 恒为人民币），`schemaVersion` 默认升为 3；`BackupCodec.currentVersion` 升至 3；`SwiftDataEntities.TxEntity` 同步字段。

### 9.2 Data 层：LedgerStore 的账本架

- 新增状态：`books / activeBookId / debts / installments / fxOverrides / payloads`，全部持久化在 `Application Support/Ledger/Bookshelf.json`。
- `persist()`：`repository.save` → 同步 `payloads[activeBookId] = data` → 写账本架 → 自动备份 → 广播快照。
- 多账本切换：把当前 `data` 存入 `payloads` → 取出目标账本 → 整体替换内存 `data` 并写回 SwiftData（不改表结构）。
- 分期「还一期」：更新 `paidMonths` 并自动追加一笔记账流水。
- 外币消费：按汇率折算人民币入账，原币与币种存在 `Tx` 可选字段，备注加 `[CODE]` 前缀。
- 自动备份：`persist()` 内调用 `AutoBackup.write`，路径 `Application Support/Ledger/AutoBackups`。

### 9.3 Features：趣味中心

`Features/Hub/LedgerHubView.swift` 作为二级首页，`.navigationDestination(for: HubDestination.self)` 分发到 9 个子页：`BookShelfView`、`DebtView`、`InstallmentView`、`LedgerSearchView`、`DigestView`、`CurrencyView`、`DataToolsView`、`MarketingShotsView`、`WatchGuideView`。`AppRoute` 新增 `.hub`，个人页「账本设置」顶部挂载入口。

### 9.4 Apple Watch

- `WatchApp/LedgerWatch/`：watchOS App 源码（`LedgerWatchApp`、`WatchModel`/`WatchPayload`、`WatchHomeView`、`WatchQuickAddView`），`WatchApp/LedgerWatchWidgets/`：表盘小组件源码。均为独立目录，不加入主工程 target（watchOS target 需 Xcode 生成）。
- iPhone 端 `Services/WatchSyncManager.swift`：`WCSessionDelegate`，`updateApplicationContext` + `sendMessage` 下发 `WatchSnapshot`，接收 `quickExpense` 写入当前账本并回传 `ackedExpenseIds`。`RootView` 在 `onAppear`、回前台、账本变化时调用 `push(store:)`。

### 9.5 工程化

- `Scripts/CoreSmoke/main.swift` 扩展 v3.1 九组断言；`Scripts/check.sh` 断言版本 `3.1.0 (310)`。
- `XiaoManTests/InsightsV31Tests.swift` 8 个测试方法覆盖全部新增 Core 能力。
- `.swiftlint.yml`：渐进式开启空值卫生 / 括号 / 空白 / 强制转换等规则。
- 已知限制：Linux 环境无法运行 Xcode 类型检查与模拟器，仅完成 `swiftc -parse` 语法解析 + Core 编译运行；App Store 截图生成器使用真实数据，但需在真机 / 模拟器上运行渲染；中英双语仅部分覆盖。


## 13. v3.2 趣味生态架构增量

### 13.1 Core（纯 Foundation，可 Linux 冒烟）

- `Core/Mascot.swift`：`MascotState`（可 Codable 持久化）、`MascotTitle`、`MascotAccessory`、`MascotEngine`（`totalFishForLevel = 6·l·(l−1)`、等级 / 进度、6 配饰、投喂 `feedCost = 3`、打卡 `checkIn` 断签重置与最佳连续、`awardForRecords` 每笔 +1 封顶 50、10 条戳一戳台词）。
- `Core/Achievements.swift`：`Badge` + `AchievementInput` + `AchievementEngine.catalog` 22 枚（3 隐藏）、`isUnlocked` / `unlockedIDs` / `progress`；`DailyQuest` + `DailyQuestEngine.daily` 3 个任务与进度计算。
- `Core/FunContent.swift`：20 条 `DailyFact` 按日期稳定取；7 个 `SeasonEvent` 节日判定；`monthlySurprise(ym:)`；`SpendingPersona` + `PersonalityEngine.analyze(txs:categories:now:)` 11 种人格。
- `Core/Decorations.swift`：`TxDecoration`、`DecorationCatalog`（12 贴纸 / 8 心情）、`DecorationFile`（ISO8601 JSON 编解码）。

### 13.2 主题系统（`DesignSystem/Theme.swift`）

- `ThemePalette`（纯 UInt32 语义色 + pageLight/pageDark/heroHexes/assetHexes）、`ThemePack`、`ThemeCatalog.packs` 8 套皮肤。
- `ThemeManager.shared`（`@Observable`，UserDefaults `xm.theme` 持久化，`xm.theme.used` 记录用过的主题数）；`XMColor` 所有静态颜色 / 渐变改为 computed 读取当前皮肤，`RootView` 对 `TabView` 使用 `.id(theme.currentID)` 强制刷新整套界面；`AuroraBackground` 与 Hub 头图渐变统一改用 `XMColor` 令牌。

### 13.3 状态层（`Services/`）

- `FunStore.shared`（`@MainActor @Observable`）：持久化 `MascotState` / 已解锁徽章 / 记录基线 / 每日任务领奖 / 已看统计标记；`sync(store:now:)` 在记账、首页出现、回前台、数据变化时统一结算小鱼干、打卡、徽章、任务；`celebration` 驱动全局 `CelebrationOverlay`；`makeInput(store:)` 汇总成就判定输入。
- `Haptics`：触感 + AudioServices 本地短音效（成功 1057 / 金币 1104 / 双触 1105）。
- `LedgerStore` 新增 `decorations` 内存字典 + `Decorations.json` 独立读写（不迁移、不修改 SwiftData 表结构）；`LedgerSnapshot.make` 顺便填充小鲸鱼 / 主题字段供小组件读取。

### 13.4 UI 与小组件

- `DesignSystem/FunComponents.swift`：`MascotAvatar`、`ConfettiBurstView`（TimelineView + Canvas 粒子）、`CelebrationOverlay`、`RollingNumberText`、`LiquidProgressRing`、`DailyFactCard`、`SeasonalBanner`、`StickerBadge`。
- `Features/Fun/`：`ThemeShopView`、`MascotView`、`AchievementsView`（含 `BadgeDetailSheet`）、`PersonalityView`（含 `PersonalityPoster` 440×780 3x 渲染）；`AppRoute` 新增 `.themes/.mascot/.achievements/.personality`，`LedgerHubView` 增加 4 张入口卡 + 节日横幅 + 冷知识卡。
- 首页接入小鲸鱼头像（可戳）、等级 / 连续天数 FunPill、趣味条、冷知识、节日横幅、金额滚动、下拉刷新喷水；记一笔面板新增贴纸 / 心情选择并在保存后触发庆祝；`TxRow` 显示贴纸角标与心情；`StatsView` 记录「看看数据」；`MarketingShotsView` 增加 `PosterTemplate`（classic/magazine/comic/receipt/arcade）；`DigestView` 增加人格入口、月度彩蛋与最常心情；`StatementImportView` 成功后庆祝。
- `XiaoManWidgets/LedgerWhaleWidgets.swift`：`LedgerWhaleWidget` 支持 systemSmall / systemMedium / accessoryCircular / accessoryRectangular / accessoryInline。

### 13.5 工程化与限制

- `Scripts/CoreSmoke/main.swift` 追加 v3.2 断言块；`Scripts/check.sh` 断言 3.2.0 (320)；`XiaoManTests/InsightsV32Tests.swift` 覆盖小鲸鱼、成就、任务、冷知识 / 节日、人格、贴纸编解码、主题目录。
- 仍在 Linux 环境完成：仅 `swiftc -parse` 语法解析 + Core 编译运行；SwiftUI 层未经过 Xcode 类型检查与模拟器 UI 测试，首次用 Xcode 构建如遇个别签名 / 类型小问题按报错修复即可。WatchApp 仍为独立源码目录，需在 Xcode 中新建 watchOS target 并配置免费签名。


---

## 14. v3.3 生活系统架构增量

### 14.1 Core（纯 Foundation，继续纳入 Linux CoreSmoke）

- `Core/SavingsChallenges.swift`：`ChallengeKind`（daily365 / weekly52 / blindBox）、`ChallengeStamp`、`WishItem`（progress / remaining / isDone）、`SavingsChallengeState`、`SavingsChallengeEngine`（dayOfYear / weekNumber / suggestedAmount / blindBoxAmount 5–88 元 DJB2 哈希 0.5 步长 / hasStamp / addStamp / stamps / totalSaved / currentStreak / addWish / saveToWish / deleteWish / JSON ISO8601 编解码）。注意：愿望存入独立于挑战盖章总额。
- `Core/FinanceTools.swift`：`InstallmentCost`（totalRepay / totalFee / nominalAPR / effectiveAPR 百分数 / monthlyIRR 小数 / isHighCost=effectiveAPR≥24）；`FinanceTools`（`irr(cashflows:)` 二分法 [-0.9999, 10]、`installmentCost`、`installmentCostFromFee`、`planFromMonthlyRate`、`formatPercent`）；`FxTargetStatus` + `FxTargetEngine`（1 外币兑人民币，current ≤ target 命中，gapPercent 为高于目标百分比）；`PrivacyTools`（`maskKey`、`lastFxAlertDayKey`、`maskedSymbol`、`redactedSummary` 不输出任何金额与备注）。
- `Core/Reimbursements.swift`：`ReimburseStatus`（pending / done / refunding / refunded，含 emoji / colorHex / isSettled）、`ReimburseEngine`（total / count / parse）、`ReimburseFile`（[String:String] JSON 编解码）。
- `Core/Subscriptions.swift` 扩展：`subscriptionAnnualTotal`、`subscriptionDailyAverage`、`cancelGuide(for:)` 本地取消 / 降级步骤。

### 14.2 状态层与系统扩展

- `LedgerStore` 扩展：`challenges`（`Challenges.json`）、`reimbursements: [String: ReimburseStatus]`（`Reimbursements.json`）、`fxTargets: [String: Double]`（UserDefaults `xm.fx.targets` JSON Data）；读写方法 `addChallengeStamp / addWish / saveToWish / deleteWish / reimburseStatus / setReimburse / setFxTarget / removeFxTarget / fxTargetStatuses`。三个文件与 `bookFileURL` 同目录，不改 SwiftData 表结构。
- `Shared/LedgerActivity.swift`：ContentState 增加 streakDays / mascotFish / mascotLevel / mascotTitle / mascotAccessory / fedToday；`LedgerLiveActivityManager` 从快照填充；`XiaoManWidgets/LedgerWidgetsPlus.swift` 灵动岛展开 / 紧凑 / 最小与锁屏均显示小鲸鱼，未喂时 `Link(xiaoman://mascot?feed=1)` 投喂。
- `Intents/LedgerIntents.swift`：新增 `TodaySpentIntent`（免开 App 读今日支出）、`OpenMascotIntent`（打开 `xiaoman://mascot`）；`XiaoManShortcuts.appShortcuts` 3 个 App Shortcut。
- `RootView`：`xm.privacy.mask` 开启时在 `scenePhase != .active` 叠 `PrivacyCurtainView`（AuroraBackground + 小鲸鱼锁）；`xiaoman://mascot` 深链打开小鲸鱼页（`?feed=1` 先投喂）；前台 / 启动时检查 `fxTargetStatuses()` 达标且当天未提醒则 toast + success 触感并写入 `xm.fx.alert.day`。

### 14.3 UI 层

- 新建 `Features/Hub/`：`ChallengeView`（三挑战 + 愿望单 + 弹层）、`ReimbursementView`、`InstallmentCalcView`（IRR 计算器）、`ConsumptionMapView`（年度热力日历 + 回放 + 商户榜）、`YearReviewVideoView`（`YearReviewData` / `YearReviewVideoExporter` AVAssetWriter 720×1280 H.264 30fps 15s / `YearReviewFrame` 纯 SwiftUI 动画面板）、`LocalTransferView`（AES-256 `.lgb` 导出 + 文件解密导入）。
- `InstallmentView`：订阅洞察卡（年度 / 日均 / 最近扣款）、涨价提醒（UserDefaults `xm.sub.lastAmounts` 对比上次金额）、每项订阅「指南」→ `SubscriptionGuideSheet`。
- `DebtView/AA`：`AASplitPoster` 440×620pt 纯 SwiftUI 海报，`ImageRenderer` 3x 渲染 `UIImage` + `ShareLink`。
- 隐私：`HomeView` / `StatsView` / `BillsView` / `TxRow` 读取 `@AppStorage(PrivacyTools.maskKey)` 遮罩金额；`ProfileView` 新增开关、复制脱敏月报、版本 3.3.0 (330)。
- 导入与编辑：`StatementImportView` 批量选图最多 10 张逐张 OCR 合并去重；`AddTransactionSheet` 支出可标记报销 / 退款状态并保存。
- `CurrencyView`：汇率目标设置卡 + 监控列表（达标 🎉 / 还差 x% / 删除）。
- 路由：`AppRoute` 与 `HubDestination` 新增 `.challenge / .reimbursement / .installmentCalc / .consumptionMap / .yearVideo / .transfer`，趣味中心功能卡增至 19 张。
- `DesignSystem/Theme.swift`：`XMFont.scaled(_:)` 用 `UIFontMetrics.default.scaledValue` 且上限 1.28x，`amount` / `rounded` 统一切换。
- `Config/Info.plist`：新增 `NSPhotoLibraryAddUsageDescription`（保存年度短片 / 分账海报）。

### 14.4 工程化与已知限制

- 新增 `XiaoManTests/InsightsV33Tests.swift`（10 组单测：挑战周期建议、盲盒确定性、盖章 / 连续 / 愿望、IRR、分期实际年化、按月费率换算、汇率目标、隐私脱敏、报销四态与编解码）；`Scripts/CoreSmoke/main.swift` 追加 v3.3 断言；`Scripts/check.sh` 断言 3.3.0 (330) 与相册写入权限说明。
- Linux 环境仅运行 `swiftc -parse` + Core 编译冒烟，SwiftUI / ActivityKit / AVAssetWriter / WidgetKit 未经 Xcode 类型检查与模拟器 / 真机 UI 测试；首次在 Xcode 打开如遇个别类型或 API 可用性报错，按编译器提示微调即可。WatchApp 仍需在 Xcode 新建 watchOS target。


---

## 15. v3.4 增量架构（14 项工程）

### 15.1 新增 Core 引擎（纯 Foundation，可 Linux CoreSmoke）

| 文件 | 职责 |
| --- | --- |
| `Core/Cashflow.swift` | `CashflowEngine.occurrences(day:from:days:)` 月末日钳制；`events(recurring:installments:now:days:)` 合并周期扣款（id `rec-<ruleId>-<date>`）与未完成分期（每月 10 日、id `inst-<planId>-<dueYM>`）；`upcomingTotal`、`safeToSpend`、`groupedByDate` |
| `Core/SubscriptionDetector.swift` | 归一化备注（小写 a–z + CJK、去数字标点）分组，≥3 笔、最近 8 笔金额 max/min ≤ 1.08、相邻间隔全部 25–35 天；与已有周期同备注 + 金额 ±5% 标 `alreadyTracked`；`healthScore` / `healthLabel` |
| `Core/EnvelopeBudget.swift` | `allocate(income:)` 50-30-20；`envelopes(categories:carry:txs:ym:)` 仅含预算 >0 的支出分类；`rolloverCarry` 只滚存正结余；`rebalanceHints` 超支调拨建议；`EnvelopeCarryFile` 存 `Envelopes.json` |
| `Core/LedgerMerge.swift` | `merge(local:incoming:)` 流水按 id 去重、同 id 内容不同取 `createdAt` 较新并计 `conflicts`；账户 / 分类 / 目标 / 周期只补本地没有的；`decodeIncoming` / `isIdentical` |
| `Core/MerchantRules.swift` | `MerchantRuleBook`（关键词去数字标点取前 12 字小写，最长匹配，最多 60 条）；`ReceiptDetailsParser`（商户 / 日期 / 时间 / 税额 / 实付）；`BankStatementParser.parse(text:)` 逐行日期 + 金额，支持千分位与 ± 号、跳过合计行 |

### 15.2 数据层与服务

- `Data/LedgerStore.swift`：新增 `envelopeCarry`、`envelopeLastYM`、`merchantRules`、`lastMergeReport`；方法 `envelopes(ym:)`、`rolloverEnvelopesIfNeeded(now:)`、`resetEnvelopeCarry()`、`learnMerchantRule(note:categoryId:)`、`merchantCategoryId(for:)`、`mergeIncoming(_:)`、`mergeIncomingJSON(_:)`；`saveTransaction` 新建 / 修改支出时学习商户规则。
- `Services/VoiceEntryManager.swift`：`SFSpeechRecognizer(locale: zh-CN)` 可选 `requiresOnDeviceRecognition`，`AVAudioEngine` 实时识别，`@Published transcript / isRecording / statusText / errorText`，`onTranscript` 回调。
- `Services/PDFStatementService.swift`：PDFKit 提取前 40 页文字 → `BankStatementParser.parse`。
- `Services/LocalMergeManager.swift`：`MCSession`（强制加密）+ `MCNearbyServiceAdvertiser` / `Browser`（serviceType `ledger-merge`），连接后互发本地账本 JSON，`receivedData` 交给 `store.mergeIncomingJSON`。
- `DesignSystem/Theme.swift`：`ThemePalette` 增加 `Codable`，`ThemeManager` 新增 `xm.theme.custom` 自定义调色板、`saveCustom` / `clearCustom`，`XMColor.p` 取 `ThemeManager.shared.pack.palette`。
- `Services/WatchSyncManager.swift` + `WatchApp/LedgerWatch/WatchPayload.swift`：快照新增可选 `mascotLevel / streakDays / fishCount`，旧快照兼容。

### 15.3 UI 层

- `Features/Hub/CashflowCalendarView.swift`：放心花 Hero + 4 miniStat、14/30/60 天切换、按日分组时间线。
- `Features/Hub/BudgetV2View.swift`：`@AppStorage("xm.budget.income")` 月收入 → 三份分配 + 信封列表进度条 + 调拨建议 + 结余清零。
- `Features/Report/InteractiveReportView.swift`：5 页 `TabView(.page)` 月报、3 套 `InteractiveReportStyle`、`InteractiveReportPoster` 420×740pt @3x 长图 + ShareLink。
- `Features/Fun/ThemeEditorView.swift`：4 个 ColorPicker（主色 / 渐变起止 / 页尾底色）+ 3 套预设 + 实时预览。
- `Features/Fun/Whale3DView.swift`：`Whale3DView: UIViewRepresentable`（SceneKit 程序化小鲸鱼，呼吸 / 摆尾 / 喷水 / 皇冠），`Whale3DCard` 嵌入 `MascotView`。
- `Features/Fun/AppIconPickerView.swift`：`AppIconManager` 调 `UIApplication.shared.setAlternateIconName`，四套图标（默认 + 蜜桃 / 抹茶 / 星夜），三套 `.appiconset` 位于 `Resources/Assets.xcassets/`。
- `Features/Hub/MergeCenterView.swift`：附近设备发送 / 寻找、接收数据合并、选 JSON 文件 `fileImporter`、合并报告与商户规则提示。
- 接线：`AppRouter` / `LedgerHubView` 新增 `.cashflow / .budgetV2 / .interactiveReport / .mergeCenter` 四入口；`InstallmentView` 接入自动发现列表 + 订阅健康分；`StatementImportView` 支持 PDF 选择 + 商户规则分类；`QuickAddSheet` 接入语音条；`ThemeShopView` 新增主题编辑器与 App 图标入口；`RootView` 新增 `xiaoman://cashflow` 弹层。
- `Intents/LedgerIntents.swift`：`BudgetRemainingIntent`（只读）、`OpenCashflowIntent`；App Shortcut 增至 5 个。`XiaoManWidgets/LedgerWidgetsPlus.swift`：新增 `LedgerCashflowControl` 控制中心按钮（iOS 18+）。

### 15.4 权限、工程化与限制

- `Config/Info.plist` 新增：`NSMicrophoneUsageDescription`、`NSSpeechRecognitionUsageDescription`、`NSLocalNetworkUsageDescription`、`NSBonjourServices`（`_ledger-merge._tcp`）、`CFBundleAlternateIcons`（AppIconPeach / AppIconMatcha / AppIconMidnight）。
- 测试与流水线：`XiaoManTests/InsightsV34Tests.swift` 7 组单测；`Scripts/CoreSmoke/main.swift` 追加 v3.4 断言；`Scripts/check.sh` 断言 3.4.0 (340)、新权限 / Bonjour / 备选图标；`Scripts/build_unsigned_ipa.sh` 产出 `Ledger-iOS-v<ver>-unsigned.ipa` 与 `.app.zip`；`.github/workflows/ios.yml` 支持 `v*` tag 上传带版本号 artifact；`fastlane/Fastfile` 新增 `screenshots` 与 `release` lane。
- 已知限制（诚实声明）：当前 Linux 环境无 Xcode，仅运行 `swiftc -parse` 与 Core 编译冒烟；SwiftUI / SceneKit / PDFKit / Speech / MultipeerConnectivity / ControlWidget / ActivityKit 未经 Xcode 类型检查与模拟器 / 真机 UI 测试，`screenshots` lane 的坐标点击为占位，需按 `Docs/真机验收清单.md` 在 Mac 上补拍。WatchApp 仍需在 Xcode 手动新建 watchOS target（见 `WatchApp/README.md`）。

---

## 16. v3.5 增量架构（云同步 / 家庭共享 / 投资资产 / 截图自动记账）

### 16.1 新增 Core 引擎（纯 Foundation，可 Linux CoreSmoke）

| 文件 | 职责 |
| --- | --- |
| `Core/Investments.swift` | `InvestmentKind`（基金 / 股票 / 定期存款 / 其他）、`InvestmentHolding`、`InvestmentEngine.cost / marketValue / profit / profitRate / depositProgress / isMatured / summary / allocation / merge / normalized / validate`；定期存款按实际持有天数计单利并在到期后停止增长；`InvestmentFileCodec` 读写 `Investments.json`（ISO8601） |
| `Core/SyncBundle.swift` | `SyncBundle`（schemaVersion / exportedAt / deviceName / ledger / investments）；`SyncBundleCodec` 编码与旧版裸 LedgerData 回退解码；`SyncEngine.merge` 合并账本（`LedgerMergeEngine`）与投资（`InvestmentEngine.merge`）并补 `MergeReport.investmentAdded / investmentUpdated`；`FamilyLedgerCode`（6 位码生成 / 标准化 / recordName / 口令域分离）；`FamilyLedgerCodec`（AES-256-GCM 加解密） |
| `Core/DateKey.swift` | 新增 `isValidKey(_:)` 严格校验 `yyyy-MM-dd`（含 2 月 30 日拒绝） |

### 16.2 数据层与服务

- `Data/LedgerStore.swift`：新增 `investments`（本机 `Investments.json`，由 `investmentURL` 读写）、`revision`（所有落盘改动 +1，驱动自动云同步）、`investmentSummary(now:)`、`saveInvestment(_:)`、`deleteInvestment(id:)`、`makeSyncBundle(deviceName:now:)`、`mergeRemoteBundle(_:)`。
- `Services/CloudSyncManager.swift`：`@MainActor ObservableObject` 单例；`CKContainer(identifier: "iCloud.com.xiaoman.ledger")`；私有库记录 `LedgerSnapshot / current`（字段 `payload` CKAsset、`updatedAt` Date）；公共库家庭记录 `FamilySnapshot / family-<码>`；`refreshAvailability` / `syncNow` / `pushNow` / `syncFamily` / `scheduleAutoSync` / `syncOnForeground`；iCloud 不可用或未登录时全部捕获并给出中文原因，不崩溃。
- `Config/XiaoManLedger.icloud.entitlements`：可选 CloudKit entitlement（默认**不**写入 `project.pbxproj`，保护免费 Apple ID 侧签；开启方法见 `Docs/iCloud同步.md`）。

### 16.3 UI 层与接线

- `Features/Assets/InvestmentView.swift`：Hero（总市值 / 浮盈 / 成本 / 收益率）、资产配置条、持仓列表（定期显示计息进度）、添加 / 编辑 / 删除 sheet（基金 vs 定期字段切换、实时预览、校验错误提示）。
- `Features/Hub/SyncCenterView.swift`：云同步中心（iCloud 状态卡、私有库双向同步 / 自动同步 / 只上传、家庭共享码输入 / 生成 / 同步 / 退出、附近合并与加密传输兜底入口）。
- `Features/Import/StatementImportView.swift`：`init(autoClipboard:)`、读取剪贴板截图按钮、快捷指令 4 步引导卡、`loadClipboardImage()` 复用 Vision OCR → `apply`；`AssetsView` 新增投资入口卡；`RootView` 新增 `showScanImport` 弹层、`xiaoman://scan` 深链、`CloudSyncManager.syncOnForeground` 与 `onChange(of: store.revision)` 自动同步。
- `Intents/LedgerIntents.swift`：新增 `OpenScanImportIntent`（打开 `xiaoman://scan?clipboard=1`）；`XiaoManShortcuts` 增至 6 个（新增「截图记账」）。
- `AppRouter / LedgerHubView`：`AppRoute` 新增 `.investment / .syncCenter`；`HubDestination` 新增同名 case；趣味中心新增「☁️ 云同步与家庭账本」「📈 投资资产」两张卡。
- `Core/L10n.swift`：补云同步 / 家庭共享 / 投资 / 截图记账英文词条。

### 16.4 发布工程、测试与已知限制

- `XiaoManTests/InsightsV35Tests.swift`：6 组单测（投资估值与摘要、校验与合并、同步信封往返与旧版回退、同步引擎合并账本 + 投资、家庭码与加解密、日期键校验）；`Scripts/CoreSmoke/main.swift` 追加 v3.5 断言。
- `Scripts/check.sh`：当时版本断言 3.5.0 (350)，校验 `Config/XiaoManLedger.icloud.entitlements` plist 与 CloudKit 容器，并断言默认 pbxproj 未接入 `CODE_SIGN_ENTITLEMENTS`（保护免费签名）。
- `Scripts/verify_xcode.sh`：Mac + Xcode 26+ 一键跑 Xcode 版本 → `check.sh` → 模拟器编译 → 模拟器单测 → 未签名 IPA。
- `fastlane/Fastfile`：新增 `beta` lane（`xcargs: CURRENT_PROJECT_VERSION=<next>` 临时递增 build 上传 TestFlight，不改仓库版本号）；`release` 文案补 `Docs/iCloud同步.md`。
- 已知限制（诚实声明）：本环境为 Linux，无 Xcode / iOS SDK / CloudKit 运行时，**未**进行 Xcode 类型检查、模拟器 / 真机 UI 验收或真实 CloudKit 读写；`CloudSyncManager` 的 CloudKit API 调用、`InvestmentView` / `SyncCenterView` 的 SwiftUI 类型需在 Mac 上按 `Docs/真机验收清单.md` 验证。CloudKit 与家庭共享需要付费 Apple Developer 账号启用 iCloud Capability；免费 Apple ID 侧载路径自动降级到附近合并 / 加密传输 / 自动备份。

## 17. v3.6 增量架构（资产 / 规则 / 家庭 / 搬家 / 预算 / 报告 / 商店 / 分享扩展）

### 17.1 新增 Core 引擎（纯 Foundation，可 Linux CoreSmoke，已实跑通过）

| 文件 | 职责 |
| --- | --- |
| `Core/Portfolio.swift` | `InvestmentTrade` / `InvestmentTradeKind`（buy / sell / dividend / fee）、`PortfolioSummary`、`PortfolioEngine.validate / normalized / summary / merge`（FIFO 近似已实现收益、分红、手续费、总回报率）、`PortfolioFileCodec`（`InvestmentTrades.json`）；`CreditCardStatus`、`PayoffPlan`、`CreditCardEngine`（最低还款、到期日、额度利用率、健康度、按月 18.25% 估算还清月数）；`NetWorthBreakdown` / `NetWorthPoint` / `NetWorthEngine`（资产 = 可用 + 存钱罐 + 投资，负债 = 信用债 + 未结清借入，6 / 12 月净资产趋势） |
| `Core/AutomationRules.swift` | `RuleMatchField`（merchant / amountRange / category / account）、`AutomationRule`、`RuleApplication`、`AutomationRuleEngine.validate / matches / apply`（仅支出，支持改分类 / 改账户 / 追加 `#tag`）、`AutomationRuleFileCodec`；`RefundMatch` / `RefundMatcher`（同额同账户 30 天内 + 退款关键词 + 商户关键词重叠置信度）；`PriceWatchAlert` / `SubscriptionPriceWatch`（同商户 15–45 天内连续两笔上涨 ≥¥1 且 ≥5%） |
| `Core/FamilyLedger.swift` | `FamilyRole`（owner / adult / teen / viewer）、`FamilyMember`、`FamilySettlement`、`FamilyLedgerState`（成员 / AA / 共同目标 / 共同月预算 / updatedAt）、`FamilyBalance`、`FamilyEngine.ensureOwner / addMember / updateMember / removeMember / validate / addSettlement / markSettled / deleteSettlement / balances / suggestedTransfers / setSharedGoal / setSharedBudget / merge`、`FamilyFileCodec`（`Family.json`） |
| `Core/MigrationCenter.swift` | `MigrationSource`（generic / qianji / yimu / icost / suishouji）、`MigrationMapping`、`MigrationPreview`、`MigrationEngine.parseCSV`（引号 / 逗号 / 换行 / BOM）、`detectSource`、`parseDate`（yyyy-MM-dd / yyyy/M/d / 中文年月日 / M/d/yyyy / yyyyMMdd）、`parseAmount`、`buildPreview`、`filterDuplicates`、`sampleCSV` |
| `Core/BudgetPlan.swift` | `BudgetPlan`（year / annualTotal / quarterly / categoryAnnual / commonMonthly）、`BudgetPeriodProgress`、`BudgetCategoryProgress`、`BudgetPlanEngine.quarterKey / quarterMonths / yearProgress / quarterProgress / monthProgress / categoryProgress / suggestedAnnual / yearlyDailyAllowance`、`BudgetPlanFileCodec`（`BudgetPlan.json`） |
| `Core/WhaleShop.swift` | `WhaleShopItem`、`WhaleShopEngine.shopAccessories`（6 件限定配饰 18–52 鱼干）、`items`、`item / allAccessories / accessory / isOwned / canBuy / buy(state:itemId:)`；购买只扣可花鱼干、不动累计 `totalFish` 与等级 |
| `Core/SyncBundle.swift` + `Core/LedgerMerge.swift` | `SyncBundle` 升 **schemaVersion 2**，新增可选 `investmentTrades` 与 `family`，自定义 `init(from:)` 兼容 v3.5 旧信封；`SyncMergeResult` / `MergeReport` 新增交易合并计数，summary 追加「交易 新增 x / 更新 y」；`SyncEngine.merge` 新增 `localTrades` / `localFamily` 默认参数 |

### 17.2 数据层（`Data/LedgerStore.swift`）

- v3.6 新增持久文件（均与当前账本同目录 `Application Support/Ledger/`）：`InvestmentTrades.json`、`Family.json`、`AutomationRules.json`、`BudgetPlan.json`；`lastMigrationIDs` 为内存态（仅支持本次会话内撤销上次搬家导入）。
- 新增读取 / 变更方法：`portfolioSummary`、`trades(for:)`、`saveInvestmentTrade` / `deleteInvestmentTrade`、`creditCardStatuses`、`netWorthBreakdown` / `netWorthTrend`、`saveAutomationRule` / `deleteAutomationRule` / `toggleAutomationRule`、`refundMatches` / `applyRefundMatch`（给支出备注追加 `#已退款`）、`priceWatchAlerts`、家庭 `ensureFamilyOwner` / `addFamilyMember` / `updateFamilyMember` / `removeFamilyMember` / `addFamilySettlement` / `markFamilySettlementSettled` / `deleteFamilySettlement` / `setFamilySharedGoal` / `setFamilySharedBudget`、`saveBudgetPlan` / `setCategoryAnnualBudget`、`migrationPreview` / `importMigration` / `undoLastMigration`。
- `saveTransaction`（仅新增支出路径）与 `importTransactions` 接入 `AutomationRuleEngine.apply`；`makeSyncBundle` / `mergeRemoteBundle` 已包含投资交易与家庭状态，家庭共享码同步自动带上。

### 17.3 UI 层

| 文件 | 说明 |
| --- | --- |
| `Features/Assets/NetWorthView.swift` | 净资产 Hero、资产构成、6 / 12 月趋势、信用卡体检、投资交易 / 持仓 / IRR 计算器入口 |
| `Features/Assets/InvestmentTradesView.swift` | 累计回报 Hero、交易列表、交易编辑器（类型 / 持仓 / 份额 / 单价 / 金额 / 手续费 / 日期 / 实时预览） |
| `Features/Hub/RulesCenterView.swift` | 规则列表 / 开关 / 编辑 / 删除、规则编辑器（字段 / 关键词或菜单 / 金额区间 / 动作）、退款配对卡、订阅涨价卡 |
| `Features/Hub/FamilyCenterView.swift` | 成员与角色、共同目标 / 共同月预算、余额、最少转账建议、AA 列表与编辑器 |
| `Features/Hub/DataMigrationView.swift` | 来源选择、示例、TextEditor / 文件选择、预检、列映射菜单、错误与预览、导入、撤销 |
| `Features/Hub/BudgetPlanView.swift` | 年度 Hero、季度 / 月度进度、年度 / 季度 / 共同月预算编辑、过去 12 月推荐、分类年度上限 |
| `Features/Report/ReportStudioView.swift` + `Services/ReportPDFService.swift` | A4 PDF 月报（`UIGraphicsPDFRenderer`）+ 每周摘要长图（`ImageRenderer` 3x）+ `ShareLink`；只写临时目录 |
| `Features/Fun/WhaleShopView.swift` | 鱼干商店 6 件限定配饰双列卡片，购买 / 戴上 / 取下 |
| 入口接线 | `AppRouter`、`LedgerHubView`（趣味中心 25 → 33 项）、`AssetsView`、`InvestmentView`、`SyncCenterView`、`RootView`（4 个深链 sheet，并挂 `RouteDestinations` + `hubRouteDestinations` 保证 sheet 内继续可导航）、`Intents/LedgerIntents.swift`（新增 4 个 AppIntent，共 10 个 App Shortcut） |
| 复用路由 | `HubDestinationView` + `HubRouteDestinations`（`LedgerHubView.swift`）：Hub 根页与 v3.6 深链 sheet 共用同一份 33 个目的地映射 |

### 17.4 Share Extension 与工程

- `ShareExtension/ShareViewController.swift`：UIKit 分享扩展，读取图片写入 `UIPasteboard.general.image`，通过 responder chain `openURL:` 打开 `xiaoman://scan?clipboard=1`；无图片时禁用按钮并提示。
- `Config/ShareInfo.plist`：`com.apple.share-services`，支持 1 张图片 / 1 个文件；principal class `$(PRODUCT_MODULE_NAME).ShareViewController`。
- `XiaoManLedger.xcodeproj/project.pbxproj`：4 个 target（`XiaoManLedger` / `XiaoManWidgets` / `XiaoManTests` / `XiaoManShare`）；App 通过 *Embed Foundation Extensions* 嵌入 `XiaoManShare.appex` 并添加 target dependency；Share target 无独立签名配置，沿用自动签名；全工程版本 **3.6.0 (360)**。
- 已知限制：Share Extension 与 App 无 App Group（免费签名约束），依赖剪贴板传递，首次读取可能弹系统粘贴授权；`openURL:` 唤起和 activation rule 需在真机用 `Scripts/verify_xcode.sh` + `Docs/真机验收清单.md` 实测；未实现原生 CKShare、ControlWidget、家庭排行榜、完整英文 UI 本地化与 UI Test target。

### 17.5 测试与静态校验

- `Scripts/CoreSmoke/main.swift`：追加 v3.6 断言（Portfolio / CreditCard / NetWorth / AutomationRules / RefundMatcher / SubscriptionPriceWatch / FamilyEngine / MigrationEngine / BudgetPlan / WhaleShop / SyncBundle v2 与 v3.5 兼容），已通过。
- `XiaoManTests/InsightsV36Tests.swift`：7 组 XCTest（资产与信用、规则 / 退款 / 涨价、家庭、搬家、预算、商店与同步信封），语法解析通过，待 Mac 上 `xcodebuild test`。
- `Scripts/check.sh`：校验 `Config/ShareInfo.plist`、`PrivacyInfo.xcprivacy`、4 个 target、3.6.0 (360)、`XiaoManShare.appex` 嵌入、全部 Swift parse、Core 冒烟；macOS 上 `Scripts/verify_xcode.sh` 额外检查未签名 IPA 内 `PlugIns/XiaoManShare.appex`。
- Docs 新增：`Docs/AppStore上架清单.md`（提审前检查 / 英文文案 / 无障碍 / 隐私 / 分享扩展审核注意）、`Docs/英文文案.md`（App Store 英文元数据与核心术语对照）。


---

## 18. v3.7 增量架构（订阅 / 债务 / 家庭榜单 / 自然语言查账 / 行情多币种 / 系统入口 / 本地化）

### 18.1 纯 Foundation Core

- `Core/SubscriptionPlus.swift`：`SubscriptionPricePoint`、`SubscriptionHistory`、`SubscriptionMonthlyBill`、`SubscriptionAnnualBill`、`SubscriptionIntelligence`（`histories` 按归一化商户聚合 ≥2 笔支出；`annualBill` 已发生 + 未来月份按当前订阅金额预测；`nextChargeDate` / `daysUntilNextCharge` 处理月底 clamp；`split` 1–12 人）。
- `Core/DebtPlanner.swift`：`DebtStrategy(.snowball/.avalanche)`、`DebtPlanInput`、`DebtPlanOrderItem`、`DebtPayoffPlan`、`DebtPlanner`（固定月还款预算模拟：先计月息，再付最低还款，剩余预算按策略集中还款；还清后的最低还款自动滚入下一笔；600 个月上限；预算低于最低合计标记 `feasible=false`）。
- `Core/Debts.swift`：`Debt.dueDateKey: String?`、`DebtMeta(aprPercent, minimumPayment)`、`DebtEngine.daysUntilDue/isOverdue/dueSoon`。Codable 使用 optional 默认 nil，兼容旧数据。
- `Core/FamilyLeaderboard.swift`：`FamilyEngine.leaderboard`（按垫付金额 → 结清笔数排名）、`FamilyEngine.monthlyReport(ym:)`。
- `Core/NaturalQuery.swift`：`QueryScope` / `QueryKind` / `QueryRequest` / `QueryAnswer` / `NaturalQueryEngine.parse/answer/filter/range`；纯离线中文解析，不调用任何模型或网络；`answer` 接收 `data + investments + debts`，净资产 = 账户净额 + 投资市值 + 应收 − 待还。
- `Core/AssetQuotes.swift`：`QuoteCenterEngine.parse/preview/apply`（`CODE=PRICE` / 逗号 / 空格；只更新非定存持仓，返回 updated/skipped）；`FXRateSnapshot`、`FXHistoryEngine.record/series/change`。
- `Core/Investments.swift`：`InvestmentHolding.currency: String?`；`InvestmentEngine.cost/marketValue/profit/profitRate/summary/allocation` 增加 `rateOverrides: [String: Double] = [:]` 参数（默认空，向后兼容），外币持仓按 `CurrencyBook.rate` 折算为人民币。

### 18.2 Store 持久化

- `LedgerStore` 新增 `FXHistory.json`（`[FXRateSnapshot]`）与 `DebtMeta.json`（`[String: DebtMeta]`）；`fxHistory`、`debtMeta` 为 `private(set)`。
- 方法：`debtMeta(for:)`、`setDebtMeta`、`setDebtDueDate`、`debtPlan(strategy:monthlyBudget:)`、`debtDueSoon`、`applyQuoteImport`、`recordFXSnapshot`、`fxSnapshots(for:)`、`familyLeaderboard`、`familyMonthlyReport`、`naturalQuery`；`addDebt` 增加可选 `dueDateKey` 默认 nil；`investmentSummary` 传入 `fxOverrides`。
- 旧 v3.6 数据兼容：新增可选字段 / 新文件缺失时回退默认；不改变 `SyncBundle` schema（v3.7 暂未把 FX 历史与 DebtMeta 写入云信封，列入 v3.8）。

### 18.3 UI 路由

- `SubscriptionPlusSection` 嵌入 `InstallmentView`（年度账单、价格历史、扣款倒计时、家庭分摊）。
- `DebtPlannerSection` + `DebtMetaSheet` 嵌入 `DebtView`；新增债务到期日录入与逾期徽标。
- `FamilyBoardSection` 嵌入 `FamilyCenterView`（贡献榜、家庭月报、系统分享）。
- `QueryCenterView` 新增 `HubDestination.queryCenter` 与 `AppRoute.queryCenter`，趣味中心扩至 **34 项**；`RootView` 新增 `xiaoman://ask` 深链弹层。
- `InvestmentView` 新增批量行情入口与 `QuoteImportSheet`，编辑持仓新增币种菜单；`CurrencyView` 新增汇率历史卡片。
- Widget：`LedgerAskWidget`（systemSmall / systemMedium，深链 `xiaoman://ask`）；控制中心新增 `LedgerAskControl`、`LedgerBudgetControl`、`LedgerReportControl`，并把 `LedgerCashflowControl` 一并注册进 `XiaoManWidgetsBundle`。
- Intents：`AddIncomeIntent`、`AskLedgerIntent`、`DebtDueIntent`、`OpenAskCenterIntent`；AppShortcuts 仍保持 10 个（Apple 上限）。

### 18.4 本地化与测试

- `XiaoManLedger/Resources/Localizable.xcstrings`（sourceLanguage `zh-Hans`）：401 条英文翻译，其中短静态 UI 384/384 全覆盖；长说明段落未全译时由 Xcode / 系统回退中文。
- `Config/Info.plist`：`CFBundleDevelopmentRegion = zh-Hans`，`CFBundleLocalizations = [zh-Hans, en]`。
- `Core/L10n.swift` 词表扩到 119 条（去重后）。
- `Scripts/check.sh` 升 v3.7：断言 3.7.0/370、4 targets、Info.plist 本地化、xcstrings ≥390 条已翻译、CoreSmoke v3.7。
- `Scripts/CoreBench/main.swift` + `Scripts/core_bench.sh`：1 万笔流水基准；Linux Swift 6.1 -O 实测：monthStats 0.80ms、expenseSlices 0.79ms、naturalQuery 分类 0.21ms、top 分类 1.88ms、subscription histories 3.87ms、netWorth trend 5.23ms。
- `XiaoManTests/InsightsV37Tests.swift`、`PerformanceV37Tests.swift` 仅通过 `swiftc -parse`，需 Mac + Xcode 运行。

### 18.5 已知边界（v3.8 候选）

- Mac / Xcode 编译、真机双机、免费/付费签名验证在本环境无法执行；步骤见 `Docs/Mac真机验收与双机测试.md`。
- 原生 CKShare 家庭共享未启用（付费开发者账号 + iCloud 容器与免费侧载硬约束冲突），当前提供 6 位共享码 + AES-256 加密信封与系统分享月报；评估步骤见手册。
- Watch App 正式 target 与 UI Test target 未写入 pbxproj（Linux 无法验证 watchOS/UITest 构建设置），源码与 5 步接入手册已提供。
- 英文本地化覆盖全部短控件与 v3.7 新页面，约 376 条长说明静态串仍回退中文；动态插值文案的本地化列入 v3.8（需改用 LocalizedStringResource）。
- `FXHistory` / `DebtMeta` / 投资持仓 `currency` 尚未纳入 `SyncBundle` v2，下次升级 schema 3 加入。


---

## 19. v3.8 生态工程架构（3.8.0 / build 380）

### 19.1 Core 新增模块

| 文件 | 职责 |
| --- | --- |
| `Core/SyncV3.swift` | `SyncV3Engine`：借还款（取已还更多、保留到期日）、分期（取 paidMonths 较大值）、汇率覆盖（远端优先）、汇率历史（`FXHistoryEngine.record` 合并保留 180 条）、债务元数据（非默认覆盖）、`upgraded` 自动升 schema 3 |
| `Core/BackupV3.swift` | `BackupArchive` + `BackupArchiveCodec`（FNV-1a 64 校验和、明文/加密自适应、兼容旧 JSON 与 SyncBundle）；`BackupInspector` 类型识别与问题报告；`DataMigrationV3.audit/repair/legacyBundleJSON/makeLedgerForMigrationTest`；`BackupCodec.encodeCSV2` |
| `Core/LocalizationPlus.swift` | `LedgerLocale` 中英货币/紧凑金额/百分比/日期/相对日期格式化；`L10n.v38Table` 与 `t38` |
| `Core/SmartEntry.swift` | `SmartEntryEngine` 中文数字归一化、批量分段、显式分类/账户/收入/N 天前解析、`SmartEntryDraft`、`txDraft` |
| `Core/BillRadar.swift` | `BillRadarEngine` 周期账单检测与统一提醒流（借还款、周期、雷达、预算、存钱、涨价） |
| `Core/BudgetForecast.swift` | `BudgetForecastEngine` 月底预测、安全日花费、风险分级、分类预测、存钱节奏、债务承诺，月预算口径与 `BudgetPlanEngine.monthProgress` 一致（共同月预算 > 月总预算 > 年均） |
| `Core/RuleEngineV3.swift` | `RulePriorityEngine` 上移/下移/指定位置；`RuleSandboxEngine.preview/applyToHistory/undo` 只读试运行、幂等应用、可撤销 |
| `Core/ReportV3.swift` | `ReportV3Engine` 商户归并榜、环比、同比、年度亮点、分享文案 |
| `Core/SceneBooks.swift` | `BookScene` 5 场景模板与 `SceneBookEngine` 生成专属账本数据；`LedgerBook.scene` |
| `Core/LedgerIndex.swift` | 预聚合索引：按年月 `MonthStats`、分类月合计、关键词搜索、分类切片 |
| `Core/LockPolicy.swift` | `AutoLockPolicy` 0/30/60/300 秒策略；`LedgerSettings.autoLockSeconds` |

### 19.2 Store 扩展（`Data/LedgerStore.swift` 末尾 extension）

- 同步：`makeSyncBundle` 附带 debts/installments/fxOverrides/fxHistory/debtMeta；`mergeRemoteBundle` 8 类变化检测并写回书架 / 债务 / 汇率文件；`syncCoverageSummary()`。
- 备份：`exportFullBackup(password:)`、`inspectBackup`、`restoreFullBackup`、`applySyncBundle`、`backupAudit`、`repairCurrentData`、`restoreLatestValidAutoBackup`、`exportCSV2`、`runMigrationDrill`。
- 智能记账：`smartEntryPreview`、`commitSmartEntries`、`undoLastSmartEntry`、`canUndoSmartEntry`。
- 提醒与预算：`reminderItems`、`detectedBills`、`adoptDetectedBill`、`budgetReportV4`。
- 规则：`ruleSandbox`、`applyRuleSandboxToHistory`、`canUndoRuleApply`、`undoRuleApply`、`moveAutomationRule`、`setAutomationRulePriority`。
- 报告与场景：`merchantRanking`、`monthComparisonV3`、`yearOverYearV3`、`annualHighlights`、`annualShareText`；`addBook(..., scene:)` 使用 `SceneBookEngine.makeData`。
- 安全：`setAutoLockSeconds`。

### 19.3 UI 接入

- 新增 `Features/Hub/V38Pages.swift`：`SmartEntryV38View`、`ReminderCenterV38View`、`ReportV38View`、`BackupCenterV38View`，以及嵌入卡片 `BudgetV38Card`、`RuleSandboxV38Card`、`SceneBookV38Card`。
- `AppRouter` 新增 `.smartEntryV38/.reminderCenterV38/.reportV38/.backupCenterV38`；`HubDestination` 同步新增 4 个入口，趣味中心扩至 **38 项**。
- `RootView`：`xiaoman://say`（可带 `?text=` 预填待处理）、`xiaoman://reminders`、`xiaoman://report3`、`xiaoman://backup`；后台记录时间戳，回前台按 `autoLockSeconds` 决定是否重新锁定。
- `BookShelfView` 嵌入场景模板；`BudgetPlanView` 嵌入预算 4.0 预测；`RulesCenterView` 增加优先级 ↑↓ 与沙盒卡片；`ReportStudioView` 嵌入报告 3.0；`DataToolsView` 与 `ProfileView` 增加备份体检入口；加密导出/导入切换到完整归档。
- `NotificationScheduler` 新增 `ledger.radar.*` 前缀，按提醒日期 09:30 调度最多 6 条即将到期提醒。

### 19.4 验证与已知边界

- Linux 已实跑：`SWIFTC=/tmp/swift/usr/bin/swiftc bash Scripts/check.sh`（ALL CHECKS PASSED）、`Scripts/core_smoke.sh`（CORE SMOKE PASSED v3.8）、`Scripts/core_bench.sh`（10 万笔索引构建 25.2ms、预聚合月统计 <0.01ms、关键词搜索 109.68ms）；Core + Data 用临时桩做 `swiftc -typecheck`，Store 无 v3.8 类型错误。
- 未在 Linux 执行：Xcode 全量编译 SwiftUI / WidgetKit / Share Extension、模拟器 UI、真机、免费与付费签名、Double-device 实测；由 `Scripts/acceptance_sim.sh`、`Scripts/verify_xcode.sh`、`.github/workflows/ios-acceptance.yml` 在 macOS runner 上自动完成编译 + 单测 + 启动截图 + 未签名 IPA。
- 英文本地化覆盖 483 条目录词条；仍有大量长说明 / 动态插值字符串直接写中文，未做 `LocalizedStringResource` 全量迁移。
- 场景账本「周/双周/年」雷达账单仅展示，不自动转周期规则；仅月/周可一键转。
- UI Test target 仍未写入 pbxproj；自动验收包为构建 + 单测 + 启动截图 + IPA 产物。
