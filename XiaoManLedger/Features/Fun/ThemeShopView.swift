import SwiftUI

// MARK: - 主题皮肤商店：8 套皮肤，一键换肤（换肤后自动回到首页预览新主题）

struct ThemeShopView: View {
    @Environment(LedgerStore.self) private var store
    @State private var theme = ThemeManager.shared
    @State private var previewID: String = ThemeManager.shared.currentID
    @State private var showEditor = false
    @State private var showIcons = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("主题皮肤")
                    topCard
                    editorEntry
                    iconEntry
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(ThemeCatalog.packs) { pack in
                            themeCard(pack)
                        }
                    }
                    tipsCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { previewID = theme.currentID }
        .sheet(isPresented: $showEditor) {
            ThemeEditorView().environment(store)
        }
        .sheet(isPresented: $showIcons) {
            AppIconPickerView()
        }
    }

    private var iconEntry: some View {
        Button {
            Haptics.tap()
            showIcons = true
        } label: {
            HStack(spacing: 12) {
                Text("🍑").font(.system(size: 24))
                    .frame(width: 46, height: 46)
                    .background(XMColor.funGradients[2], in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("App 图标 · 四套皮肤").font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("晴空小鲸鱼 / 蜜桃汽水 / 抹茶奶绿 / 星夜深蓝，一键更换")
                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary)
            }
            .padding(12).glassCard(radius: 22, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private var editorEntry: some View {
        Button {
            Haptics.tap()
            showEditor = true
        } label: {
            HStack(spacing: 12) {
                Text("🎨").font(.system(size: 24))
                    .frame(width: 46, height: 46)
                    .background(XMColor.funGradients[4], in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("主题编辑器 · 我的主题").font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("自己调白蓝渐变底板和主色，实时预览，保存后全局生效")
                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary)
            }
            .padding(12).glassCard(radius: 22, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private var topCard: some View {
        let pack = theme.pack
        return HStack(spacing: 14) {
            MascotOrb(emoji: pack.emoji, size: 56, gradientIndex: 0)
            VStack(alignment: .leading, spacing: 3) {
                Text("当前皮肤 · \(pack.name)").font(XMFont.rounded(18, weight: .heavy)).foregroundStyle(.white)
                Text("已收集 \(ThemeManager.usedThemesCount) / \(ThemeCatalog.packs.count) 套 · 点击任意皮肤立即换装")
                    .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.94))
            }
            Spacer(minLength: 0)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    private func themeCard(_ pack: ThemePack) -> some View {
        let selected = theme.currentID == pack.id
        let using = previewID == pack.id
        return Button {
            guard theme.currentID != pack.id else { Haptics.tap(); store.showToast("已经在用「\(pack.name)」啦", style: .info); return }
            Haptics.coin()
            store.showToast("已换上新皮肤：\(pack.emoji) \(pack.name)", style: .success)
            theme.select(pack.id)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(LinearGradient(colors: pack.previewColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(height: 92)
                        .overlay(alignment: .bottomLeading) {
                            HStack(spacing: 5) {
                                ForEach(Array(packPaletteDots(pack).enumerated()), id: \.offset) { pair in
                                    Circle().fill(pair.element).frame(width: 14, height: 14)
                                        .overlay(Circle().strokeBorder(.white.opacity(0.8), lineWidth: 1))
                                }
                            }
                            .padding(10)
                        }
                    if using {
                        Text("使用中").font(.system(size: 10.5, weight: .heavy)).foregroundStyle(.white)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(XMColor.blue.opacity(0.9), in: Capsule())
                            .padding(8)
                    }
                }
                HStack(alignment: .center, spacing: 6) {
                    Text(pack.emoji).font(.system(size: 20))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(pack.name).font(XMFont.rounded(15.5, weight: .heavy)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        Text(pack.subtitle).font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: selected ? "checkmark.circle.fill" : "paintbrush.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(selected ? XMColor.blue : XMColor.textTertiary.opacity(0.6))
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 24, tint: selected ? XMColor.blue.opacity(0.08) : nil, interactive: true)
        }
        .buttonStyle(.plain)
    }

    private func packPaletteDots(_ pack: ThemePack) -> [Color] {
        let p = pack.palette
        return [Color(hex: p.blue), Color(hex: p.mint), Color(hex: p.lemon), Color(hex: p.pink)]
    }

    private var tipsCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("🎨").font(.system(size: 20))
            Text("换肤会同时改变背景光斑、主色按钮、糖果渐变和卡片色调；已经记下的账、预算和目标不会受任何影响。主题也会同步到小组件的背景色。")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }
}
