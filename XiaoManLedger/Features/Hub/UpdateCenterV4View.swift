import SwiftUI
import UIKit

// MARK: - 发布与验收闭环：版本信息 / 更新日志 / 更新源检查 / 续签与覆盖安装指南

struct UpdateCenterV4View: View {
    @AppStorage("xm.update.manifestURL") private var manifestURL = ""
    @State private var checking = false
    @State private var latest: UpdateManifest?
    @State private var statusMessage: String?
    @State private var statusIsError = false

    private var currentVersion: String { AppUpdateChecker.currentVersion }
    private var currentBuild: Int { AppUpdateChecker.currentBuild }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("发布与验收")
                    heroCard
                    checkCard
                    if let latest { latestCard(latest) }
                    changelogCard
                    installGuideCard
                    checklistCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("🚀 Ledger 发布中心").font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                Spacer()
                FunPill(text: "v\(currentVersion)", emoji: "✨", index: 1)
            }
            Text("v\(currentVersion) · Build \(currentBuild)")
                .font(XMFont.rounded(26, weight: .heavy)).foregroundStyle(.white)
            Text("v7.0「AI 原生 · 长期可用」：对账中心、本地 AI 4.0、报销票据、12 个月预测、订阅雷达、场景账本、数据自由、Watch 3.0 与小组件 4.0、年度故事、财务小课堂、隐私保险箱与零闪退稳定性全面到位。")
                .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.94)).lineSpacing(2)
            Text("v7.1 质量完善：新增 XCUITest 按钮级真实交互（记一笔 / 重置示例 / 一键清空 / 重启持久化），Apple Watch 伴侣 App 正式嵌入 iOS 安装包。")
                .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.white.opacity(0.9)).lineSpacing(2)
            HStack(spacing: 8) {
                miniPill("iPhone + Apple Watch")
                miniPill("免费 Apple ID 侧载")
                miniPill("零第三方库")
                Spacer(minLength: 0)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    private func miniPill(_ t: String) -> some View {
        Text(t).font(.system(size: 10.5, weight: .bold)).foregroundStyle(.white)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(.white.opacity(0.2), in: Capsule())
    }

    private var checkCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🛰️").font(.system(size: 17))
                Text("检查更新").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
            }
            Text("免费侧载版本通过 GitHub Actions 云构建验收，再下载未签名 IPA 用 Sideloadly 覆盖安装。应用内可配置一个 JSON 更新源（含 version / build / notes / ipaURL）。")
                .font(.system(size: 12.2, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            HubField(placeholder: "更新源 JSON 地址（可选）", text: $manifestURL, keyboard: .URL)
            HStack(spacing: 10) {
                CandyButton(title: checking ? "检查中…" : "检查更新", emoji: "🔍", index: 0, enabled: !checking) {
                    checkUpdate()
                }
                CandyButton(title: "GitHub 仓库", emoji: "🐙", index: 4) {
                    openURL(AppUpdateChecker.repoURLString)
                }
                CandyButton(title: "构建记录", emoji: "🧪", index: 3) {
                    openURL(AppUpdateChecker.actionsURLString)
                }
                Spacer(minLength: 0)
            }
            if let statusMessage {
                Text(statusMessage)
                    .font(.system(size: 12.2, weight: .semibold))
                    .foregroundStyle(statusIsError ? XMColor.orange : XMColor.teal)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func checkUpdate() {
        let trimmed = manifestURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), !trimmed.isEmpty, url.scheme?.hasPrefix("http") == true else {
            statusIsError = true
            statusMessage = "还没有填写有效的更新源地址。可以点「构建记录」在 GitHub Actions 下载最新 IPA。"
            return
        }
        checking = true
        statusMessage = nil
        Task {
            do {
                let m = try await AppUpdateChecker.fetchManifest(from: url)
                latest = m
                let newer = AppUpdateChecker.isNewer(latest: m, currentVersion: currentVersion, currentBuild: currentBuild)
                statusIsError = false
                statusMessage = newer ? "发现新版本 v\(m.version)（Build \(m.build)）" : "已是最新版本（更新源最新 v\(m.version) Build \(m.build)）"
            } catch {
                statusIsError = true
                statusMessage = "检查失败：\(error.localizedDescription)"
            }
            checking = false
        }
    }

    private func latestCard(_ m: UpdateManifest) -> some View {
        let newer = AppUpdateChecker.isNewer(latest: m, currentVersion: currentVersion, currentBuild: currentBuild)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Text(newer ? "🆕" : "✅").font(.system(size: 18))
                Text("更新源最新：v\(m.version) (Build \(m.build))").font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
            }
            if let d = m.releasedAt {
                Text("发布时间：\(d)").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            }
            ForEach(Array(m.notes.enumerated()), id: \.offset) { _, n in
                HStack(alignment: .top, spacing: 6) {
                    Text("•").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.blue)
                    Text(n).font(.system(size: 12.2, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let ipa = m.ipaURL, let url = URL(string: ipa) {
                Link(destination: url) {
                    HStack(spacing: 7) {
                        Image(systemName: "arrow.down.circle.fill")
                        Text("下载新版本 IPA / 打开下载页")
                    }
                    .font(XMFont.rounded(14.5, weight: .semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(XMColor.blue, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            if let page = m.pageURL, let url = URL(string: page) {
                Link("查看更新说明", destination: url)
                    .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.blue)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var changelogCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("📜 更新日志").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Button {
                    let text = AppUpdateChecker.changelog.map { "v\($0.version) \($0.title)\n" + $0.items.map { "· \($0)" }.joined(separator: "\n") }.joined(separator: "\n\n")
                    UIPasteboard.general.string = text
                    statusIsError = false
                    statusMessage = "更新日志已复制"
                } label: {
                    Text("复制全部").font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.blue)
                }
                .buttonStyle(.plain)
            }
            ForEach(AppUpdateChecker.changelog) { entry in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text("v\(entry.version)").font(XMFont.rounded(13.5, weight: .heavy)).foregroundStyle(.white)
                            .padding(.horizontal, 8).padding(.vertical, 3).background(XMColor.blue, in: Capsule())
                        Text(entry.title).font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        Text(entry.date).font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                    }
                    ForEach(Array(entry.items.enumerated()), id: \.offset) { _, item in
                        HStack(alignment: .top, spacing: 6) {
                            Text("·").font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.blue)
                            Text(item).font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                if entry.version != AppUpdateChecker.changelog.last?.version { Divider().opacity(0.25) }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var installGuideCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Text("📲").font(.system(size: 17))
                Text("免费签名与覆盖安装").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            guideRow("1", "下载 GitHub Actions 最新 artifact 里的不签名 IPA。")
            guideRow("2", "电脑打开 Sideloadly，iPhone 用数据线连接并点「信任」，把 IPA 拖进去。")
            guideRow("3", "Apple ID 填自己的免费账号，点 Start；覆盖安装后桌面数据保留（同一 App ID）。")
            guideRow("4", "免费签名 7 天到期，电脑上的「Ledger 续签管家」会在每天 10:00 提醒；打开它可一键续签。")
            guideRow("5", "更新失败时先确认手机已解锁、信任电脑，且旧版 App 没有被删除。")
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func guideRow(_ idx: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(idx).font(XMFont.rounded(11.5, weight: .heavy)).foregroundStyle(.white)
                .frame(width: 20, height: 20).background(XMColor.blue.opacity(0.85), in: Circle())
            Text(text).font(.system(size: 12.2, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var checklistCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("✅ v4.0 验收清单").font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            let items = [
                "自动记账 2.0：多笔 OCR / 来源识别 / 置信度 / 去重入账",
                "WebDAV 加密同步 + 文件 App 离线交换 + 5 份快照回滚",
                "离线家庭共享：二维码 / AirDrop / 分享码",
                "旅行 / 外币模式：当地货币、预算环、日均可用、归档",
                "AI 3.0：离线复盘评分、异常增长提醒、省钱建议",
                "安全 3.0：体检、一键修复、加密保险箱、校验",
                "年度大片：动态图表、分类流向、净资产曲线、海报",
                "系统入口：快捷指令、长按图标菜单、锁屏小组件",
                "Watch 2.0 源码与 CI 回归测试"
            ]
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .top, spacing: 7) {
                    Text("✓").font(.system(size: 11, weight: .heavy)).foregroundStyle(.white)
                        .frame(width: 17, height: 17).background(XMColor.teal, in: Circle())
                    Text(item).font(.system(size: 12.2, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }

    private func openURL(_ string: String) {
        if let url = URL(string: string) { UIApplication.shared.open(url) }
    }
}