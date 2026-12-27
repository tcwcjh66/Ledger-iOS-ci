import SwiftUI
import WatchConnectivity

// MARK: - v5.0 Apple Watch 连接中心：配对状态 / 快照推送 / 工程接入说明

private struct WatchLinkStatusV5: Equatable {
    var supported = false
    var activated = false
    var paired = false
    var installed = false
    var reachable = false
    var activationText = "未启动"
    var watchName = "—"
}

struct WatchLinkCenterV5View: View {
    @Environment(LedgerStore.self) private var store
    @State private var status = WatchLinkStatusV5()
    @State private var lastPush: String?

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("Watch 连接中心")
                    heroCard
                    statusCard
                    actionCard
                    capabilityCard
                    guideCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { refresh() }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "⌚️", size: 50, gradientIndex: 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text("手腕上的三秒记账").font(XMFont.rounded(18, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("Watch App 已作为独立 watchOS Target 接入 Xcode 工程").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
                Spacer()
            }
            HStack(spacing: 8) {
                tag(status.activated ? "连接已激活" : "未激活", XMColor.blue)
                tag(status.paired ? "已配对" : "未配对/未知", status.paired ? XMColor.green : XMColor.textSecondary)
                tag(status.installed ? "已安装 Watch App" : "未检测到 Watch App", status.installed ? XMColor.green : XMColor.orange)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "实时连接状态", trailingText: status.activationText)
            infoRow("配对状态", status.paired ? "已与 iPhone 配对" : "未配对或尚未激活", "applewatch")
            infoRow("Watch App", status.installed ? "已安装到 Apple Watch" : "尚未安装（可用免费签名侧载）", "app.badge.checkmark")
            infoRow("实时可达", status.reachable ? "手表当前可达，可即时收发" : "手表不可达时会自动走后台队列", "antenna.radiowaves.left.and.right")
            infoRow("手表名称", status.watchName, "info.circle")
            Button {
                refresh()
                Haptics.tap()
            } label: {
                Label("刷新连接状态", systemImage: "arrow.clockwise")
                    .font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.blue)
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(Color.white.opacity(0.6), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var actionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "同步操作", trailingText: lastPush ?? "待推送")
            GlassPrimaryButton("立即推送账本快照到 Watch", systemImage: "arrow.up.heart.fill", isEnabled: status.supported) {
                WatchSyncManager.shared.start(store: store)
                WatchSyncManager.shared.push(store: store)
                let formatter = DateFormatter()
                formatter.dateFormat = "HH:mm:ss"
                lastPush = "已推送 \(formatter.string(from: Date()))"
                DiagnosticsV5.record(category: "watch", message: "手动推送 Watch 快照：\(store.data.transactions.count) 笔交易")
                store.showToast("已推送快照；手表离线时会自动排队", style: .success)
                Haptics.success()
                refresh()
            }
            Text("快照包含：本月支出 / 预算进度 / 今日支出 / 近 7 天柱状数据 / 净资产 / 目标进度 / 旅行模式。手表离线时由 WatchConnectivity 后台队列自动补发。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var capabilityCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Watch 端能力", trailingText: "v5.0 工程化")
            capability("🖥️", "独立 watchOS Target", "WatchApp/LedgerWatch 源码由 Xcode 工程直接编译，独立 Scheme + CI 验收")
            capability("⚡️", "三秒快捷记账", "常用分类大按钮 + 数字键盘，点确认即写入 iPhone 账本")
            capability("📊", "手腕仪表盘", "预算环、今日支出、近 7 天趋势、净资产与目标进度")
            capability("🧩", "表盘小组件", "accessoryCircular / accessoryRectangular 展示今日支出与预算")
            capability("🔁", "离线队列 & ACK", "手表离线记账本地暂存，连接恢复后批量回传并逐笔确认")
            capability("🚀", "快捷入口", "手表端深链与 iPhone 端 Quick Actions 保持同一套 xiaoman:// 协议")
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var guideCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "安装到 Apple Watch", trailingText: "免费 Apple ID")
            Text("1. 用 Sideloadly 安装 iPhone 版 Ledger 后，在 iPhone 的「Watch」App →「可用 App」里找到 Ledger → 点「安装」。\n2. 若看不到 Watch App：把 Xcode 工程里的 LedgerWatch scheme 用免费签名打包安装到手表，或使用 7 天续签管家自动重签。\n3. 首次打开 Watch App 会自动请求 HealthKit 与通知权限，允许后即可同步。")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            NavigationLink(value: HubDestination.watch) {
                Label("打开完整 Watch 安装指南", systemImage: "book.fill")
                    .font(XMFont.rounded(14, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
                    .background(XMColor.heroGradient, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func infoRow(_ title: String, _ value: String, _ icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(XMColor.blue).frame(width: 24)
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
            Spacer()
            Text(value).font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).multilineTextAlignment(.trailing).lineLimit(2)
        }
    }

    private func capability(_ emoji: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(emoji).font(.system(size: 18))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Text(detail).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private func tag(_ text: String, _ color: Color) -> some View {
        Text(text).font(.system(size: 10.5, weight: .bold)).foregroundStyle(color)
            .padding(.horizontal, 8).padding(.vertical, 4).background(color.opacity(0.12), in: Capsule()).lineLimit(1)
    }

    private func refresh() {
        var s = WatchLinkStatusV5()
        s.supported = WCSession.isSupported()
        guard s.supported else {
            s.activationText = "此设备不支持"
            status = s
            return
        }
        let session = WCSession.default
        s.activated = session.activationState == .activated
        switch session.activationState {
        case .activated: s.activationText = "已激活"
        case .inactive: s.activationText = "未激活 · 等待配对"
        case .notActivated: s.activationText = "尚未启动"
        @unknown default: s.activationText = "未知状态"
        }
        if s.activated {
            s.paired = session.isPaired
            s.installed = session.isWatchAppInstalled
            s.reachable = session.isReachable
            s.watchName = s.paired ? "已配对的 Apple Watch" : "未配对"
        } else {
            s.watchName = "激活后显示"
        }
        status = s
    }
}