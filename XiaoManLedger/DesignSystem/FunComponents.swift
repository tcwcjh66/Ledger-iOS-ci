import SwiftUI

// MARK: - v3.2 趣味组件：撒糖粒子 / 庆祝弹层 / 滚动数字 / 液体环形进度 / 小鲸鱼头像 / 每日冷知识 / 节日横幅

struct MascotAvatar: View {
    var emoji: String = "🐳"
    var size: CGFloat = 52
    var accessory: String = ""
    var gradientIndex: Int = 0

    var body: some View {
        ZStack(alignment: .topTrailing) {
            MascotOrb(emoji: emoji, size: size, gradientIndex: gradientIndex)
            if !accessory.isEmpty {
                Text(accessory)
                    .font(.system(size: size * 0.34))
                    .offset(x: size * 0.10, y: -size * 0.12)
            }
        }
        .frame(width: size, height: size, alignment: .center)
    }
}

/// 记账 / 升级成功撒糖果粒子（Canvas + TimelineView，不引第三方库）
struct ConfettiBurstView: View {
    var trigger: Int = 0
    @State private var startDate: Date = Date()

    private let colors: [Color] = [XMColor.sky, XMColor.mint, XMColor.peach, XMColor.lemon, XMColor.lilac, XMColor.pink]

    var body: some View {
        TimelineView(.animation) { timeline in
            let elapsed = timeline.date.timeIntervalSince(startDate)
            Canvas { context, size in
                guard elapsed >= 0, elapsed < 1.7 else { return }
                let t = elapsed / 1.7
                let origin = CGPoint(x: size.width / 2, y: size.height * 0.42)
                for i in 0..<26 {
                    let seed = Double(i)
                    let angle = -Double.pi / 2 + sin(seed * 2.3) * 1.15 + (seed - 13) * 0.055
                    let speed = 130 + (seed * 37).truncatingRemainder(dividingBy: 130)
                    let dx = cos(angle) * speed * t
                    let dy = sin(angle) * speed * t + 210 * t * t
                    let x = origin.x + dx
                    let y = origin.y + dy
                    guard y < size.height + 20, y > -20 else { continue }
                    let opacity = max(0, 1 - t * 1.15)
                    let rect = CGRect(x: x - 4, y: y - 7, width: 8, height: 14)
                    var ctx = context
                    ctx.translateBy(x: x, y: y)
                    ctx.rotate(by: .radians(elapsed * (3 + seed.truncatingRemainder(dividingBy: 4)) + seed))
                    ctx.opacity = opacity
                    ctx.fill(Path(roundedRect: CGRect(x: -4, y: -7, width: 8, height: 13), cornerRadius: 2.5), with: .color(colors[i % colors.count]))
                    _ = rect
                }
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _, _ in startDate = Date() }
        .onAppear { startDate = Date() }
    }
}

/// 全局庆祝弹层：一句话 + emoji + 撒糖 + 气泡弹出
struct CelebrationOverlay: View {
    let celebration: FunCelebration
    var onClear: (UUID) -> Void
    @State private var appear = false

    var body: some View {
        ZStack {
            ConfettiBurstView(trigger: 1)
                .ignoresSafeArea()
            VStack(spacing: 6) {
                Text(celebration.emoji).font(.system(size: 40))
                Text(celebration.message)
                    .font(XMFont.rounded(15.5, weight: .heavy))
                    .foregroundStyle(XMColor.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(2)
            }
            .padding(.horizontal, 22).padding(.vertical, 18)
            .frame(maxWidth: 300)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.85), lineWidth: 1.2))
            .shadow(color: XMColor.blue.opacity(0.25), radius: 24, y: 10)
            .scaleEffect(appear ? 1 : 0.7)
            .opacity(appear ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.68)) { appear = true }
            let id = celebration.id
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                withAnimation(.easeOut(duration: 0.25)) { appear = false }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { onClear(id) }
            }
        }
    }
}

/// 数字滚动：金额变化时数字上下滚动
struct RollingNumberText: View {
    let value: Double
    var prefix: String = "¥"
    var font: Font = XMFont.amount(28, weight: .heavy)
    var color: Color = XMColor.textPrimary

    var body: some View {
        Text(prefix + Money.plain(value))
            .font(font)
            .foregroundStyle(color)
            .monospacedDigit()
            .contentTransition(.numericText(value: value))
            .animation(.snappy(duration: 0.45), value: value)
    }
}

/// 液体波动进度环：预算使用率像水一样在环里晃动
struct LiquidProgressRing: View {
    var progress: Double
    var tint: Color = XMColor.blue
    var size: CGFloat = 84
    var lineWidth: CGFloat = 9
    var centerText: String? = nil

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
            let phase = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 6) / 6 * Double.pi * 2
            ZStack {
                Canvas { context, canvasSize in
                    let rect = CGRect(origin: .zero, size: canvasSize).insetBy(dx: lineWidth / 2, dy: lineWidth / 2)
                    let ring = Path(ellipseIn: rect)
                    context.stroke(ring, with: .color(tint.opacity(0.16)), lineWidth: lineWidth)
                    let p = min(1, max(0, progress))
                    var arc = Path()
                    arc.addArc(center: CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2), radius: rect.width / 2,
                               startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * p), clockwise: false)
                    context.stroke(arc, with: .color(tint), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))

                    // 环内液体波浪
                    let inner = rect.insetBy(dx: lineWidth + 4, dy: lineWidth + 4)
                    guard inner.width > 4 else { return }
                    var clip = context
                    clip.clip(to: Path(ellipseIn: inner))
                    let level = inner.maxY - inner.height * p
                    var wave = Path()
                    wave.move(to: CGPoint(x: inner.minX, y: inner.maxY))
                    wave.addLine(to: CGPoint(x: inner.minX, y: level))
                    var x = inner.minX
                    while x <= inner.maxX {
                        let rel = (x - inner.minX) / inner.width
                        let y = level + sin(rel * Double.pi * 2 + phase) * 2.8 + sin(rel * Double.pi * 4 - phase * 1.3) * 1.2
                        wave.addLine(to: CGPoint(x: x, y: y))
                        x += 2
                    }
                    wave.addLine(to: CGPoint(x: inner.maxX, y: inner.maxY))
                    wave.closeSubpath()
                    clip.fill(wave, with: .color(tint.opacity(0.22)))
                }
                if let centerText {
                    Text(centerText).font(XMFont.rounded(15, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 每日省钱冷知识卡片
struct DailyFactCard: View {
    var dayKey: String = DateKey.todayKey()
    var compact: Bool = false

    var body: some View {
        let fact = FunContent.dailyFact(dayKey: dayKey)
        return HStack(alignment: .top, spacing: 11) {
            MascotOrb(emoji: fact.emoji, size: compact ? 36 : 40, gradientIndex: 3)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("每日省钱冷知识").font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    if FunContent.seasonalEvent() != nil { FunPill(text: "节日彩蛋", emoji: "🎊", index: 5) }
                }
                Text(fact.text)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24, tint: XMColor.lemon.opacity(0.10))
    }
}

/// 节日彩蛋横幅（仅在节日当天出现）
struct SeasonalBanner: View {
    let event: SeasonEvent

    var body: some View {
        HStack(spacing: 11) {
            Text(event.emoji).font(.system(size: 28))
            VStack(alignment: .leading, spacing: 2) {
                Text(event.name).font(XMFont.rounded(16, weight: .heavy)).foregroundStyle(.white)
                Text(event.tagline).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.94))
            }
            Spacer(minLength: 0)
            Image(systemName: "sparkles").foregroundStyle(.white.opacity(0.9))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.funGradients[abs(event.gradientIndex) % XMColor.funGradients.count], in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.65), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.18), radius: 12, y: 6)
    }
}

/// 账单贴纸小方块（列表 / 预览通用）
struct StickerBadge: View {
    let sticker: String
    var size: CGFloat = 30

    var body: some View {
        Text(sticker)
            .font(.system(size: size * 0.58))
            .frame(width: size, height: size)
            .background(Color.white.opacity(0.78), in: RoundedRectangle(cornerRadius: size * 0.34, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: size * 0.34, style: .continuous).strokeBorder(.white, lineWidth: 0.8))
            .shadow(color: XMColor.blue.opacity(0.12), radius: 4, y: 2)
    }
}
