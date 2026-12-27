import SwiftUI
import UIKit

// MARK: - v3.5 云同步中心：iCloud 私有同步 + 家庭共享账本 + 无 iCloud 兜底入口

struct SyncCenterView: View {
    @Environment(LedgerStore.self) private var store
    @StateObject private var cloud = CloudSyncManager.shared
    @AppStorage(CloudSyncManager.autoCloudKey) private var autoCloud = false
    @AppStorage(CloudSyncManager.autoFamilyKey) private var autoFamily = false

    private var codeBinding: Binding<String> {
        Binding(
            get: { cloud.familyCode },
            set: { raw in
                let clean = String(raw.uppercased().prefix(6))
                cloud.setFamilyCode(clean)
            }
        )
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("云同步与家庭账本")
                    heroCard
                    availabilityCard
                    coverageCardV38
                    privateCard
                    familyCard
                    familyCenterLink
                    fallbackCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            Task { await cloud.checkAvailability() }
        }
    }

    private var coverageCardV38: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("🧩").font(.system(size: 18))
                Text("Schema 3 同步覆盖").font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "v3.8", emoji: "✨", index: 2)
            }
            Text(store.syncCoverageSummary())
                .font(.system(size: 11.8, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            Text("旧版 schema 1 / 2 信封会自动升级；借还款、分期、汇率覆盖、汇率历史与债务规划元数据都会随云信封同步。")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }

    // MARK: 顶部状态

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("☁️ Ledger 云同步").font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                Spacer()
                FunPill(text: cloud.iCloudAvailable ? "iCloud 可用" : "先检查 iCloud", emoji: cloud.iCloudAvailable ? "🛰️" : "🧐", index: cloud.iCloudAvailable ? 1 : 2)
            }
            Text(cloud.statusText)
                .font(XMFont.rounded(22, weight: .heavy)).foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
                .minimumScaleFactor(0.7)
            Text("私有库多设备自动合并；家庭共享用 6 位共享码 + AES-256 加密；没有 iCloud 也能用附近设备合并与加密传输。")
                .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.94)).lineSpacing(2)
            if let last = cloud.lastSyncAt {
                Text("上次同步：\(last.formatted(date: .abbreviated, time: .shortened))")
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.82))
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    private var availabilityCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                MascotOrb(emoji: cloud.iCloudAvailable ? "🛰️" : "🔌", size: 40, gradientIndex: 0)
                VStack(alignment: .leading, spacing: 2) {
                    Text("iCloud 能力状态").font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text(cloud.availabilityHint)
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                CandyButton(title: "检查 iCloud 状态", emoji: "🔍", index: 0) {
                    Task { await cloud.checkAvailability(); Haptics.success() }
                }
                if cloud.isSyncing {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("同步中…").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    }
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    // MARK: 私有库同步

    private var privateCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Text("🔄").font(.system(size: 18))
                Text("私有库双向同步").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("流水 + 投资 + 多账本").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            }
            Text("每次先拉取云端 → 与本机按 id 合并（同 id 取较新，投资取 updatedAt 较新）→ 再把合并后的完整账本传回 iCloud。两台 iPhone 都装 Ledger 并登录同一个 Apple 账户，就会自动对齐。")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
            Toggle(isOn: $autoCloud) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("自动同步").font(XMFont.rounded(14.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                    Text("回前台立即同步；记一笔 / 改投资后 2.5 秒防抖上传").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
            }
            .tint(XMColor.blue)
            GlassPrimaryButton("立即双向同步", systemImage: "arrow.triangle.2.circlepath", isEnabled: !cloud.isSyncing) {
                Task {
                    let result = await cloud.syncNow(store: store)
                    if !result.contains("失败") { Haptics.success() }
                }
            }
            GlassSecondaryButton("只上传本机（首次迁移 / 重置云端时用）", systemImage: "icloud.and.arrow.up") {
                Task { _ = await cloud.pushNow(store: store) }
            }
            Text("⚠️ 「只上传本机」会用当前这台 iPhone 的账本覆盖云端，平常请用上面的双向同步。")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    // MARK: 家庭共享账本

    private var familyCard: some View {
        let valid = FamilyLedgerCode.normalize(cloud.familyCode) != nil
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Text("👨‍👩‍👧").font(.system(size: 18))
                Text("家庭共享账本").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: valid ? "共享码已填" : "需要 6 位码", emoji: "🔑", index: valid ? 1 : 4)
            }
            Text("情侣 / 家人各记各的，也能汇总到同一本账：把 6 位共享码告诉对方，双方点「同步共享账本」就会拉取 → 合并 → 回传。云端记录的是 AES-256-GCM 密文，没有共享码看不到任何金额与备注。")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)

            HStack(spacing: 8) {
                TextField("6 位共享码", text: codeBinding)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(size: 20, weight: .heavy, design: .monospaced))
                    .foregroundStyle(XMColor.textPrimary)
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(Color.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.75), lineWidth: 0.8))
                    .accessibilityLabel("家庭共享码")
                GlassIconButton(systemImage: "doc.on.doc", size: 42, tint: XMColor.blue) {
                    guard !cloud.familyCode.isEmpty else {
                        store.showToast("先点「生成」或让家人把共享码发给你", style: .info)
                        return
                    }
                    UIPasteboard.general.string = cloud.familyCode
                    store.showToast("共享码已复制：\(cloud.familyCode)", style: .success)
                }
                .accessibilityLabel("复制共享码")
            }

            HStack(spacing: 8) {
                CandyButton(title: "生成新共享码", emoji: "🎲", index: 2) {
                    cloud.generateFamilyCode()
                    Haptics.success()
                }
                CandyButton(title: "退出共享", emoji: "🚪", index: 5, enabled: !cloud.familyCode.isEmpty) {
                    cloud.clearFamilyCode()
                }
            }

            Toggle(isOn: $autoFamily) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("私有同步时顺带同步共享账本").font(XMFont.rounded(14.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                    Text("需先填好 6 位共享码；会额外拉取并加密回传一次").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
            }
            .tint(XMColor.blue)

            GlassPrimaryButton("同步共享账本（拉取合并 + 回传）", systemImage: "person.2.wave.2.fill", tint: XMColor.teal, isEnabled: !cloud.isSyncing && valid) {
                Task {
                    let result = await cloud.syncFamily(store: store)
                    if !result.contains("失败") { Haptics.success() }
                }
            }

            HStack(alignment: .top, spacing: 8) {
                Text("📡").font(.system(size: 15))
                Text(cloud.familyStatus)
                    .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(11).frame(maxWidth: .infinity, alignment: .leading)
            .background(XMColor.sky.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    // MARK: 无 iCloud 兜底

    private var familyCenterLink: some View {
        NavigationLink { FamilyCenterView() } label: {
            HStack(spacing: 12) {
                MascotOrb(emoji: "👨‍👩‍👧", size: 42, gradientIndex: 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text("家庭账本 2.0 · 成员 / 共同目标 / AA 结算")
                        .font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("\(store.familyState.members.count) 位成员 · \(store.familyState.settlements.filter { !$0.settled }.count) 笔 AA 待结清")
                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary)
            }
            .padding(12).glassCard(radius: 22, interactive: true)
        }.buttonStyle(.plain)
    }

    private var fallbackCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🧰").font(.system(size: 18))
                Text("没有 iCloud 也能同步").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            Text("免费 Apple ID 侧载默认没有 iCloud 能力（CloudKit 需要付费 Apple Developer 账号，见 Docs/iCloud同步.md）。以下两种方式完全免费、离线可用：")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            NavigationLink(value: AppRoute.mergeCenter) {
                fallbackRow(emoji: "📡", title: "附近设备合并账本", subtitle: "两台 iPhone 同一 Wi‑Fi / 蓝牙，直连去重合并", index: 0)
            }
            .buttonStyle(.plain)
            NavigationLink(value: AppRoute.transfer) {
                fallbackRow(emoji: "🔐", title: "加密传输 / 导入导出", subtitle: "AES-256 加密文件隔空投送，或普通 JSON 备份", index: 4)
            }
            .buttonStyle(.plain)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func fallbackRow(emoji: String, title: String, subtitle: String, index: Int) -> some View {
        HStack(spacing: 11) {
            Text(emoji).font(.system(size: 21))
                .frame(width: 42, height: 42)
                .background(XMColor.funGradients[abs(index) % XMColor.funGradients.count], in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Text(subtitle).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary)
        }
        .padding(10)
        .background(Color.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 0.8))
    }
}