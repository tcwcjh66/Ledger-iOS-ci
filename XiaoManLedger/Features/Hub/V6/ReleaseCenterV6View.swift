import SwiftUI
import UIKit

// MARK: - v6.0 发布与质量 3.0：版本信息、十项工程清单、发布门禁、验收清单、安装说明二维码与提审素材

struct ReleaseCenterV6View: View {
    @Environment(LedgerStore.self) private var store
    @AppStorage(PrivacyTools.maskKey) private var privacyMask = false
    @AppStorage("xm.release.qa.v6") private var qaRaw = ""
    @State private var backupsCount = 0

    private var gates: [ReleaseGateV6] {
        ReleaseQualityV6.gates(data: store.data, backupsCount: backupsCount,
                               settings: store.data.settings, privacyMaskOn: privacyMask, now: Date())
    }
    private var checkedQA: Set<Int> {
        Set(qaRaw.split(separator: ",").compactMap { Int($0) })
    }
    private var nickname: String {
        let n = store.data.settings.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? "我" : n
    }
    private var installText: String {
        "Ledger v\(ReleaseQualityV6.version) · Build \(ReleaseQualityV6.build)\n"
        + "\(ReleaseQualityV6.releaseTitle)\n"
        + "未签名 IPA：Ledger-iOS-v\(ReleaseQualityV6.version)-unsigned.ipa\n"
        + "安装方式：Windows 打开 Sideloadly → 拖入 IPA → 输入免费 Apple ID → 连接 iPhone 安装\n"
        + "安装后请在 7 天内打开 Ledger 的「续期管家」覆盖安装保持数据；账本数据只存本机。"
    }

    var body: some View {
        let gs = gates
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("发布与质量 3.0")
                    heroCard
                    gateCard(gs)
                    featuresCard
                    qaCard
                    installCard
                    highlightsCard
                    coverageCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            backupsCount = store.autoBackups().count
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🚀", size: 50, gradientIndex: 3)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("Ledger v\(ReleaseQualityV6.version)")
                            .font(XMFont.rounded(17, weight: .heavy))
                            .foregroundStyle(XMColor.textPrimary)
                        V6Tag(text: "Build \(ReleaseQualityV6.build)", color: XMColor.blue)
                    }
                    Text("\(ReleaseQualityV6.releaseTitle) · \(ReleaseQualityV6.releaseDate)")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(XMColor.textSecondary)
                    Text("十项工程全部就位，兼容 iOS 18–iOS 27，白蓝渐变液态玻璃全生态。")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                V6MetricBox(title: "十项工程", value: "10 / 10", tint: XMColor.blue)
                V6MetricBox(title: "自动化回归", value: "\(ReleaseQualityV6.totalAutomationTests) 项", tint: XMColor.green)
                V6MetricBox(title: "发布门禁", value: "\(gsPassed)/\(ReleaseQualityV6.gates(data: store.data, backupsCount: backupsCount, settings: store.data.settings, privacyMaskOn: privacyMask).count)", tint: XMColor.purple)
            }
            GlassSecondaryButton("复制完整发布说明", systemImage: "doc.on.doc", tint: XMColor.blue) {
                UIPasteboard.general.string = ReleaseQualityV6.summaryText(nickname: nickname)
                store.showToast("v6.0.0 发布说明已复制", style: .success)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var gsPassed: Int {
        ReleaseQualityV6.gates(data: store.data, backupsCount: backupsCount,
                               settings: store.data.settings, privacyMaskOn: privacyMask).filter(\.passed).count
    }

    private func gateCard(_ gs: [ReleaseGateV6]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "发布门禁", trailingText: "必选 + 体验项", onTrailingTap: {
                backupsCount = store.autoBackups().count
                Haptics.tap()
            })
            V6InfoBanner(icon: gs.allSatisfy({ !$0.isRequired || $0.passed }) ? "🟢" : "🟠",
                         title: "门禁状态", message: ReleaseQualityV6.gateSummary(gs),
                         color: gs.allSatisfy({ !$0.isRequired || $0.passed }) ? XMColor.green : XMColor.orange)
            ForEach(gs) { gate in
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: gate.passed ? "checkmark.circle.fill" : "circle.dashed")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(gate.passed ? XMColor.green : (gate.isRequired ? XMColor.orange : XMColor.textTertiary))
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(gate.title)
                                .font(XMFont.rounded(13.5, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                            V6Tag(text: gate.isRequired ? "必选" : "体验", color: gate.isRequired ? XMColor.blue : XMColor.gray)
                        }
                        Text(gate.detail)
                            .font(.system(size: 11.8, weight: .medium))
                            .foregroundStyle(XMColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.46), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var featuresCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "v6.0 十项工程", trailingText: "全部已实现")
            ForEach(ReleaseQualityV6.features) { f in
                HStack(alignment: .top, spacing: 10) {
                    Text("\(f.index)")
                        .font(XMFont.amount(11.5, weight: .heavy))
                        .foregroundStyle(.white)
                        .frame(width: 23, height: 23)
                        .background(XMColor.heroGradient, in: Circle())
                    Text(f.emoji).font(.system(size: 19))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.title)
                            .font(XMFont.rounded(14, weight: .bold))
                            .foregroundStyle(XMColor.textPrimary)
                        Text(f.subtitle)
                            .font(.system(size: 11.8, weight: .medium))
                            .foregroundStyle(XMColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(XMColor.green)
                }
                .padding(.vertical, 3)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var qaCard: some View {
        let total = ReleaseQualityV6.qaChecklist.count
        let done = ReleaseQualityV6.qaChecklist.indices.filter { checkedQA.contains($0) }.count
        return VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "验收清单", trailingText: "\(done) / \(total) 已勾选")
            ProgressBar(progress: total > 0 ? Double(done) / Double(total) : 0, tint: XMColor.blue, height: 7)
            ForEach(Array(ReleaseQualityV6.qaChecklist.enumerated()), id: \.offset) { idx, item in
                let on = checkedQA.contains(idx)
                Button {
                    var s = checkedQA
                    if on { s.remove(idx) } else { s.insert(idx) }
                    qaRaw = s.sorted().map(String.init).joined(separator: ",")
                    Haptics.tap()
                } label: {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(on ? XMColor.green : XMColor.textTertiary.opacity(0.6))
                        Text(item)
                            .font(.system(size: 12.8, weight: .medium))
                            .foregroundStyle(on ? XMColor.textSecondary : XMColor.textPrimary)
                            .strikethrough(on, color: XMColor.textTertiary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(on ? 0.38 : 0.52), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            Text("勾选进度会保存在本机，方便真机逐项验收；修改数据后回到这里点刷新即可重新计算门禁。")
                .font(.system(size: 11.2, weight: .medium))
                .foregroundStyle(XMColor.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var installCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "安装说明二维码", trailingText: "离线可用")
            HStack(alignment: .top, spacing: 12) {
                Group {
                    if let img = OfflineFamilyShareCodec.qrImage(from: installText, scale: 8) {
                        Image(uiImage: img)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 128, height: 128)
                            .padding(8)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    } else {
                        Image(systemName: "qrcode")
                            .font(.system(size: 72, weight: .light))
                            .foregroundStyle(XMColor.textTertiary)
                            .frame(width: 144, height: 144)
                    }
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text("Ledger v\(ReleaseQualityV6.version) (Build \(ReleaseQualityV6.build))")
                        .font(XMFont.rounded(13.5, weight: .bold))
                        .foregroundStyle(XMColor.textPrimary)
                    Text("IPA：Ledger-iOS-v\(ReleaseQualityV6.version)-unsigned.ipa")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(XMColor.blue)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("用手机相机扫描二维码即可读到完整安装说明（不依赖网络）：Sideloadly 选择 IPA → 输入免费 Apple ID → 连接 iPhone 安装；签名到期前在续期管家覆盖安装。")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            GlassSecondaryButton("复制安装说明", systemImage: "doc.on.doc", tint: XMColor.blue) {
                UIPasteboard.general.string = installText
                store.showToast("安装说明已复制", style: .success)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var highlightsCard: some View {
        let items = ReleaseQualityV6.appStoreHighlights()
        return VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "App Store 提审素材", trailingText: "\(items.count) 条卖点")
            ForEach(Array(items.enumerated()), id: \.offset) { idx, item in
                HStack(alignment: .top, spacing: 7) {
                    Text("\(idx + 1).")
                        .font(XMFont.amount(12, weight: .bold))
                        .foregroundStyle(XMColor.blue)
                    Text(item)
                        .font(.system(size: 12.3, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button {
                UIPasteboard.general.string = items.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
                store.showToast("提审卖点已复制", style: .success)
            } label: {
                Label("复制全部卖点", systemImage: "doc.on.doc")
                    .font(XMFont.rounded(13.5, weight: .bold))
                    .foregroundStyle(XMColor.blue)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(Color.white.opacity(0.58), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var coverageCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "自动化测试覆盖", trailingText: "共 \(ReleaseQualityV6.totalAutomationTests) 项")
            ForEach(Array(ReleaseQualityV6.testCoverage.enumerated()), id: \.offset) { _, row in
                V6ProgressRow(title: row.name, leading: "\(row.count) 项",
                              trailing: "\(Int((Double(row.count) / Double(max(1, ReleaseQualityV6.totalAutomationTests)) * 100).rounded()))%",
                              progress: Double(row.count) / Double(max(1, ReleaseQualityV6.totalAutomationTests)),
                              tint: XMColor.blue)
            }
            Text("GitHub Actions 会在 macOS 26 + Xcode 26.6 上跑完 v3.9 / v4.0 / v5.0 / v6.0 回归测试、编译 Watch App 并打包未签名 IPA。")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(XMColor.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }
}