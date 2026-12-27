import SwiftUI
import UIKit

// MARK: - v6.0 系统生态 4.0：灵动岛 / 锁屏 / 控制中心 / Siri / Watch / 快捷指令统一能力中心

struct SystemEcoV6View: View {
    @Environment(LedgerStore.self) private var store

    private var status: SystemEcoStatusV6 {
        let now = Date()
        let ym = DateKey.currentYM(now: now)
        let events = CashflowEngine.events(recurring: store.data.recurring, installments: store.installments, now: now, days: 30)
        let upcoming = CashflowEngine.upcomingTotal(events, ym: ym)
        return SystemEcoV6.status(data: store.data, settings: store.data.settings, upcoming: upcoming, now: now)
    }

    var body: some View {
        let s = status
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("系统生态 4.0")
                    heroCard(s)
                    liveCard(s)
                    entriesCard(s)
                    quickLinkCard
                    siriCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func heroCard(_ s: SystemEcoStatusV6) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🛸", size: 48, gradientIndex: 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Apple 全生态能力已接入")
                        .font(XMFont.rounded(15, weight: .bold))
                        .foregroundStyle(XMColor.textPrimary)
                    Text("\(s.activeCount) / \(s.entries.count) 项已点亮 · 无需打开 App 也能记账、看预算、问教练")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                V6MetricBox(title: "本周已花", value: Money.symbol(s.weekly.total), tint: XMColor.blue, caption: "\(s.weekly.count) 笔")
                V6MetricBox(title: "今天已花", value: Money.symbol(s.todaySpent), tint: XMColor.orange)
                V6MetricBox(title: "今日可花", value: Money.symbol(s.safeToday), tint: XMColor.green)
            }
            Text(s.summary)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func liveCard(_ s: SystemEcoStatusV6) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 10) {
                Text("🔴").font(.system(size: 24))
                    .frame(width: 44, height: 44)
                    .background(XMColor.red.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("灵动岛 · 锁屏实时活动")
                        .font(XMFont.rounded(14.5, weight: .bold))
                        .foregroundStyle(XMColor.textPrimary)
                    Text(s.liveActivityOn ? "已开启：预算进度与今日安全额度常驻灵动岛 / 锁屏" : "开启后回到桌面，灵动岛与锁屏会实时显示本月预算")
                        .font(.system(size: 11.8, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Toggle("", isOn: Binding(
                    get: { s.liveActivityOn },
                    set: { on in
                        store.setLiveActivityEnabled(on)
                        Haptics.tap()
                        store.showToast(on ? "实时活动已开启，回到桌面看看灵动岛" : "实时活动已关闭", style: on ? .success : .info)
                    }
                ))
                .labelsHidden()
                .tint(XMColor.blue)
            }
            HStack(spacing: 8) {
                V6MetricBox(title: "本月预算", value: Money.symbol(s.budget), tint: XMColor.blue)
                V6MetricBox(title: "本月已花", value: Money.symbol(s.monthSpent), tint: XMColor.orange)
                V6MetricBox(title: "预算剩余", value: Money.symbol(s.budgetRemaining), tint: s.budgetRemaining >= 0 ? XMColor.green : XMColor.red)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func entriesCard(_ s: SystemEcoStatusV6) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "系统能力目录", trailingText: "\(s.activeCount) / \(s.entries.count) 已接入")
            ForEach(s.entries) { entry in
                VStack(alignment: .leading, spacing: 7) {
                    HStack(alignment: .top, spacing: 10) {
                        Text(entry.icon).font(.system(size: 21))
                            .frame(width: 40, height: 40)
                            .background((entry.isActive ? XMColor.blue : XMColor.gray).opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(entry.title)
                                    .font(XMFont.rounded(14, weight: .bold))
                                    .foregroundStyle(XMColor.textPrimary)
                                V6Tag(text: entry.isActive ? "已接入" : "待开启", color: entry.isActive ? XMColor.green : XMColor.orange)
                            }
                            Text(entry.subtitle)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(XMColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    Text("💡 \(entry.tip)")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(XMColor.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 8) {
                        if !entry.phrase.isEmpty {
                            Button {
                                UIPasteboard.general.string = entry.phrase
                                store.showToast("已复制：\(entry.phrase)", style: .success)
                            } label: {
                                Label("复制口令", systemImage: "doc.on.doc")
                                    .font(XMFont.rounded(12, weight: .bold))
                                    .foregroundStyle(XMColor.blue)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(Color.white.opacity(0.62), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        Button {
                            openDeepLink(entry.deepLinkHost)
                        } label: {
                            Label("立即打开", systemImage: "arrow.up.right")
                                .font(XMFont.rounded(12, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(XMColor.blue, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.46), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var quickLinkCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "深链一键直达", trailingText: "xiaoman://")
            let links: [(title: String, icon: String, host: String)] = [
                ("智能收单", "🧾", "receipt"),
                ("规则 4.0", "🧠", "rules4"),
                ("预算 5.0", "📅", "budget5"),
                ("资产 2.0", "💎", "assets2"),
                ("财务教练", "🧑‍🏫", "coach"),
                ("家庭 3.0", "👨‍👩‍👧‍👦", "family3"),
                ("主题 2.0", "🎨", "themes2"),
                ("数据安全", "🛡️", "security4"),
                ("发布中心", "🚀", "release3")
            ]
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(links, id: \.host) { item in
                    Button {
                        openDeepLink(item.host)
                    } label: {
                        VStack(spacing: 4) {
                            Text(item.icon).font(.system(size: 20))
                            Text(item.title)
                                .font(XMFont.rounded(12, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(Color.white.opacity(0.52), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.72), lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var siriCard: some View {
        let phrases = [
            "嘿 Siri，用 Ledger 记一笔 25 元午饭",
            "嘿 Siri，问 Ledger 这个月还能花多少",
            "嘿 Siri，问 Ledger 哪类超支最多",
            "嘿 Siri，打开 Ledger 本月预算",
            "截屏后运行「Ledger 截图记账」快捷指令"
        ]
        return VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "Siri 连续记账 & 快捷指令", trailingText: "复制即可用")
            V6InfoBanner(icon: "🎙️", title: "一句话记多笔",
                         message: "对 Siri 说「记一笔 25 元午饭 12 元奶茶 18 元打车」也能识别多笔连续入账，并自动分类；收入、外币同样支持。",
                         color: XMColor.purple)
            ForEach(Array(phrases.enumerated()), id: \.offset) { _, phrase in
                Button {
                    UIPasteboard.general.string = phrase
                    store.showToast("口令已复制", style: .success)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "quote.bubble").font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.purple)
                        Text(phrase)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(XMColor.textPrimary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                        Image(systemName: "doc.on.doc").font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func openDeepLink(_ host: String) {
        guard let url = URL(string: SystemEcoV6.deepLink(host)) else { return }
        UIApplication.shared.open(url, options: [:]) { ok in
            if !ok {
                Task { @MainActor in store.showToast("未能打开 xiaoman://\(host)", style: .warning) }
            }
        }
    }
}