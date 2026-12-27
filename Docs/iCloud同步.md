# Ledger v3.7 · iCloud / CloudKit 同步与家庭共享账本开启指南

v3.5 起已内置完整的 CloudKit 同步代码，v3.6 将同步信封升级到 schemaVersion 2（`Services/CloudSyncManager.swift` + `Core/SyncBundle.swift`），
但**默认没有把 iCloud entitlement 写进 Xcode 工程**：免费 Apple ID（Personal Team）不支持 iCloud / CloudKit 能力，
如果默认启用会导致免费侧载签名失败。所以代码默认走「可用则同步，不可用则给出提示并回退到附近合并 / 加密传输」。

## 1. 三种同步方式怎么选

| 方式 | 是否需要付费账号 | 是否需要 iCloud | 适用场景 |
| --- | --- | --- | --- |
| 附近设备合并（v3.4） | 否 | 否 | 两台 iPhone 面对面，直连去重合并，免费侧载首选 |
| 加密传输 / JSON 备份 | 否 | 否 | 隔空投送 `.lgb` / JSON，或手动备份恢复 |
| CloudKit 私有库同步（v3.5） | **是**（iCloud Capability） | 是 | 同一 Apple 账户的多台 iPhone 自动对齐 |
| 家庭共享账本（v3.5） | **是**（CloudKit 公共库） | 是 | 情侣 / 家庭用 6 位共享码异步共享；内容 AES-256-GCM 加密 |

> 如果没有付费 Apple Developer 账号：继续用「附近设备合并 + 加密传输」，或把 `Config/XiaoManLedger.icloud.entitlements` 留作将来升级用；**不要**为了 iCloud 去改默认签名设置。

## 2. 在 Xcode 开启 CloudKit（Mac + Xcode 26+）

1. 用付费 Apple Developer 账号登录 Xcode → Settings → Accounts；在 `XiaoManLedger` target → Signing & Capabilities 选择 Team。
2. 点 **+ Capability** → 添加 **iCloud** → 勾选 **CloudKit** → 添加 Container：`iCloud.com.xiaoman.ledger`。
   - 如果 Xcode 自动生成了 `XiaoManLedger/XiaoManLedger.entitlements`，确认其中包含：
     - `com.apple.developer.icloud-services` = `CloudKit`
     - `com.apple.developer.icloud-container-identifiers` = `iCloud.com.xiaoman.ledger`
   - 也可以直接把 Target 的 `CODE_SIGN_ENTITLEMENTS` 指向本仓库的 `Config/XiaoManLedger.icloud.entitlements`。
3. 登录 [CloudKit Console](https://icloud.developer.apple.com/)，选择 Container `iCloud.com.xiaoman.ledger`，在 **Schema** 里创建两个 Record Type（开发环境）：
   - `LedgerSnapshot`：字段 `payload`（Asset）、`updatedAt`（Date）；私有数据库（Private Database）。
   - `FamilySnapshot`：字段 `payload`（Asset）、`updatedAt`（Date）；公共数据库（Public Database）。
4. 公共数据库权限：`FamilySnapshot` 需要登录用户可创建 / 写入 / 按 Record ID 读取（Record Name 为 `family-<共享码哈希>`）。
   建议在 Security Roles 里给 `_icloud`（Authenticated）Read/Write 权限，`_world` 不给读；数据本身是 AES-256-GCM 密文，且共享码只作口令、不写进 Record。
5. 点 **Deploy Schema Changes to Production**（提审 / TestFlight 前必须做，否则正式包读写会报错）。
6. 在 App 内：我的 → 趣味中心 → ☁️ 云同步与家庭账本 → 检查 iCloud 状态 → 立即双向同步 / 生成共享码后同步共享账本。

命令行侧也可以检查 entitlement 是否进入签名：

```bash
codesign -d --entitlements :- build/Release-iphoneos/XiaoManLedger.app
```

## 3. 同步逻辑（为什么不会互相覆盖）

- 每次「立即双向同步」= **拉取云端 → 与本机合并 → 上传合并结果**。
- 账本合并走 `LedgerMergeEngine`：流水按 `id` 去重；同 `id` 内容不同取 `createdAt` 较新的一条并计冲突；
  本地缺失的账户 / 分类 / 目标 / 周期规则自动补入。
- 投资持仓走 `InvestmentEngine.merge`：按持仓 `id` 去重，同 `id` 取 `updatedAt` 较新的一份。
- 投资交易（`investmentTrades`）按交易 `id` 去重，同 id 取 `createdAt` 较新；家庭账本 2.0（`family`：成员 / AA / 共同目标 / 共同预算）按成员与记录 `id` 合并，AA 的 `settled=true` 优先保留。
- 家庭共享同样「拉取 → 合并 → 回传」，所以双方各自新增的流水、投资交易与家庭 AA 都会保留；同一笔被双方同时改，较新的修改生效。
- `SyncBundle` v3.6 schemaVersion = 2；解码自定义 `init(from:)` 兼容 v3.5 旧信封（缺失的交易 / 家庭字段按空处理）。
- 旧版裸 `LedgerData` 备份也能被 `SyncBundleCodec.decode` 识别（投资 / 交易 / 家庭为空），不会让老备份失效。

## 4. 常见报错

| 提示 | 原因 | 处理 |
| --- | --- | --- |
| 当前签名未启用 iCloud 能力或容器不可用 | 免费 Apple ID / 未添加 iCloud Capability / Container 不匹配 | 按上面第 2 节开启；免费侧载继续用附近合并 |
| 请先登录 iCloud | 系统没登录 Apple 账户 | 设置 → Apple 账户 登录 |
| CloudKit 公共数据库权限不足 | `FamilySnapshot` 公共库 Security Roles 不允许读写 | CloudKit Console 给 `_icloud` 读写权限并 Deploy |
| 共享账本同步失败：口令不对 | 共享码输错，或云端记录不是这个码生成的 | 核对 6 位共享码（不含 0 O 1 I） |
| 同步失败：网络不可用 | 离线 / CloudKit 限流 | 稍后重试；本地账本不受影响 |

## 5. 隐私

- 私有库只存在你自己的 iCloud 私有数据库，其他 App / 开发者不可见。
- 家庭共享记录只存加密后的 `payload`（AES-256-GCM，口令 = `ledger-family-v1-<共享码>` 经 5000 轮 SHA-256 派生），云端与 Ledger 服务器都看不到明文金额、备注和持仓。
- 免费侧载路径（附近合并 / `.lgb`）完全不联网；`NSLocalNetworkUsageDescription` 与 Bonjour 仅用于附近合并。

## 6. v3.7 数据与原生 CKShare 说明

- v3.7 新增 `FXHistory.json`（汇率快照）、`DebtMeta.json`（债务利率/最低还款）、`InvestmentHolding.currency`（持仓计价币种）与 `Debt.dueDateKey`（到期日）。其中持仓币种与债务到期日随投资/家庭或本机账本持久化；`FXHistory` 与 `DebtMeta` 目前只存本机，尚未写入 `SyncBundle` v2，计划在 v3.8 schema 3 纳入云同步。
- 原生 CKShare 家庭共享需要付费 Apple Developer 账号与 iCloud 容器；与「免费 Apple ID 侧载可用」约束冲突，因此默认构建不启用。家庭 2.0 继续使用 **6 位共享码 + AES-256-GCM 加密信封**，并新增家庭贡献榜与可分享月报。
- 如你自行使用付费账号启用 CloudKit：按第 2 节勾选 iCloud → CloudKit → 添加容器 `iCloud.com.xiaoman.ledger`，在 Signing & Capabilities 关联 `Config/XiaoManLedger.icloud.entitlements`；CKShare 面板仍需额外实现 `UICloudSharingController` 或 SwiftUI `CloudSharingView`，并按 Apple 文档配置 `CKShare` 元数据，建议在独立分支验证，不影响免费主线。
