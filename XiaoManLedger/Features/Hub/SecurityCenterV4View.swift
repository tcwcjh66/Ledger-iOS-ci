import SwiftUI

// MARK: - 数据安全 3.0：账本体检 + 一键修复 + 本机加密保险箱 + 自动备份恢复

struct SecurityCenterV4View: View {
    @Environment(LedgerStore.self) private var store
    @AppStorage(PrivacyTools.maskKey) private var privacyMask = true

    @State private var message: String?
    @State private var vaultFiles: [URL] = []
    @State private var pendingVault: URL?
    @State private var showAutoRestoreConfirm = false
    @State private var lastRepairFixed: Int?

    private var report: DataAuditReport { DataSafetyGuard.audit(store.data) }
    private var backups: [URL] {
        store.autoBackups().sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    var body: some View {
        let r = report
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("数据安全 3.0")
                    heroCard(r)
                    auditCard(r)
                    vaultCard
                    backupCard
                    privacyCard
                    schemaCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { refreshVaultList() }
        .confirmationDialog("恢复这份本机保险箱？", isPresented: Binding(
            get: { pendingVault != nil },
            set: { if !$0 { pendingVault = nil } }
        ), presenting: pendingVault) { url in
            Button("恢复（覆盖当前账本）", role: .destructive) {
                if let err = DataSafetyGuard.restoreDeviceVault(url, store: store) {
                    message = "❌ \(err)"
                } else {
                    message = "✅ 已从 \(displayName(url)) 恢复"
                    Haptics.success()
                }
                pendingVault = nil
            }
            Button("取消", role: .cancel) { pendingVault = nil }
        } message: { url in
            Text("会用 \(displayName(url)) 整体替换当前账本。当前账本如果重要，请先点「加密保存当前账本」。")
        }
        .confirmationDialog("从最近的自动备份恢复？", isPresented: $showAutoRestoreConfirm) {
            Button("恢复最近自动备份", role: .destructive) {
                guard let url = backups.first else { return }
                if let err = store.restoreAutoBackup(url) {
                    message = "❌ \(err)"
                } else {
                    message = "✅ 已从自动备份恢复：\(url.lastPathComponent)"
                    Haptics.success()
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("自动备份是每天首次打开 App 时生成的完整快照，恢复会覆盖当前数据。")
        }
    }

    private func displayName(_ url: URL) -> String {
        let ts = url.lastPathComponent
            .replacingOccurrences(of: "ledger-safe-", with: "")
            .replacingOccurrences(of: ".lgv", with: "")
        if let sec = Double(ts) {
            return Date(timeIntervalSince1970: sec).formatted(date: .abbreviated, time: .shortened)
        }
        return url.lastPathComponent
    }

    // MARK: 顶部

    private func heroCard(_ r: DataAuditReport) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("🛡️ Ledger 数据安全").font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                Spacer()
                FunPill(text: r.score >= 90 ? "健康" : (r.score >= 70 ? "需留意" : "建议修复"), emoji: r.score >= 90 ? "✅" : "🩺", index: r.score >= 90 ? 1 : 2)
            }
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text("\(r.score)").font(XMFont.rounded(44, weight: .heavy)).foregroundStyle(.white)
                Text("健康分").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(.white.opacity(0.9))
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(r.txCount) 笔流水").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                    Text("AES-256-GCM · SHA-256 校验").font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white.opacity(0.78))
                }
            }
            Text(r.summary).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.94)).lineSpacing(2)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    // MARK: 体检

    private func auditCard(_ r: DataAuditReport) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Text("🩺").font(.system(size: 17))
                Text("账本体检").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("实时扫描").font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
            if r.issues.isEmpty {
                HStack(spacing: 10) {
                    Text("✅").font(.system(size: 22))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("没有发现异常").font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        Text("重复 ID、悬空账户/分类、非法金额、坏日期、未来日期都已检查通过。")
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(11)
                .background(XMColor.teal.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                ForEach(r.issues) { issue in
                    HStack(alignment: .top, spacing: 9) {
                        Text(issue.severity == .critical ? "🔴" : (issue.severity == .warning ? "🟠" : "🔵")).font(.system(size: 14))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(issue.title).font(.system(size: 13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                Text("×\(issue.count)").font(.system(size: 11, weight: .heavy)).foregroundStyle(XMColor.textTertiary)
                                if !issue.autoFixable {
                                    Text("仅提示").font(.system(size: 10, weight: .bold)).foregroundStyle(XMColor.orange)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(XMColor.orange.opacity(0.12), in: Capsule())
                                }
                            }
                            Text(issue.detail).font(.system(size: 11.8, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    if issue.id != r.issues.last?.id { Divider().opacity(0.25) }
                }
                if r.fixableCount > 0 {
                    GlassPrimaryButton("一键修复 \(r.fixableCount) 处异常", systemImage: "wrench.and.screwdriver.fill", isEnabled: true) {
                        let res = store.runDataSafetyRepair()
                        lastRepairFixed = res.fixed
                        message = res.fixed > 0 ? "✅ 已自动修复 \(res.fixed) 处问题，修复后健康分 \(DataSafetyGuard.audit(store.data).score)" : "账本不需要修复"
                        if res.fixed > 0 { Haptics.success() }
                    }
                }
            }
            if let lastRepairFixed, lastRepairFixed > 0 {
                Text("上次修复：\(lastRepairFixed) 处 · 修复只处理重复 ID、非法金额、悬空引用与坏日期，不会动正常账单。")
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
            }
            if let message {
                Text(message).font(.system(size: 12.2, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    // MARK: 本机加密保险箱

    private var vaultCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Text("🔐").font(.system(size: 17))
                Text("本机加密保险箱").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "Keychain 密钥", emoji: "🗝️", index: 4)
            }
            Text("把当前账本用设备专属密钥加密（AES-256-GCM + 盐 + 5000 轮派生 + SHA-256 完整性校验）后存进 App 私有目录，最多保留最近 3 份，可一键回滚。")
                .font(.system(size: 12.2, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            GlassPrimaryButton("加密保存当前账本", systemImage: "lock.shield.fill", isEnabled: !store.data.transactions.isEmpty) {
                if let err = DataSafetyGuard.saveDeviceVault(store: store) {
                    message = "❌ \(err)"
                } else {
                    message = "✅ 已加密保存，本机保险箱共 \(DataSafetyGuard.listDeviceVaults().count) 份"
                    Haptics.success()
                    refreshVaultList()
                }
            }
            if store.data.transactions.isEmpty {
                Text("当前账本为空，先记一笔再保存保险箱。").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            }
            if vaultFiles.isEmpty {
                Text("还没有保险箱备份。").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            } else {
                ForEach(vaultFiles, id: \.path) { url in
                    HStack(spacing: 10) {
                        Text("🧰").font(.system(size: 18))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(displayName(url)).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                            Text("\(fileSize(url)) · AES-256-GCM · 完整性校验")
                                .font(.system(size: 11)).foregroundStyle(XMColor.textTertiary)
                        }
                        Spacer(minLength: 0)
                        Button("恢复") { pendingVault = url }
                            .font(.system(size: 12.5, weight: .bold)).foregroundStyle(XMColor.blue)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(XMColor.blue.opacity(0.10), in: Capsule())
                            .buttonStyle(.plain)
                    }
                    if url != vaultFiles.last { Divider().opacity(0.25) }
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func refreshVaultList() {
        vaultFiles = DataSafetyGuard.listDeviceVaults()
    }

    private func fileSize(_ url: URL) -> String {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if size < 1024 { return "\(size) B" }
        return String(format: "%.1f KB", Double(size) / 1024)
    }

    // MARK: 自动备份 / 崩溃恢复

    private var backupCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Text("🕰️").font(.system(size: 17))
                Text("自动备份与崩溃恢复").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("\(backups.count) 份").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
            if let latest = backups.first {
                HStack(spacing: 10) {
                    Text("📦").font(.system(size: 18))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("最近自动备份").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                        Text(latest.lastPathComponent).font(.system(size: 11)).foregroundStyle(XMColor.textTertiary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Button("恢复") { showAutoRestoreConfirm = true }
                        .font(.system(size: 12.5, weight: .bold)).foregroundStyle(XMColor.blue)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(XMColor.blue.opacity(0.10), in: Capsule())
                        .buttonStyle(.plain)
                }
            } else {
                Text("还没有自动备份，每天首次打开 App 会自动生成一份。")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            }
            Text("启动守卫会记录每次启动 / 退到后台状态；若上次异常退出，会提示你优先做一次账本体检或从备份恢复。")
                .font(.system(size: 11.8, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            NavigationLink(value: HubDestination.recycleBin) {
                HStack(spacing: 8) {
                    Text("🗑️").font(.system(size: 15))
                    Text("回收站：30 天内删掉的流水可找回")
                        .font(.system(size: 12.8, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(Color.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    // MARK: 隐私与迁移

    private var privacyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🙈").font(.system(size: 17))
                Text("隐私遮罩增强").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
            }
            Toggle(isOn: $privacyMask) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("金额隐私遮罩").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                    Text("首页和列表金额显示为 ••••，点眼睛图标临时查看").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
            }
            .tint(XMColor.blue)
            HStack(spacing: 8) {
                Text(store.settings.faceIDLock ? "🟢 Face ID 应用锁已开启" : "⚪️ Face ID 应用锁未开启")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                Spacer()
                Text("退到后台自动上锁：\(store.settings.autoLockSeconds == 0 ? "立即" : "\(store.settings.autoLockSeconds) 秒")")
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var schemaCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("🧬 数据迁移与版本健康").font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            Text("当前账本 schema v\(store.data.schemaVersion) · \(store.data.transactions.count) 笔流水 · \(store.data.accounts.count) 个账户 · \(store.data.categories.count) 个分类")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            Text("旧版 v2 / v3 备份与同步信封会在导入时自动补齐新字段；体检与同步合并都有回归测试保护。")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }
}