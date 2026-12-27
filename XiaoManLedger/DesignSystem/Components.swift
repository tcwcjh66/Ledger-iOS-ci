import SwiftUI

// MARK: - 页面底板：白 → 冰蓝 → 天蓝 渐变 + 柔光斑（深色为午夜蓝）

struct AuroraBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            LinearGradient(colors: scheme == .dark ? XMColor.pageDark : XMColor.pageLight,
                           startPoint: .top, endPoint: .bottom)
            // 糖果色柔光斑：晴空蓝 / 薄荷 / 蜜桃 / 丁香 / 柠檬，轮换漂浮感
            Circle().fill(XMColor.sky.opacity(scheme == .dark ? 0.22 : 0.42))
                .frame(width: 320, height: 320).blur(radius: 66).offset(x: 140, y: -290)
            Circle().fill(XMColor.mint.opacity(scheme == .dark ? 0.14 : 0.34))
                .frame(width: 250, height: 250).blur(radius: 70).offset(x: -150, y: 90)
            Circle().fill(XMColor.peach.opacity(scheme == .dark ? 0.10 : 0.30))
                .frame(width: 230, height: 230).blur(radius: 74).offset(x: 150, y: 320)
            Circle().fill(XMColor.lilac.opacity(scheme == .dark ? 0.12 : 0.32))
                .frame(width: 300, height: 300).blur(radius: 84).offset(x: -120, y: 600)
            Circle().fill(XMColor.lemon.opacity(scheme == .dark ? 0.08 : 0.26))
                .frame(width: 180, height: 180).blur(radius: 56).offset(x: 120, y: 820)
            // 小气泡点缀：让页面不只是单调渐变
            bubble(size: 14, x: -132, y: -250, a: 0.55)
            bubble(size: 9, x: 118, y: -170, a: 0.45)
            bubble(size: 18, x: 150, y: 80, a: 0.35)
            bubble(size: 10, x: -154, y: 410, a: 0.40)
            bubble(size: 12, x: 66, y: 560, a: 0.32)
            bubble(size: 8, x: -64, y: 720, a: 0.38)
            sparkle(x: 132, y: 240, color: 0xFFD45E)
            sparkle(x: -140, y: 520, color: 0x7AD7FF)
            sparkle(x: 146, y: 640, color: 0xFF9EC4)
            sparkle(x: -110, y: 20, color: 0x9FD9C9)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func bubble(size: CGFloat, x: CGFloat, y: CGFloat, a: Double) -> some View {
        Circle()
            .fill(Color.white.opacity(scheme == .dark ? a * 0.35 : a))
            .overlay(Circle().strokeBorder(Color.white.opacity(scheme == .dark ? 0.18 : 0.85), lineWidth: 1))
            .frame(width: size, height: size)
            .offset(x: x, y: y)
    }

    private func sparkle(x: CGFloat, y: CGFloat, color: UInt32) -> some View {
        Image(systemName: "sparkle")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(Color(hex: color).opacity(scheme == .dark ? 0.45 : 0.72))
            .offset(x: x, y: y)
    }
}

/// 趣味萌宠小徽章：圆形糖果渐变 + emoji，用在首页问候、空状态与功能入口
struct MascotOrb: View {
    var emoji: String = "🐳"
    var size: CGFloat = 46
    var gradientIndex: Int = 0

    var body: some View {
        let g = XMColor.funGradients[abs(gradientIndex) % XMColor.funGradients.count]
        ZStack {
            Circle().fill(g)
            Circle().fill(Color.white.opacity(0.28)).frame(width: size * 0.42, height: size * 0.42)
                .offset(x: -size * 0.18, y: -size * 0.22)
            Text(emoji).font(.system(size: size * 0.52))
            Image(systemName: "sparkle").font(.system(size: size * 0.22, weight: .bold))
                .foregroundStyle(.white.opacity(0.95)).offset(x: size * 0.32, y: -size * 0.34)
        }
        .frame(width: size, height: size)
        .shadow(color: XMColor.blue.opacity(0.22), radius: 8, x: 0, y: 4)
        .accessibilityHidden(true)
    }
}

/// 糖果渐变胶囊标签（趣味贴纸风）
struct FunPill: View {
    let text: String
    var emoji: String? = nil
    var index: Int = 0

    var body: some View {
        let g = XMColor.funGradients[abs(index) % XMColor.funGradients.count]
        HStack(spacing: 4) {
            if let emoji { Text(emoji).font(.system(size: 12)) }
            Text(text).font(XMFont.rounded(12, weight: .bold)).foregroundStyle(XMColor.textPrimary.opacity(0.85))
        }
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(g, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.7), lineWidth: 0.8))
    }
}

// MARK: - 品牌标识

struct LogoBadge: View {
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .fill(XMColor.heroGradient)
                .overlay {
                    RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.55), lineWidth: 0.8)
                }
                .shadow(color: XMColor.blue.opacity(0.35), radius: 10, x: 0, y: 5)
            Circle()
                .fill(Color.white)
                .frame(width: size * 0.62, height: size * 0.62)
            Text("¥")
                .font(.system(size: size * 0.42, weight: .heavy, design: .rounded))
                .foregroundStyle(XMColor.blue)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - 通用组件

struct GlassCard<Content: View>: View {
    var radius: CGFloat = 26
    var padding: CGFloat = 16
    var tint: Color? = nil
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .glassCard(radius: radius, tint: tint)
    }
}

struct SectionHeader: View {
    let title: String
    var trailingText: String? = nil
    var onTrailingTap: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(XMFont.rounded(20, weight: .bold))
                .foregroundStyle(XMColor.textPrimary)
            Spacer()
            if let trailingText {
                if let onTrailingTap {
                    Button(action: onTrailingTap) {
                        HStack(spacing: 2) {
                            Text(trailingText)
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                        }
                        .font(XMFont.rounded(14, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(trailingText)
                        .font(XMFont.rounded(14, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                }
            }
        }
        .padding(.horizontal, 4)
    }
}

struct ProgressBar: View {
    var progress: Double
    var tint: Color = XMColor.blue
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.25))
                Capsule()
                    .fill(tint)
                    .frame(width: max(height, geo.size.width * CGFloat(min(1, max(0, progress)))))
            }
        }
        .frame(height: height)
    }
}

/// 资产负债/预算页用的浅色进度条
struct TrackBar: View {
    var progress: Double
    var tint: Color = XMColor.blue
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(XMColor.track)
                Capsule()
                    .fill(tint)
                    .frame(width: max(0, min(geo.size.width, geo.size.width * CGFloat(min(1, max(0, progress))))))
            }
        }
        .frame(height: height)
    }
}

struct ProgressRing: View {
    var progress: Double
    var lineWidth: CGFloat = 7
    var tint: Color = XMColor.blue

    var body: some View {
        ZStack {
            Circle().stroke(XMColor.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(min(1, max(0, progress))))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.snappy(duration: 0.5), value: progress)
        }
    }
}

struct CategoryIconBadge: View {
    let icon: String
    let colorHex: String
    var size: CGFloat = 42

    var body: some View {
        Text(icon)
            .font(.system(size: size * 0.48))
            .frame(width: size, height: size)
            .background(Color(xmHex: colorHex).opacity(0.16), in: RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
    }
}

/// iOS 风格分段控件（玻璃底 + 白色滑块）
struct GlassSegmented<T: Hashable>: View {
    struct Option: Identifiable {
        let id: Int
        let value: T
        let title: String
    }

    let options: [Option]
    @Binding var selection: T
    @Namespace private var ns

    init(options: [(T, String)], selection: Binding<T>) {
        self.options = options.enumerated().map { Option(id: $0.offset, value: $0.element.0, title: $0.element.1) }
        self._selection = selection
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options) { opt in
                Button {
                    withAnimation(.snappy(duration: 0.25)) { selection = opt.value }
                } label: {
                    Text(opt.title)
                        .font(XMFont.rounded(14, weight: selection == opt.value ? .bold : .medium))
                        .foregroundStyle(selection == opt.value ? XMColor.textPrimary : XMColor.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if selection == opt.value {
                                Capsule()
                                    .fill(XMColor.selectorFill)
                                    .shadow(color: Color(hex: 0x3EA5FF).opacity(0.12), radius: 6, y: 2)
                                    .matchedGeometryEffect(id: "segment", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .glassCard(radius: 20)
    }
}

struct MonthSwitcher: View {
    @Binding var ym: String
    var now: Date = Date()

    private var currentYM: String { DateKey.currentYM(now: now) }

    var body: some View {
        HStack(spacing: 14) {
            stepButton("chevron.left") { ym = DateKey.shiftMonth(ym, by: -1) }
            Text(DateKey.monthTitle(ym))
                .font(XMFont.rounded(18, weight: .bold))
                .foregroundStyle(XMColor.textPrimary)
                .frame(minWidth: 112)
                .contentTransition(.numericText())
            stepButton("chevron.right", disabled: ym >= currentYM) { ym = DateKey.shiftMonth(ym, by: 1) }
        }
    }

    private func stepButton(_ icon: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(disabled ? XMColor.textTertiary : XMColor.textPrimary)
                .frame(width: 34, height: 34)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassCard(radius: 17, interactive: true)
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    var message: String = ""
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 12) {
            Text(icon).font(.system(size: 46))
            Text(title)
                .font(XMFont.rounded(17, weight: .bold))
                .foregroundStyle(XMColor.textPrimary)
            if !message.isEmpty {
                Text(message)
                    .font(.system(size: 14))
                    .foregroundStyle(XMColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
            }
            if let actionTitle, let action {
                GlassPrimaryButton(actionTitle, action: action)
                    .frame(maxWidth: 200)
                    .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .padding(.horizontal, 22)
        .glassCard(radius: 28)
    }
}

/// 全局轻提示（挂在 RootView 顶部）
struct ToastOverlay: View {
    @Environment(LedgerStore.self) private var store

    var body: some View {
        VStack {
            if let toast = store.toast {
                HStack(spacing: 8) {
                    Image(systemName: iconName(toast.style))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(tint(toast.style))
                    Text(toast.text)
                        .font(XMFont.rounded(14, weight: .semibold))
                        .foregroundStyle(XMColor.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .glassCard(radius: 24)
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
                .id(toast.id)
            }
            Spacer()
        }
        .animation(.snappy(duration: 0.3), value: store.toast?.id)
        .allowsHitTesting(false)
    }

    private func iconName(_ style: ToastMessage.Style) -> String {
        switch style {
        case .info: return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        }
    }

    private func tint(_ style: ToastMessage.Style) -> Color {
        switch style {
        case .info: return XMColor.blue
        case .success: return XMColor.green
        case .warning: return XMColor.orange
        }
    }
}

/// 账单行（首页最近账单 / 账单页 / 账户详情共用）
struct TxRow: View {
    @Environment(LedgerStore.self) private var store
    @AppStorage(PrivacyTools.maskKey) private var privacyMask: Bool = false
    let tx: Tx
    var showsDate: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            ZStack(alignment: .topTrailing) {
                if tx.type == .transfer {
                    CategoryIconBadge(icon: "🔁", colorHex: "#3EA5FF")
                } else {
                    let cat = store.category(tx.categoryId)
                    CategoryIconBadge(icon: cat?.icon ?? "✨", colorHex: cat?.colorHex ?? "#8E8E93")
                }
                if let deco = store.decoration(tx.id), !deco.sticker.isEmpty {
                    Text(deco.sticker)
                        .font(.system(size: 11))
                        .frame(width: 20, height: 20)
                        .background(Color.white, in: Circle())
                        .overlay(Circle().strokeBorder(XMColor.blue.opacity(0.18), lineWidth: 0.8))
                        .offset(x: 7, y: -6)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(XMFont.rounded(16, weight: .semibold))
                    .foregroundStyle(XMColor.textPrimary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 12.5))
                    .foregroundStyle(XMColor.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                Text(amountText)
                    .font(XMFont.amount(16, weight: .bold))
                    .foregroundStyle(amountColor)
                    .lineLimit(1)
                Text(showsDate ? DateKey.dayLabel(tx.date) : accountLabel)
                    .font(.system(size: 12))
                    .foregroundStyle(XMColor.textTertiary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title)，\(subtitle)，\(privacyMask ? "金额已隐藏" : amountText)")
    }

    private var title: String {
        switch tx.type {
        case .transfer: return "转账"
        case .expense, .income: return store.category(tx.categoryId)?.name ?? "未分类"
        }
    }

    private var subtitle: String {
        if tx.type == .transfer {
            let from = store.data.accountName(tx.accountId)
            let to = store.data.accountName(tx.toAccountId)
            return tx.note.isEmpty ? "\(from) → \(to)" : "\(from) → \(to) · \(tx.note)"
        }
        let acc = store.data.accountName(tx.accountId)
        let deco = store.decoration(tx.id)
        let mood = deco?.mood ?? ""
        let noteText = tx.note.isEmpty ? (mood.isEmpty ? "" : DecorationCatalog.moodName(mood) + "的一天") : tx.note
        let head = [mood, noteText].filter { !$0.isEmpty }.joined(separator: " ")
        return head.isEmpty ? acc : "\(head) · \(acc)"
    }

    private var accountLabel: String {
        tx.type == .transfer ? "转账" : store.data.accountName(tx.accountId)
    }

    private var amountText: String {
        if privacyMask {
            switch tx.type {
            case .expense: return "−¥••••"
            case .income: return "+¥••••"
            case .transfer: return "¥••••"
            }
        }
        switch tx.type {
        case .expense: return "−" + Money.symbol(tx.amount)
        case .income: return "+" + Money.symbol(tx.amount)
        case .transfer: return Money.symbol(tx.amount)
        }
    }

    private var amountColor: Color {
        switch tx.type {
        case .expense: return XMColor.textPrimary
        case .income: return XMColor.green
        case .transfer: return XMColor.blue
        }
    }
}