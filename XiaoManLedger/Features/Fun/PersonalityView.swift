import SwiftUI
import UIKit

// MARK: - 消费人格测试：根据真实账单分析，生成可分享的人格海报

struct PersonalityView: View {
    @Environment(LedgerStore.self) private var store
    @State private var poster: UIImage?
    @State private var isRendering = false

    private var persona: SpendingPersona {
        PersonalityEngine.analyze(txs: store.data.transactions, categories: store.data.categories)
    }

    var body: some View {
        let p = persona
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("消费人格")
                    heroCard(p)
                    metricsCard(p)
                    adviceCard(p)
                    posterSection(p)
                    galleryCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func heroCard(_ p: SpendingPersona) -> some View {
        PersonaHeroCard(p: p)
    }

    private func traitChip(_ text: String, index: Int, base: Int) -> some View {
        let gradient = XMColor.funGradients[(base + index + 1) % XMColor.funGradients.count]
        return Text(text)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(XMColor.textPrimary.opacity(0.88))
            .padding(.horizontal, 10).padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(gradient.opacity(0.42), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func metricsCard(_ p: SpendingPersona) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("人格成分表").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "基于 \(p.sampleCount) 笔支出", emoji: "🧪", index: 0)
            }
            metricRow(title: "最大分类占比", value: p.topCategoryPercent, tint: XMColor.blue, desc: "钱最集中的地方")
            metricRow(title: "小额消费占比（≤¥20）", value: p.smallAmountPercent, tint: XMColor.pink, desc: "奶茶、零食、地铁这类快乐小账")
            Text("记账越多，人格画像越准；每次记完一笔回来看看，人格可能会进化哦 ✨")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textTertiary)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func metricRow(title: String, value: Int, tint: Color, desc: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("\(value)%").font(XMFont.amount(17, weight: .heavy)).foregroundStyle(tint)
            }
            TrackBar(progress: min(1, max(0, Double(value) / 100.0)), tint: tint, height: 8)
            Text(desc).font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
        }
    }

    private func adviceCard(_ p: SpendingPersona) -> some View {
        HStack(alignment: .top, spacing: 12) {
            MascotOrb(emoji: "🐳", size: 42, gradientIndex: 0)
            VStack(alignment: .leading, spacing: 3) {
                Text("小鲸鱼给你的建议").font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Text(p.advice).font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24, tint: XMColor.mint.opacity(0.10))
    }

    private func posterSection(_ p: SpendingPersona) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("分享人格海报").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("3x 高清").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
            GlassPrimaryButton(isRendering ? "正在渲染…" : (poster == nil ? "生成专属人格海报" : "重新生成海报"), systemImage: "wand.and.stars", isEnabled: !isRendering) {
                render(p)
            }
            if let poster {
                Image(uiImage: poster).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.75), lineWidth: 1))
                ShareLink(item: Image(uiImage: poster), preview: SharePreview("我的消费人格：\(p.title)", image: Image(uiImage: poster))) {
                    Label("分享 / 保存到相册", systemImage: "square.and.arrow.up")
                        .font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.blue)
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                        .background(Color.white.opacity(0.65), in: Capsule())
                }.buttonStyle(.plain)
            } else {
                Text("生成一张 1320×2340 的竖版海报，写上你的消费人格与三条特征，直接分享给同学 / 室友。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func render(_ p: SpendingPersona) {
        isRendering = true
        let nick = store.settings.nickname
        DispatchQueue.main.async {
            let view = PersonalityPoster(persona: p, nickname: nick).frame(width: 440, height: 780)
            let renderer = ImageRenderer(content: view.environment(\.colorScheme, .light))
            renderer.scale = 3
            renderer.isOpaque = true
            poster = renderer.uiImage
            isRendering = false
            Haptics.success()
        }
    }

    private var galleryCard: some View {
        let items: [(String, String, String)] = [
            ("🧋", "奶茶鉴赏家", "快乐水是刚需"), ("🛍️", "精致剁手党", "喜欢的东西很多"), ("📚", "自律投资家", "为成长买单"),
            ("🎮", "快乐玩家", "在预算内尽情玩"), ("🍜", "小吃货", "快乐都很便宜"), ("🍽️", "干饭艺术家", "认真吃饭"),
            ("🚌", "城市漫游者", "一直在路上"), ("🏠", "居家生活家", "把日子过明白"), ("💎", "大气派", "出手阔绰"),
            ("⚖️", "均衡小管家", "稳稳的幸福"), ("🫧", "神秘新星", "等待第一笔账单")
        ]
        return VStack(alignment: .leading, spacing: 10) {
            Text("消费人格图鉴 · \(items.count) 种").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(Array(items.enumerated()), id: \.offset) { pair in
                    let it = pair.element
                    let current = it.1 == persona.title
                    VStack(spacing: 3) {
                        Text(it.0).font(.system(size: 23))
                        Text(it.1).font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        Text(it.2).font(.system(size: 9.5, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 9)
                    .background(current ? AnyShapeStyle(XMColor.funGradients[pair.offset % XMColor.funGradients.count].opacity(0.55)) : AnyShapeStyle(Color.white.opacity(0.55)), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(current ? XMColor.blue.opacity(0.4) : Color.white.opacity(0.8), lineWidth: 1))
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }
}

/// 消费人格海报（440×780pt，3x = 1320×2340）
struct PersonalityPoster: View {
    let persona: SpendingPersona
    let nickname: String

    private let ink = Color(hex: 0x17335E)
    private let sub = Color(hex: 0x5F7699)
    private let palette: [(Color, Color)] = [
        (Color(hex: 0x9BDCFF), Color(hex: 0x6FD3FF)), (Color(hex: 0xA9F7E0), Color(hex: 0x5FE0C4)), (Color(hex: 0xFFE0B8), Color(hex: 0xFFB07C)),
        (Color(hex: 0xFFF5B8), Color(hex: 0xFFD45E)), (Color(hex: 0xE8D8FF), Color(hex: 0xB69CFF)), (Color(hex: 0xFFD0E2), Color(hex: 0xFF8FBF))
    ]
    private var pair: (Color, Color) { palette[abs(persona.gradientIndex) % palette.count] }

    var body: some View {
        ZStack {
            LinearGradient(colors: [.white, Color(hex: 0xF1FAFF), pair.0.opacity(0.55)], startPoint: .top, endPoint: .bottom)
            Circle().fill(pair.1.opacity(0.35)).frame(width: 300, height: 300).blur(radius: 64).offset(x: 150, y: -270)
            Circle().fill(Color(hex: 0xFFE0B8).opacity(0.35)).frame(width: 240, height: 240).blur(radius: 60).offset(x: -150, y: 280)
            VStack(spacing: 14) {
                HStack {
                    Text("🐳 Ledger 消费人格测试").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(ink)
                    Spacer()
                    Text("MY SPENDING PERSONA").font(.system(size: 10, weight: .heavy, design: .rounded)).foregroundStyle(sub)
                }
                Spacer(minLength: 4)
                Text(persona.emoji).font(.system(size: 112))
                    .frame(width: 180, height: 180)
                    .background(Color.white.opacity(0.65), in: Circle())
                    .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                    .shadow(color: pair.1.opacity(0.35), radius: 24, y: 10)
                VStack(spacing: 4) {
                    Text("\(nickname) 的消费人格是").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(sub)
                    Text(persona.title).font(.system(size: 42, weight: .black, design: .rounded)).foregroundStyle(ink)
                    Text(persona.subtitle).font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(sub)
                }
                VStack(spacing: 10) {
                    ForEach(Array(persona.traits.enumerated()), id: \.offset) { pairItem in
                        HStack(spacing: 8) {
                            Circle().fill(pair.1).frame(width: 8, height: 8)
                            Text(pairItem.element).font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(ink)
                            Spacer()
                        }
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
                .padding(.horizontal, 6)
                VStack(alignment: .leading, spacing: 4) {
                    Text("🐳 小鲸鱼建议").font(.system(size: 12.5, weight: .heavy, design: .rounded)).foregroundStyle(sub)
                    Text(persona.advice).font(.system(size: 13.5, weight: .semibold, design: .rounded)).foregroundStyle(ink).lineSpacing(3)
                }
                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                Spacer(minLength: 4)
                HStack {
                    Text("基于 \(persona.sampleCount) 笔真实账单 · 你的账本只属于你").font(.system(size: 11.5, weight: .bold, design: .rounded)).foregroundStyle(sub)
                    Spacer()
                    Text("iOS 18–27").font(.system(size: 11.5, weight: .heavy, design: .rounded)).foregroundStyle(Color(hex: 0x3EA5FF))
                }
            }
            .padding(26)
        }
    }
}

private struct PersonaHeroCard: View {
    let p: SpendingPersona

    private var gradient: LinearGradient {
        XMColor.funGradients[p.gradientIndex % XMColor.funGradients.count]
    }

    var body: some View {
        VStack(spacing: 8) {
            Text("我的消费人格是")
                .font(XMFont.rounded(13, weight: .bold))
                .foregroundStyle(XMColor.textSecondary)
            Text(p.emoji)
                .font(.system(size: 74))
                .frame(width: 120, height: 120)
                .background(Color.white.opacity(0.55), in: Circle())
                .overlay(Circle().strokeBorder(.white, lineWidth: 2))
            Text(p.title)
                .font(XMFont.rounded(30, weight: .heavy))
                .foregroundStyle(XMColor.textPrimary)
            Text(p.subtitle)
                .font(XMFont.rounded(14.5, weight: .semibold))
                .foregroundStyle(XMColor.textSecondary)
                .multilineTextAlignment(.center)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(Array(p.traits.enumerated()), id: \.offset) { pair in
                    traitChip(text: pair.element, index: pair.offset)
                }
            }
            .padding(.top, 4)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(Color.white.opacity(0.86))
                .overlay {
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(gradient.opacity(0.30))
                }
        }
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(.white.opacity(0.9), lineWidth: 1.2))
        .shadow(color: XMColor.blue.opacity(0.16), radius: 16, y: 8)
    }

    private func traitChip(text: String, index: Int) -> some View {
        let chipGradient: LinearGradient = XMColor.funGradients[(p.gradientIndex + index + 1) % XMColor.funGradients.count]
        return Text(text)
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(XMColor.textPrimary.opacity(0.88))
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(chipGradient.opacity(0.42), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
