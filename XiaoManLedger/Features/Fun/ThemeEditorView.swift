import SwiftUI
import UIKit

// MARK: - v3.4 主题编辑器：自己调白蓝渐变底板 / 主色 / 高光，实时预览并保存为「我的主题」

struct ThemeEditorView: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var theme = ThemeManager.shared

    @State private var mainColor: Color = Color(hex: 0x3EA5FF)
    @State private var heroStart: Color = Color(hex: 0x6FD3FF)
    @State private var heroEnd: Color = Color(hex: 0x8E9BFF)
    @State private var pageTail: Color = Color(hex: 0xE2F5FF)
    @State private var loaded = false

    private var draftPalette: ThemePalette {
        var base = ThemeCatalog.pack("candy").palette
        let main = UIColor(mainColor).xmHexInt
        let start = UIColor(heroStart).xmHexInt
        let end = UIColor(heroEnd).xmHexInt
        let tail = UIColor(pageTail).xmHexInt
        base.blue = main
        base.sky = UIColor(heroStart).xmHexInt.opacityLighten(0.18)
        base.indigo = end
        base.teal = UIColor(heroStart).xmHexInt.opacityLighten(0.10)
        base.heroHexes = [start, main, end]
        base.assetHexes = [start.opacityLighten(0.15), main, end.opacityLighten(0.10)]
        base.pageLight = [0xFFFFFF, tail.opacityLighten(0.55), tail, tail.opacityLighten(0.10)]
        return base
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("🎨 主题编辑器").font(XMFont.rounded(22, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                            Text("调出只属于你的白蓝渐变 · 保存后全局生效").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                        }
                        Spacer()
                        GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                    }
                    previewCard
                    pickerCard
                    presetCard
                    GlassPrimaryButton("保存并应用「我的主题」", systemImage: "paintbrush.fill") {
                        theme.saveCustom(draftPalette)
                        Haptics.success()
                        store.showToast("已应用你的专属主题 🎨", style: .success)
                        dismiss()
                    }
                    if theme.customPalette != nil {
                        GlassSecondaryButton("恢复系统糖果蓝", systemImage: "arrow.counterclockwise") {
                            theme.clearCustom()
                            store.showToast("已恢复糖果蓝 🐳", style: .info)
                            Haptics.soft()
                        }
                    }
                }
                .padding(20).padding(.top, 8).padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let p = theme.customPalette ?? ThemeCatalog.pack("candy").palette
            mainColor = Color(hex: p.blue)
            heroStart = Color(hex: p.heroHexes.first ?? p.blue)
            heroEnd = Color(hex: p.heroHexes.last ?? p.indigo)
            pageTail = Color(hex: p.pageLight.last ?? 0xE2F5FF)
        }
    }

    private var previewCard: some View {
        let p = draftPalette
        return VStack(spacing: 12) {
            HStack {
                Text("\(DateKey.monthTitle(DateKey.currentYM()))支出 · 月度概览").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                Spacer()
                Text("预览").font(.system(size: 11.5, weight: .bold)).foregroundStyle(.white)
                    .padding(.horizontal, 9).padding(.vertical, 4).background(.white.opacity(0.2), in: Capsule())
            }
            Text("¥1,827.89").font(XMFont.amount(36, weight: .heavy)).foregroundStyle(.white)
            HStack(spacing: 10) {
                miniPreview("🍜 餐饮", Color(xmHex: "#FFB347"))
                miniPreview("🧋 饮品", Color(xmHex: "#FF8FBF"))
                miniPreview("🚇 交通", Color(xmHex: "#5FE0C4"))
            }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [Color(hex: p.heroHexes[0]), Color(hex: p.heroHexes[1]), Color(hex: p.heroHexes[2])], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.65), lineWidth: 1))
        .shadow(color: Color(hex: p.blue).opacity(0.25), radius: 16, y: 8)
        .overlay(alignment: .bottom) {
            LinearGradient(colors: [.clear, Color(hex: p.pageLight.last ?? 0xE2F5FF).opacity(0.65)], startPoint: .top, endPoint: .bottom)
                .frame(height: 22).clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous)).allowsHitTesting(false)
        }
    }

    private func miniPreview(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(title).font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
        }
        .padding(.horizontal, 9).padding(.vertical, 6).background(.white.opacity(0.18), in: Capsule())
    }

    private var pickerCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("四个颜色，调出你的风格").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            colorRow("主色（按钮 / 强调）", $mainColor)
            colorRow("Hero 渐变起点", $heroStart)
            colorRow("Hero 渐变终点", $heroEnd)
            colorRow("底板渐变尾色（建议浅色）", $pageTail)
            Text("小提示：底板尾色越浅，白蓝液态玻璃越通透；主色建议保持中高明度，避免深蓝显得沉闷。")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func colorRow(_ title: String, _ binding: Binding<Color>) -> some View {
        HStack {
            Text(title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
            Spacer()
            ColorPicker("", selection: binding, supportsOpacity: false).labelsHidden()
                .accessibilityLabel(title)
        }
    }

    private var presetCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("灵感预设 · 点一下填入").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            HStack(spacing: 10) {
                presetButton("晴空白云", 0x5BB8FF, 0x9ADFFF, 0xEAF8FF, 0xF4FBFF)
                presetButton("海盐薄荷", 0x35B7B0, 0x8FE6DC, 0xB7C8FF, 0xEAFBF7)
                presetButton("蜜桃乌龙", 0xFF8E7A, 0xFFC2B0, 0xFFB7C8, 0xFFF1EA)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func presetButton(_ name: String, _ main: UInt32, _ start: UInt32, _ end: UInt32, _ tail: UInt32) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                mainColor = Color(hex: main); heroStart = Color(hex: start); heroEnd = Color(hex: end); pageTail = Color(hex: tail)
            }
            Haptics.tap()
        } label: {
            VStack(spacing: 5) {
                Circle().fill(LinearGradient(colors: [Color(hex: start), Color(hex: main), Color(hex: end)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 34, height: 34)
                    .overlay(Circle().strokeBorder(.white.opacity(0.85), lineWidth: 2))
                Text(name).font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

private extension UIColor {
    var xmHexInt: UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return (UInt32(Swift.max(0, Swift.min(255, r * 255))) << 16) | (UInt32(Swift.max(0, Swift.min(255, g * 255))) << 8) | UInt32(Swift.max(0, Swift.min(255, b * 255)))
    }
}

private extension UInt32 {
    /// 往白色方向提亮（ratio 0...1）
    func opacityLighten(_ ratio: Double) -> UInt32 {
        let r = Double((self >> 16) & 0xFF), g = Double((self >> 8) & 0xFF), b = Double(self & 0xFF)
        let t = Swift.max(0.0, Swift.min(1.0, ratio))
        let nr = UInt32(Swift.min(255.0, r + (255.0 - r) * t))
        let ng = UInt32(Swift.min(255.0, g + (255.0 - g) * t))
        let nb = UInt32(Swift.min(255.0, b + (255.0 - b) * t))
        return (nr << 16) | (ng << 8) | nb
    }
}