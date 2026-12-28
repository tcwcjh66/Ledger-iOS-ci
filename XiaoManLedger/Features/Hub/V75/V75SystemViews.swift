import SwiftUI
import UIKit

// MARK: - 4. CloudKit / WebDAV 双机同步自检

struct V75SyncView: View {
    @Environment(LedgerStore.self) private var store
    @State private var checks: [SyncCheckV75] = []
    @State private var webdav = WebDAVConfig()
    @State private var lastSync: Date? = nil
    @State private var cloudSignedIn = false
    @State private var message = ""

    private var automaticChecks: [SyncCheckV75] { checks.filter { !$0.isManual } }
    private var passedCount: Int { automaticChecks.filter(\.passed).count }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("双机同步自检")
                    summaryCard
                    ForEach(checks) { c in checkRow(c) }
                    actionRow
                    if !message.isEmpty {
                        Text(message).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
                            .accessibilityIdentifier("v75.sync.message")
                    }
                    guideCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { reload() }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🔄", size: 48, gradientIndex: 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text("本地自动自检 \(passedCount)/\(automaticChecks.count)").font(XMFont.rounded(19, weight: .heavy)).foregroundStyle(.white)
                    Text(webdav.isConfigured ? "WebDAV：\(webdav.normalizedRemotePath)" : "WebDAV 尚未配置（可选）")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.86)).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            Text("自检只在设备上验证加密信封编解码、双向合并幂等与配置状态，不会上传或改动任何流水。")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(0.92)).fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heroBlue(radius: 28)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("v75.sync.summary")
    }

    private func checkRow(_ c: SyncCheckV75) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: c.isManual ? "iphone.gen3" : (c.passed ? "checkmark.circle.fill" : "exclamationmark.circle.fill"))
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(c.isManual ? XMColor.blue : (c.passed ? XMColor.green : XMColor.orange))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(c.title).font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Spacer(minLength: 0)
                    Text(c.isManual ? "双机确认" : (c.passed ? "通过" : "待完善"))
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundStyle(c.isManual ? XMColor.blue : (c.passed ? XMColor.green : XMColor.orange))
                }
                Text(c.detail).font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 20)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("v75.sync.\(c.id)")
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            V75ChipButton(title: "重新自检", systemImage: "arrow.clockwise", accessibilityID: "v75.sync.refresh") {
                reload()
                message = "已重新完成本地自检"
            }
            V75ChipButton(title: "复制诊断", systemImage: "doc.on.doc", tint: XMColor.purple, accessibilityID: "v75.sync.copy") {
                let text = diagnosticText()
                UIPasteboard.general.string = text
                message = "同步诊断结果已复制到剪贴板"
            }
            Spacer(minLength: 0)
        }
    }

    private var guideCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("双机真机验证步骤").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            ForEach(Array(Self.steps.enumerated()), id: \.offset) { idx, s in
                HStack(alignment: .top, spacing: 8) {
                    Text("\(idx + 1)").font(.system(size: 12, weight: .heavy)).foregroundStyle(.white)
                        .frame(width: 22, height: 22).background(XMColor.blue, in: Circle())
                    Text(s).font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textPrimary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 22)
        .accessibilityIdentifier("v75.sync.guide")
    }

    private static let steps: [String] = [
        "两台 iPhone 安装同一版本 Ledger，并登录同一个 iCloud 账号或配置同一个 WebDAV 目录。",
        "A 机记一笔并在同步中心点击「立即同步」，记录流水数与总金额。",
        "B 机打开同步中心拉取，确认新流水出现且金额一致。",
        "B 机再记一笔并同步回 A 机，确认两台设备流水数量一致、没有重复入账。"
    ]

    private func reload() {
        webdav = SyncVerifierV75.webDAVConfig()
        lastSync = SyncVerifierV75.lastSync()
        cloudSignedIn = FileManager.default.ubiquityIdentityToken != nil
        checks = SyncVerifierV75.audit(data: store.data, webdav: webdav, cloudSignedIn: cloudSignedIn, lastSync: lastSync)
    }

    private func diagnosticText() -> String {
        var lines = ["Ledger v7.5 同步自检报告"]
        for c in checks {
            lines.append("\(c.isManual ? "📱" : (c.passed ? "✅" : "⚠️")) \(c.title)：\(c.detail)")
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - 5. 系统生态 2.0（快捷指令 / Siri / 控制中心）

struct V75SystemView: View {
    @State private var message = ""

    private var actions: [SystemActionV75] { SystemEcoV75.actions() }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("系统生态 2.0")
                    heroCard
                    ForEach(actions) { action in actionCard(action) }
                    guideCard
                    if !message.isEmpty {
                        Text(message).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
                            .accessibilityIdentifier("v75.system.message")
                    }
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var heroCard: some View {
        HStack(alignment: .top, spacing: 12) {
            MascotOrb(emoji: "🧩", size: 48, gradientIndex: 4)
            VStack(alignment: .leading, spacing: 5) {
                Text("Siri 一句话，周报与提醒直接到耳边")
                    .font(XMFont.rounded(18, weight: .heavy)).foregroundStyle(.white)
                Text("新增「本周花了多少」「异常消费提醒」「打开工程中心」三条快捷指令，以及控制中心「本地 AI 周报」按钮。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(.white.opacity(0.9)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heroBlue(radius: 28)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("v75.system.hero")
    }

    private func actionCard(_ action: SystemActionV75) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(action.icon).font(.system(size: 24))
                VStack(alignment: .leading, spacing: 2) {
                    Text(action.title).font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text(action.detail).font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Text("“\(action.phrase)”")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(XMColor.blue)
                    .lineLimit(2)
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(XMColor.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Spacer(minLength: 0)
                V75ChipButton(title: "复制口令", systemImage: "doc.on.doc", accessibilityID: "v75.system.copy.\(action.id)") {
                    UIPasteboard.general.string = action.phrase
                    message = "已复制口令，可在快捷指令中粘贴使用"
                }
                if let url = SystemEcoV75.actionURL(action) {
                    Link(destination: url) {
                        Image(systemName: "arrow.up.right.circle.fill").font(.system(size: 22, weight: .semibold)).foregroundStyle(XMColor.blue)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("打开 \(action.title)")
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 22)
        .accessibilityIdentifier("v75.system.\(action.id)")
    }

    private var guideCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("如何添加到系统").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            Text("1. 快捷指令 App → 新建快捷指令 → 搜索「Ledger」即可看到全部动作，也可以直接对 Siri 说「用 Ledger 本周花了多少」。")
                .font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textPrimary).fixedSize(horizontal: false, vertical: true)
            Text("2. 控制中心 → 长按空白处 → 添加控制 → 搜索 Ledger，选择「本地 AI 周报」「记一笔」等即可一键直达。")
                .font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textPrimary).fixedSize(horizontal: false, vertical: true)
            Text("3. 锁屏与灵动岛：在「系统生态 4.0」中开启实时活动后，预算进度会跟随记账自动更新。")
                .font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textPrimary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 22)
    }
}

// MARK: - 6. 无障碍 / 超大字体巡检 2.0

struct V75A11yView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var message = ""

    private var items: [A11yItemV75] {
        A11yAuditV75.items(isAccessibilitySize: dynamicTypeSize.isAccessibilitySize,
                           voiceOverEnabled: voiceOverEnabled,
                           reduceTransparency: reduceTransparency,
                           reduceMotion: reduceMotion)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("无障碍巡检 2.0")
                    statusCard
                    ForEach(items) { item in itemRow(item) }
                    V75LargeTypePreview()
                    guideCard
                    if !message.isEmpty {
                        Text(message).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
                            .accessibilityIdentifier("v75.a11y.message")
                    }
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                MascotOrb(emoji: "♿️", size: 46, gradientIndex: 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text("当前字体：\(dynamicTypeLabel)").font(XMFont.rounded(17, weight: .heavy)).foregroundStyle(.white)
                    Text("VoiceOver \(voiceOverEnabled ? "已开启" : "未开启") · 降低透明度 \(reduceTransparency ? "已开启" : "跟随系统") · 减弱动效 \(reduceMotion ? "已开启" : "跟随系统")")
                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.88)).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heroBlue(radius: 28)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("v75.a11y.status")
    }

    private var dynamicTypeLabel: String {
        if dynamicTypeSize.isAccessibilitySize { return "辅助功能超大字号" }
        return "\(dynamicTypeSize)"
    }

    private func itemRow(_ item: A11yItemV75) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: item.isManual ? "iphone.gen3" : (item.passed ? "checkmark.circle.fill" : "exclamationmark.circle.fill"))
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(item.isManual ? XMColor.blue : (item.passed ? XMColor.green : XMColor.orange))
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Text(item.detail).font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if item.isManual {
                Text("真机确认").font(.system(size: 10.5, weight: .bold)).foregroundStyle(XMColor.blue)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 20)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("v75.a11y.\(item.id)")
    }

    private var guideCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("真机 VoiceOver 巡检顺序").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            Text("首页 → 记一笔 → 统计 → 趣味中心 → 工程收官中心 → 本页。每个页面确认：朗读顺序合理、按钮有名称、金额与状态可读、44pt 点击区不误触。")
                .font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textPrimary).fixedSize(horizontal: false, vertical: true)
            V75ChipButton(title: "复制巡检清单", systemImage: "doc.on.doc", accessibilityID: "v75.a11y.copy") {
                UIPasteboard.general.string = items.map { "\($0.title)：\($0.detail)" }.joined(separator: "\n")
                message = "无障碍巡检清单已复制到剪贴板"
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 22)
    }
}

private struct V75LargeTypePreview: View {
    @ScaledMetric(relativeTo: .body) private var iconSize: CGFloat = 22

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("超大字体布局示例").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            HStack(spacing: 10) {
                Image(systemName: "yensign.circle.fill").font(.system(size: iconSize, weight: .semibold)).foregroundStyle(XMColor.blue)
                VStack(alignment: .leading, spacing: 3) {
                    Text("今日可花").font(.body.weight(.semibold)).foregroundStyle(XMColor.textPrimary)
                    Text("字号变化时自动换行，不截断关键信息").font(.footnote).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            Button {
            } label: {
                Text("示例按钮 · 最小 44pt")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .frame(minHeight: 44)
                    .background(XMColor.blue, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("示例按钮，最小点击区域 44 点")
            .accessibilityIdentifier("v75.a11y.previewButton")
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 22)
        .accessibilityIdentifier("v75.a11y.preview")
    }
}