import SwiftUI

// MARK: - Liquid Glass 设计系统
//
// iOS 26 / 27：走系统原生 Liquid Glass（glassEffect / glassProminent / glass 按钮 / GlassEffectContainer），
// 自动获得系统级折射、高光、按压形变与新特 Multitasking 适配；
// iOS 18–25：自动回退到 ultraThinMaterial + 白色高光描边 + 蓝色柔影，视觉语言保持一致。

struct GlassBackground: ViewModifier {
    var radius: CGFloat = 26
    var tint: Color?
    var interactive: Bool = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if #available(iOS 26.0, *) {
            content.glassEffect(glass, in: shape)
        } else {
            content.background {
                shape
                    .fill(.ultraThinMaterial)
                    .overlay {
                        shape.fill(LinearGradient(
                            colors: [Color.white.opacity(0.55), Color.white.opacity(0.10)],
                            startPoint: .topLeading, endPoint: .bottomTrailing))
                    }
                    .overlay { shape.strokeBorder(Color.white.opacity(0.62), lineWidth: 0.8) }
                    .shadow(color: Color(hex: 0x3EA5FF).opacity(0.10), radius: 18, x: 0, y: 8)
            }
        }
    }

    @available(iOS 26.0, *)
    private var glass: Glass {
        var g = Glass.regular
        if let tint { g = g.tint(tint) }
        if interactive { g = g.interactive() }
        return g
    }
}

extension View {
    /// 液态玻璃卡片底（不裁剪内容，内容自己控制内边距）
    func glassCard(radius: CGFloat = 26, tint: Color? = nil, interactive: Bool = false) -> some View {
        modifier(GlassBackground(radius: radius, tint: tint, interactive: interactive))
    }
}

/// iOS 26 的 GlassEffectContainer：让相邻的多个玻璃元素共享采样、合并形变。
/// 低版本直接透传。
struct GlassGroup<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder var content: () -> Content

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) { content() }
        } else {
            content()
        }
    }
}

// MARK: - 蓝色液态 hero 卡片表面（品牌蓝渐变 + 高光扫过 + 气泡）

struct HeroBlueSurface: ViewModifier {
    var radius: CGFloat = 30
    var gradient: LinearGradient = XMColor.heroGradient
    var glow: Color = Color(hex: 0x4A9BFF)

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content.background {
            ZStack {
                shape.fill(gradient)
                // 斜向高光带
                Ellipse()
                    .fill(Color.white.opacity(0.20))
                    .frame(width: 300, height: 170)
                    .blur(radius: 42)
                    .offset(x: 120, y: -90)
                // 液态气泡
                Circle()
                    .fill(Color.white.opacity(0.10))
                    .frame(width: 200, height: 200)
                    .offset(x: 140, y: 96)
                Circle()
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 1.2)
                    .frame(width: 170, height: 170)
                    .offset(x: 126, y: 112)
                Circle()
                    .fill(Color.white.opacity(0.08))
                    .frame(width: 74, height: 74)
                    .offset(x: 68, y: 132)
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(LinearGradient(
                    colors: [Color.white.opacity(0.75), Color.white.opacity(0.10)],
                    startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }
            .shadow(color: glow.opacity(0.32), radius: 26, x: 0, y: 12)
        }
    }
}

extension View {
    func heroBlue(radius: CGFloat = 30, gradient: LinearGradient = XMColor.heroGradient, glow: Color = Color(hex: 0x4A9BFF)) -> some View {
        modifier(HeroBlueSurface(radius: radius, gradient: gradient, glow: glow))
    }
}

// MARK: - 按钮样式

/// 主按钮：iOS 26 用系统 Liquid Glass 强调按钮（.glassProminent），低版本用蓝色渐变胶囊
struct GlassPrimaryButton: View {
    let title: String
    var systemImage: String?
    var tint: Color = XMColor.blue
    var isEnabled: Bool = true
    var accessibilityID: String? = nil
    let action: () -> Void

    init(_ title: String, systemImage: String? = nil, tint: Color = XMColor.blue, isEnabled: Bool = true, accessibilityID: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.isEnabled = isEnabled
        self.accessibilityID = accessibilityID
        self.action = action
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            Button(action: action) { label }
                .buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .tint(tint)
                .disabled(!isEnabled)
                .accessibilityIdentifier(accessibilityID ?? "")
        } else {
            Button(action: action) { label }
                .buttonStyle(FallbackProminentButtonStyle(tint: tint))
                .disabled(!isEnabled)
                .accessibilityIdentifier(accessibilityID ?? "")
        }
    }

    private var label: some View {
        HStack(spacing: 6) {
            if let systemImage { Image(systemName: systemImage).font(.system(size: 15, weight: .semibold)) }
            Text(title).font(XMFont.rounded(16, weight: .semibold))
        }
        .frame(maxWidth: .infinity, minHeight: 48)
        .padding(.horizontal, 10)
    }
}

struct FallbackProminentButtonStyle: ButtonStyle {
    var tint: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(
                LinearGradient(colors: [tint.opacity(0.92), tint], startPoint: .top, endPoint: .bottom),
                in: Capsule()
            )
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.8) }
            .shadow(color: tint.opacity(0.35), radius: 12, x: 0, y: 6)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

/// 次按钮：iOS 26 用系统 .glass 按钮，低版本用玻璃胶囊
struct GlassSecondaryButton: View {
    let title: String
    var systemImage: String?
    var tint: Color = XMColor.blue
    let action: () -> Void

    init(_ title: String, systemImage: String? = nil, tint: Color = XMColor.blue, action: @escaping () -> Void) {
        self.title = title
        self.systemImage = systemImage
        self.tint = tint
        self.action = action
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            Button(action: action) { label }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .tint(tint)
        } else {
            Button(action: action) { label }
                .buttonStyle(FallbackGlassButtonStyle(tint: tint))
        }
    }

    private var label: some View {
        HStack(spacing: 6) {
            if let systemImage { Image(systemName: systemImage).font(.system(size: 14, weight: .semibold)) }
            Text(title).font(XMFont.rounded(15, weight: .semibold))
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .padding(.horizontal, 10)
    }
}

struct FallbackGlassButtonStyle: ButtonStyle {
    var tint: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(tint)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.6), lineWidth: 0.8) }
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// 圆形玻璃图标按钮（返回、关闭、主题切换等）
struct GlassIconButton: View {
    let systemImage: String
    var size: CGFloat = 40
    var tint: Color = XMColor.textPrimary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.42, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassCard(radius: size / 2, interactive: true)
        .accessibilityLabel(Text(systemImage))
    }
}

/// 可点击的玻璃卡片（带按压缩放）
struct PressableGlassStyle: ButtonStyle {
    var radius: CGFloat = 26
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}