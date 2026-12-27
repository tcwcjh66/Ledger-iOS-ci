import SwiftUI
import UIKit

// MARK: - v6.0 主题与动效 2.0：12 套主题即时切换、4 套新皮肤、图标包、分享卡片模板、节日彩蛋

struct ThemeMotionV6View: View {
    @Environment(LedgerStore.self) private var store
    @State private var theme = ThemeManager.shared
    @State private var showIconPicker = false
    @State private var selectedTemplateID = ThemeMotionV6.templates.first?.id ?? "glass"

    private var selectedTemplate: ShareTemplateV6 {
        ThemeMotionV6.templates.first { $0.id == selectedTemplateID } ?? ThemeMotionV6.templates[0]
    }
    private var currentIconName: String {
        switch UIApplication.shared.alternateIconName {
        case "AppIconPeach": return "蜜桃"
        case "AppIconMatcha": return "抹茶"
        case "AppIconMidnight": return "星夜深蓝"
        default: return "默认 · 冰蓝账页"
        }
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("主题与动效 2.0")
                    heroCard
                    seasonCard
                    allThemesCard
                    iconCard
                    accentCard
                    shareCard
                    easterCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showIconPicker) {
            AppIconPickerView()
        }
    }

    private var heroCard: some View {
        HStack(spacing: 12) {
            MascotOrb(emoji: theme.pack.emoji, size: 50, gradientIndex: 2)
            VStack(alignment: .leading, spacing: 3) {
                Text("当前皮肤：\(theme.pack.name)")
                    .font(XMFont.rounded(16, weight: .bold))
                    .foregroundStyle(XMColor.textPrimary)
                Text("\(theme.pack.subtitle) · 共 \(ThemeCatalog.packs.count) 套主题，白蓝渐变与液态玻璃全页面同步生效")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .glassCard(radius: 24)
    }

    private var seasonCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "v6 主题季 · 4 套新皮肤", trailingText: "一键换肤")
            ForEach(ThemeMotionV6.seasons) { season in
                let pack = ThemeCatalog.pack(season.themeID)
                let active = theme.currentID == season.themeID
                Button {
                    theme.select(season.themeID)
                    Haptics.tap()
                    store.showToast("已换成「\(season.name)」", style: .success)
                } label: {
                    HStack(spacing: 10) {
                        HStack(spacing: -6) {
                            ForEach(Array(pack.previewColors.enumerated()), id: \.offset) { _, c in
                                Circle().fill(c).frame(width: 24, height: 24)
                                    .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 1.2))
                            }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text("\(season.emoji) \(season.name)")
                                    .font(XMFont.rounded(14, weight: .bold))
                                    .foregroundStyle(XMColor.textPrimary)
                                V6Tag(text: season.badge, color: active ? XMColor.green : XMColor.blue)
                            }
                            Text(season.tagline)
                                .font(.system(size: 11.8, weight: .medium))
                                .foregroundStyle(XMColor.textSecondary)
                        }
                        Spacer(minLength: 4)
                        Image(systemName: active ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(active ? XMColor.green : XMColor.textTertiary.opacity(0.55))
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(active ? 0.68 : 0.46), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(active ? XMColor.blue.opacity(0.55) : Color.white.opacity(0.65), lineWidth: active ? 1.4 : 0.8))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var allThemesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "全部主题", trailingText: "\(ThemeCatalog.packs.count) 套 · 点一下立即生效")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(ThemeCatalog.packs) { pack in
                    let active = theme.currentID == pack.id
                    Button {
                        theme.select(pack.id)
                        Haptics.tap()
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Text(pack.emoji).font(.system(size: 21))
                                Text(pack.name)
                                    .font(XMFont.rounded(13.5, weight: .bold))
                                    .foregroundStyle(XMColor.textPrimary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                Spacer(minLength: 0)
                                if active {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 13, weight: .bold))
                                        .foregroundStyle(XMColor.blue)
                                }
                            }
                            Text(pack.subtitle)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(XMColor.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            HStack(spacing: 4) {
                                ForEach(Array(pack.previewColors.enumerated()), id: \.offset) { _, c in
                                    Capsule().fill(c).frame(height: 7)
                                }
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(active ? 0.72 : 0.48), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(active ? XMColor.blue.opacity(0.6) : Color.white.opacity(0.7), lineWidth: active ? 1.4 : 0.8))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var iconCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "App 图标包", trailingText: "当前：\(currentIconName)")
            HStack(spacing: 11) {
                if let img = UIImage(named: UIApplication.shared.alternateIconName ?? "AppIcon") {
                    Image(uiImage: img).resizable().scaledToFill()
                        .frame(width: 52, height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(Color.white.opacity(0.8), lineWidth: 1))
                } else {
                    Text("📘").font(.system(size: 28))
                        .frame(width: 52, height: 52)
                        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("4 款趣味但不幼稚的桌面图标")
                        .font(XMFont.rounded(14, weight: .bold))
                        .foregroundStyle(XMColor.textPrimary)
                    Text("默认冰蓝账页 / 蜜桃 / 抹茶 / 星夜深蓝；随时可以换回，数据不受影响。")
                        .font(.system(size: 11.8, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            GlassSecondaryButton("打开图标工坊", systemImage: "app.badge", tint: XMColor.blue) {
                showIconPicker = true
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var accentCard: some View {
        let suggestions = ThemeMotionV6.accentHexSuggestions(forThemeID: theme.currentID)
        return VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "一键主色实验室", trailingText: theme.currentID == "custom" ? "当前为自定义主题" : "点色块生成自定义主题")
            Text("挑一个顺眼的强调色，会基于当前「\(theme.pack.name)」生成专属自定义配色并立即应用；想换回随时点上面任意主题。")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                ForEach(suggestions, id: \.self) { hex in
                    Button {
                        var p = theme.pack.palette
                        p.blue = hex
                        p.sky = hex
                        theme.saveCustom(p)
                        Haptics.success()
                        store.showToast("已生成并应用自定义主题", style: .success)
                    } label: {
                        Circle().fill(Color(hex: hex)).frame(width: 40, height: 40)
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.9), lineWidth: 2))
                            .shadow(color: Color(hex: hex).opacity(0.35), radius: 5, y: 2)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                if theme.customPalette != nil {
                    Button("恢复默认") {
                        theme.clearCustom()
                        Haptics.tap()
                    }
                    .font(XMFont.rounded(12, weight: .bold))
                    .foregroundStyle(XMColor.orange)
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var shareCard: some View {
        let tpl = selectedTemplate
        let nickname = store.data.settings.nickname.isEmpty ? "我" : store.data.settings.nickname
        let text = ThemeMotionV6.shareText(data: store.data, template: tpl, nickname: nickname)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "分享卡片模板", trailingText: "本月数据实时生成")
            HStack(spacing: 7) {
                ForEach(ThemeMotionV6.templates) { t in
                    let active = t.id == selectedTemplateID
                    Button {
                        selectedTemplateID = t.id
                        Haptics.tap()
                    } label: {
                        VStack(spacing: 3) {
                            Text(t.emoji).font(.system(size: 15))
                            Text(t.title)
                                .font(XMFont.rounded(11.5, weight: .bold))
                                .foregroundStyle(active ? .white : XMColor.textPrimary)
                        }
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .frame(maxWidth: .infinity)
                        .background(active ? AnyShapeStyle(LinearGradient(colors: t.colorsHex.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color.white.opacity(0.55)), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("\(tpl.emoji) \(tpl.title) · Ledger")
                    .font(XMFont.rounded(16, weight: .heavy))
                    .foregroundStyle(.white)
                Text(tpl.tagline)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.white.opacity(0.9))
                Text(text)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.96))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: tpl.colorsHex.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: Color(hex: tpl.colorsHex[1]).opacity(0.3), radius: 12, y: 6)
            Button {
                UIPasteboard.general.string = text
                Haptics.success()
                store.showToast("\(tpl.title) 卡片文案已复制", style: .success)
            } label: {
                Label("复制「\(tpl.title)」分享文案", systemImage: "square.and.arrow.up")
                    .font(XMFont.rounded(14, weight: .bold))
                    .foregroundStyle(XMColor.blue)
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(Color.white.opacity(0.58), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var easterCard: some View {
        let egg = ThemeMotionV6.easterEgg(now: Date())
        return VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "节日彩蛋", trailingText: egg == nil ? "等待节日解锁" : "今日已掉落")
            if let egg {
                V6InfoBanner(icon: egg.emoji, title: egg.title, message: egg.message, color: XMColor.pink)
            } else {
                V6InfoBanner(icon: "🎁", title: "今天暂时没有节日彩蛋",
                             message: "元旦、情人节、儿童节、万圣节、圣诞节当天打开 Ledger 会掉落限定彩蛋与小鲸鱼语音祝福；日常惊喜还可以在首页扭蛋里抽到。",
                             color: XMColor.lilac)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }
}