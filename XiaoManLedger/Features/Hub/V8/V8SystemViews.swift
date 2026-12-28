import SwiftUI
import UIKit

// MARK: - 4. 同步 4.0（操作日志 / 向量时钟 / 墓碑 / 多通道）

struct V8SyncCenterView: View {
    @Environment(LedgerStore.self) private var store
    @ObservedObject private var webdav = WebDAVSyncManager.shared
    @AppStorage("xm.v8.autoSync") private var autoSync: Bool = true
    @State private var state = SyncStateV4(deviceId: "iphone")
    @State private var message = ""
    @State private var didLoad = false

    private var badge: SyncSchedulerBadgeV4 {
        SyncSchedulerV4.badge(lastSync: state.lastSyncAt, now: Date(), autoEnabled: autoSync)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("同步 4.0")
                    heroCard
                    if !message.isEmpty { messageCard }
                    actionCard
                    schedulerCard
                    channelCard
                    pasteCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if !didLoad {
                didLoad = true
                state = SyncStateStoreV4.load()
            }
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🔄", size: 46, gradientIndex: 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text("设备 \(state.deviceId.prefix(12))")
                        .font(XMFont.rounded(18, weight: .heavy)).foregroundStyle(.white)
                    Text("向量时钟 \(state.clock.counters.count) 台设备 · 墓碑 \(state.tombstones.count) 条")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.88))
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                heroCell("账本流水", "\(store.data.transactions.count) 笔")
                heroCell("待发墓碑", "\(state.tombstones.count)")
                heroCell("上次同步", state.lastSyncAt.map { DateKey.key(from: $0) } ?? "尚未")
            }
            Text(badge.title + " · " + badge.detail)
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).heroBlue(radius: 28)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("v8.sync.hero")
    }

    private func heroCell(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(XMFont.rounded(14.5, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            Text(title).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.82))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 7).padding(.vertical, 7)
        .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var messageCard: some View {
        Text(message).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(13).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
            .accessibilityIdentifier("v8.sync.message")
    }

    private var actionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            V8SectionTitle(text: "增量包与实时同步", icon: "📦")
            HStack(spacing: 8) {
                V75ChipButton(title: "导出增量包", systemImage: "square.and.arrow.up", accessibilityID: "v8.sync.export") {
                    exportDelta()
                }
                V75ChipButton(title: "应用剪贴板增量", systemImage: "square.and.arrow.down", tint: XMColor.green,
                              accessibilityID: "v8.sync.apply") {
                    applyFromClipboard()
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                V75ChipButton(title: webdav.isSyncing ? "WebDAV 同步中" : "WebDAV 双向同步", systemImage: "cloud",
                              tint: XMColor.purple, accessibilityID: "v8.sync.webdav") {
                    Task {
                        await webdav.sync(store: store, mode: .twoWay)
                        message = webdav.errorText ?? webdav.statusText
                        state = SyncStateStoreV4.load()
                        var next = state
                        next.lastSyncAt = Date()
                        SyncStateStoreV4.save(next)
                        state = next
                    }
                }.disabled(webdav.isSyncing)
                V75ChipButton(title: "重建 Spotlight", systemImage: "magnifyingglass", tint: XMColor.orange,
                              accessibilityID: "v8.sync.spotlight") {
                    SpotlightIndexer.reindex(store: store)
                    message = "已重建 Spotlight 全库索引"
                    store.showToast("Spotlight 全库索引已重建", style: .success)
                }
                Spacer(minLength: 0)
            }
            Text(webdav.isReady ? "WebDAV 已配置：\(webdav.config.normalizedRemotePath)" : "WebDAV 尚未配置；仍可使用离线增量包或文件 App。")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.sync.actions")
    }

    private var schedulerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            V8SectionTitle(text: "静默同步调度", icon: "⏱️")
            Toggle(isOn: $autoSync) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("回到 App 或系统唤醒时自动同步").font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("最小间隔 15 分钟；不会在后台偷偷上传未配置的通道").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
            }
            .tint(XMColor.blue)
            .accessibilityIdentifier("v8.sync.autoToggle")
            V8KeyValueRow(label: "设备 ID", value: state.deviceId)
            V8KeyValueRow(label: "上次同步", value: state.lastSyncAt.map { DateKey.key(from: $0) } ?? "尚未同步")
            V8KeyValueRow(label: "下一次窗口", value: badge.dueNow ? "已到窗口" : badge.detail, tint: badge.dueNow ? XMColor.green : XMColor.blue)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.sync.scheduler")
    }

    private var channelCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            V8SectionTitle(text: "多通道状态", icon: "🛰️")
            ForEach(SyncChannelV4.allCases) { c in
                HStack(alignment: .top, spacing: 9) {
                    Text(c == .webdav ? "☁️" : (c == .iCloudDrive ? "📁" : "📦")).font(.system(size: 15))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.rawValue).font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        Text(c.detail).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 3)
            }
            V8KeyValueRow(label: "iCloud 容器", value: FileManager.default.ubiquityIdentityToken != nil ? "在线" : "未登录 / 可选")
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.sync.channels")
    }

    private var pasteCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            V8SectionTitle(text: "离线增量包说明", icon: "🧩")
            Text("在 A 机点「导出增量包」会把操作日志复制到剪贴板；通过隔空投送或聊天发给 B 机后，B 机复制该文本再点「应用剪贴板增量」。删除墓碑、向量时钟和冲突会自动合并；相同账本重复应用是幂等的。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.sync.paste")
    }

    private func exportDelta() {
        let result = DeltaSyncV8.exportDelta(data: store.data, state: state, now: Date())
        let text = DeltaSyncV8.encodeEnvelope(result.envelope)
        var next = result.state
        next.lastSyncAt = Date()
        SyncStateStoreV4.save(next)
        state = next
        UIPasteboard.general.string = text
        message = result.envelope.operations.isEmpty ? "账本已是最新，无需增量操作" : "已复制 \(result.envelope.operations.count) 条操作到剪贴板（向量时钟 \(next.clock.counters.count) 台设备）"
        store.showToast("增量包已复制", style: .success)
    }

    private func applyFromClipboard() {
        guard let text = UIPasteboard.general.string, let envelope = DeltaSyncV8.decodeEnvelope(text) else {
            message = "剪贴板里没有可识别的 Ledger v8 增量包"
            return
        }
        let current = SyncStateStoreV4.load()
        let result = DeltaSyncV8.apply(envelope, to: store.data, state: current, localDeviceId: current.deviceId, now: Date())
        _ = store.applyMergedLedgerV8(result.data)
        SyncStateStoreV4.save(result.state)
        state = result.state
        message = "已应用来自 \(envelope.deviceId.prefix(12)) 的增量：\(result.report.summary)"
        if let note = result.report.conflictNotes.first { message += "；\(note)" }
        store.showToast("增量同步完成", style: .success)
    }
}

@MainActor
enum V8AutoSyncRunner {
    static func runIfNeeded(store: LedgerStore) async {
        let defaults = UserDefaults.standard
        let auto = defaults.object(forKey: "xm.v8.autoSync") as? Bool ?? true
        guard auto else { return }
        var state = SyncStateStoreV4.load(defaults: defaults)
        guard SyncSchedulerV4.shouldRun(lastSync: state.lastSyncAt, now: Date()) else { return }
        let result = DeltaSyncV8.exportDelta(data: store.data, state: state, now: Date())
        state = result.state
        state.lastSyncAt = Date()
        SyncStateStoreV4.save(state, defaults: defaults)
        if WebDAVSyncManager.shared.isReady {
            await WebDAVSyncManager.shared.sync(store: store, mode: .twoWay)
        }
    }
}

// MARK: - 6. 系统融合 3.0

struct V8SystemCenterView: View {
    @Environment(LedgerStore.self) private var store
    @State private var items: [SystemFusionItemV8] = []
    @State private var spotCount = 0

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("系统融合 3.0")
                    heroCard
                    statusGrid
                    deepLinkCard
                    noteCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { reload() }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🧩", size: 46, gradientIndex: 3)
                VStack(alignment: .leading, spacing: 3) {
                    Text("全系统入口 3.0")
                        .font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(.white)
                    Text("Spotlight 全库 · 控制中心 · 实时活动 · Watch · Siri")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.88))
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            Text("系统入口只做只读跳转与轻量记账；所有业务数据仍保存在本机账本。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.92))
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).heroBlue(radius: 28)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("v8.system.hero")
    }

    private var statusGrid: some View {
        VStack(spacing: 10) {
            ForEach(items) { item in
                HStack(alignment: .top, spacing: 11) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.white.opacity(0.6)).frame(width: 42, height: 42)
                        Text(item.icon).font(.system(size: 20))
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(item.title).font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Spacer(minLength: 0)
                            V8Pill(text: item.active ? "已启用" : "待开启", tint: item.active ? XMColor.green : XMColor.orange)
                        }
                        Text(item.detail).font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("v8.system.\(item.id)")
            }
        }
    }

    private var deepLinkCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            V8SectionTitle(text: "快捷指令 / 深链", icon: "🔗")
            HStack(spacing: 8) {
                V75ChipButton(title: "重建 Spotlight 全库索引", systemImage: "arrow.clockwise", accessibilityID: "v8.system.reindex") {
                    SpotlightIndexer.reindex(store: store)
                    store.showToast("Spotlight 已重建：\(spotCount) 条", style: .success)
                }
                V75ChipButton(title: "复制总监问题示例", systemImage: "doc.on.doc", tint: XMColor.purple,
                              accessibilityID: "v8.system.copyQuestion") {
                    UIPasteboard.general.string = "本月钱花在哪了？预算还剩多少？"
                    store.showToast("已复制，可直接在财务总监粘贴", style: .success)
                }
            }
            ForEach(SystemFusionV8.deepLinks, id: \.url) { link in
                HStack(spacing: 8) {
                    Text(link.title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                    Spacer(minLength: 0)
                    Button {
                        if let url = URL(string: link.url) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Image(systemName: "arrow.up.right.circle.fill").font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(XMColor.blue).frame(width: 44, height: 44)
                    }.buttonStyle(.plain)
                    .accessibilityLabel("打开 \(link.title)")
                }
                .padding(.vertical, 2)
                Divider().opacity(0.35)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.system.deepLinks")
    }

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            V8SectionTitle(text: "系统融合清单", icon: "✅")
            Text("Spotlight 支持搜索账单、账户、分类与存钱目标；控制中心新增 v8 工程中心与 AI 财务总监快捷按钮；App Intents 支持解析账单文本与问财务总监；小组件、实时活动、Watch 同步保留原有能力并接入 v8 状态。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }

    private func reload() {
        spotCount = SystemFusionV8.spotlightEntries(data: store.data).count
        let liveSupported = LedgerLiveActivityManager.isSupported
        let liveEnabled = store.data.settings.liveActivityEnabled
        items = SystemFusionV8.items(
            spotlightCount: spotCount, liveSupported: liveSupported, liveEnabled: liveEnabled,
            watchPaired: true, cloudAvailable: FileManager.default.ubiquityIdentityToken != nil
        )
    }
}

// MARK: - 7. 工程现代化（性能探针 / 10 万笔长稳压测 / 健康门禁）

struct V8EngineeringView: View {
    @Environment(LedgerStore.self) private var store
    @State private var samples: [PerformanceSampleV8] = []
    @State private var stress: StressReportV8? = nil
    @State private var isStressing = false
    @State private var didProbe = false

    private let checks = EngineeringHealthV8.checks()

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("工程现代化")
                    heroCard
                    probeCard
                    stressCard
                    checksCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if !didProbe {
                didProbe = true
                samples = PerformanceProbeV8.run(data: store.data)
            }
        }
    }

    private var passedProbeCount: Int { samples.filter(\.passed).count }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🛠️", size: 46, gradientIndex: 0)
                VStack(alignment: .leading, spacing: 3) {
                    Text("v8.0 工程健康")
                        .font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(.white)
                    Text(EngineeringHealthV8.summary())
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.88))
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                heroCell("延迟探针", "\(passedProbeCount)/\(samples.count) 达标")
                heroCell("长稳压测", stress.map { "\($0.txCount) 笔" } ?? "待运行")
                heroCell("健康检查", "\(checks.filter { $0.status == .pass }.count)/\(checks.count)")
            }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).heroBlue(radius: 28)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("v8.engineering.hero")
    }

    private func heroCell(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(XMFont.rounded(14, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.65)
            Text(title).font(.system(size: 10, weight: .medium)).foregroundStyle(.white.opacity(0.82))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 7).padding(.vertical, 7)
        .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var probeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                V8SectionTitle(text: "性能与耗电预算探针", icon: "⏱️")
                Spacer(minLength: 0)
                V75ChipButton(title: "重新测速", systemImage: "speedometer", accessibilityID: "v8.engineering.probe") {
                    samples = PerformanceProbeV8.run(data: store.data)
                }
            }
            if samples.isEmpty {
                Text("正在测量复式内核、本地 AI 检索、流水线、增量快照与规划仿真延迟…")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(samples) { s in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: s.passed ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(s.passed ? XMColor.green : XMColor.orange).font(.system(size: 16, weight: .semibold))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(s.name).font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                Spacer(minLength: 4)
                                Text(String(format: "%.1f / %.0f ms", s.milliseconds, s.budgetMilliseconds))
                                    .font(.system(size: 11, weight: .bold)).foregroundStyle(s.passed ? XMColor.green : XMColor.orange)
                            }
                            Text(s.detail).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.engineering.probeCard")
    }

    private var stressCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                V8SectionTitle(text: "10 万笔长稳压测", icon: "🏋️")
                Spacer(minLength: 0)
                V75ChipButton(title: isStressing ? "压测中…" : "运行 10 万笔", systemImage: "play.fill", tint: XMColor.purple,
                              accessibilityID: "v8.engineering.stress") {
                    runStress()
                }.disabled(isStressing)
            }
            Text("在后台线程生成 100,000 笔跨 12 个月流水，全量验证复式借贷平衡、流水线解析、增量快照导出与内存稳定性。不会修改真实账本。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if isStressing {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("后台压测运行中，请稍候…").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
            }
            if let stress {
                HStack {
                    V8Pill(text: stress.passed ? "通过" : "需排查", tint: stress.passed ? XMColor.green : XMColor.orange)
                    Spacer(minLength: 0)
                    Text(String(format: "耗时 %.0f ms", stress.durationMS))
                        .font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                }
                Text(stress.summary).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("v8.engineering.stressResult")
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.engineering.stressCard")
    }

    private var checksCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            V8SectionTitle(text: "工程现代化清单", icon: "📋")
            ForEach(checks) { c in
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: c.status == .pass ? "checkmark.seal.fill" : (c.status == .warn ? "wrench.and.screwdriver.fill" : "sparkles"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(c.status == .pass ? XMColor.green : (c.status == .warn ? XMColor.orange : XMColor.blue))
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(c.title).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Spacer(minLength: 0)
                            V8Pill(text: c.status.rawValue, tint: c.status == .pass ? XMColor.green : (c.status == .warn ? XMColor.orange : XMColor.blue))
                        }
                        Text(c.detail).font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.vertical, 4)
                Divider().opacity(0.3)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.engineering.checks")
    }

    private func runStress() {
        isStressing = true
        Task {
            let report = await Task.detached(priority: .userInitiated) {
                StressTestV8.run(count: 100_000)
            }.value
            stress = report
            isStressing = false
            store.showToast(report.passed ? "10 万笔压测通过" : "压测发现异常，请查看结果", style: report.passed ? .success : .warning)
        }
    }
}