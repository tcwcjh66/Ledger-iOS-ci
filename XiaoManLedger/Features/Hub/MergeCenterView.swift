import SwiftUI
import UniformTypeIdentifiers

// MARK: - v3.4 多设备账本合并中心：附近设备直连（MultipeerConnectivity）+ 隔空投送 / 文件合并

struct MergeCenterView: View {
    @Environment(LedgerStore.self) private var store
    @StateObject private var nearby = LocalMergeManager()
    @State private var showFilePicker = false
    @State private var message: String?
    @State private var report: MergeReport?

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("合并账本")
                    introCard
                    nearbyCard
                    if let received = nearby.receivedData {
                        receivedCard(data: received)
                    }
                    fileCard
                    if let report {
                        reportCard(report)
                    }
                    if let message {
                        Text(message).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.orange)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12).glassCard(radius: 18)
                    }
                    ruleCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .fileImporter(isPresented: $showFilePicker, allowedContentTypes: [.json, .data], allowsMultipleSelection: false) { result in
            handleFile(result)
        }
        .onDisappear { nearby.stopAll() }
    }

    private var introCard: some View {
        HStack(spacing: 12) {
            Text("📡").font(.system(size: 26))
                .frame(width: 50, height: 50)
                .background(XMColor.funGradients[1], in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text("两台 iPhone 的账本合二为一").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Text("不注册账号、不上云：同一 Wi‑Fi / 蓝牙附近直连互传，或隔空投送 JSON 备份后选择合并；重复流水自动去重。")
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var nearbyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("📶 附近设备直连").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "无需服务器", emoji: "🔒", index: 2)
            }
            HStack(spacing: 6) {
                Circle().fill(nearby.isAdvertising || nearby.isBrowsing ? XMColor.green : XMColor.textTertiary.opacity(0.4)).frame(width: 8, height: 8)
                Text(nearby.statusText).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            }
            HStack(spacing: 10) {
                GlassSecondaryButton("发送我的账本", systemImage: "antenna.radiowaves.left.and.right") {
                    nearby.clearReceived(); report = nil; message = nil
                    guard let payload = store.exportJSON() else { message = "当前账本导出失败，请稍后再试"; return }
                    nearby.startAdvertising(payload: payload)
                    Haptics.tap()
                }
                GlassSecondaryButton("寻找附近账本", systemImage: "dot.radiowaves.left.and.right") {
                    nearby.clearReceived(); report = nil; message = nil
                    guard let payload = store.exportJSON() else { message = "当前账本导出失败，请稍后再试"; return }
                    nearby.startBrowsing(payload: payload)
                    Haptics.tap()
                }
            }
            if nearby.isAdvertising || nearby.isBrowsing {
                GlassSecondaryButton("停止连接", systemImage: "stop.circle", tint: XMColor.orange) {
                    nearby.stopAll()
                }
            }
            Text("用法：两台 iPhone 都打开本页 → 一台点「发送我的账本」，另一台点「寻找附近账本」→ 连接后自动互传，收到后点「合并到当前账本」。首次使用请允许「本地网络」权限。")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func receivedCard(data: Data) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🎁").font(.system(size: 20))
                Text("收到来自 \(nearby.receivedFrom ?? "附近设备") 的账本").font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            Text("大小 \(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)) · 点击合并会按流水 ID 去重，同一笔冲突取较新版本，不会删除你本机独有的记录。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            CandyButton(title: "合并到当前账本", emoji: "🔀", index: 1) {
                let err = store.mergeIncomingJSON(data)
                if let err { message = err } else {
                    report = store.lastMergeReport
                    message = nil
                    Haptics.success()
                    nearby.clearReceived()
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var fileCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("📂").font(.system(size: 20))
                Text("从备份文件合并").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            Text("对方在「我的 → 导出 JSON 备份」后隔空投送 / 微信发给你，在这里选择文件即可合并；重复的流水会跳过，只把对方独有的记录加进来。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            GlassSecondaryButton("选择 JSON 备份文件", systemImage: "doc.badge.plus") {
                showFilePicker = true
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func reportCard(_ r: MergeReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("✅").font(.system(size: 18))
                Text("合并完成").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            Text(r.summary).font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            if r.incomingOnlyAccounts + r.incomingOnlyCategories + r.incomingOnlyGoals + r.incomingOnlyRecurring > 0 {
                Text("另外补入了对方独有的 账户 \(r.incomingOnlyAccounts) / 分类 \(r.incomingOnlyCategories) / 目标 \(r.incomingOnlyGoals) / 周期 \(r.incomingOnlyRecurring) 项")
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            }
            Text("当前账本共 \(store.data.transactions.count) 笔流水").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var ruleCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("🐳").font(.system(size: 22))
            Text("合并规则：① 流水按 ID 去重，相同 ID 且内容不同时取 createdAt 更新的一条；② 账户 / 分类 / 目标 / 周期以本机为准，仅补充本机没有的；③ 本机设置与主题不变。建议合并前先在「数据与备份」导出一次 JSON。加密 .lgb 需先在「加密传输」解密导入，或导出明文 JSON 再合并。")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }

    private func handleFile(_ result: Result<[URL], Error>) {
        message = nil; report = nil
        guard let url = try? result.get().first else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let raw = try? Data(contentsOf: url) else { message = "读取文件失败，换一个文件试试"; return }
        if BackupCrypto.isEncrypted(raw) {
            message = "这是加密的 .lgb 账本：请先到「加密传输」输入口令解密，或用对方导出的明文 JSON 备份来合并。"
            return
        }
        let err = store.mergeIncomingJSON(raw)
        if let err { message = err } else {
            report = store.lastMergeReport
            Haptics.success()
        }
    }

}