import SwiftUI

// MARK: - 成就徽章墙：22 枚徽章（含 3 枚隐藏）+ 进度条 + 小鱼干奖励

struct AchievementsView: View {
    @Environment(LedgerStore.self) private var store
    @Environment(FunStore.self) private var fun
    @State private var selected: Badge?

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    private var input: AchievementInput { fun.makeInput(store: store) }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("成就徽章")
                    summaryCard
                    badgeGrid
                    eggTipCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { _ = fun.sync(store: store) }
        .sheet(item: $selected) { badge in
            BadgeDetailSheet(badge: badge, unlocked: fun.isAchieved(badge.id), progress: AchievementEngine.progress(id: badge.id, input: input))
        }
    }

    private var summaryCard: some View {
        let total = AchievementEngine.catalog.count
        let unlocked = fun.achievedIDs.count
        let frac = total > 0 ? Double(unlocked) / Double(total) : 0
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                MascotAvatar(emoji: "🏅", size: 52, accessory: "", gradientIndex: 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("已解锁 \(unlocked) / \(total) 枚徽章").font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(.white)
                    Text(unlocked == total ? "全部收集完成，你就是传说中的记账大师！" : "每一枚徽章都会奖励小鱼干，去喂小鲸鱼吧 🐟")
                        .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.94))
                }
                Spacer(minLength: 0)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.28))
                    Capsule().fill(.white).frame(width: max(10, geo.size.width * CGFloat(frac)))
                }
            }.frame(height: 10)
            HStack(spacing: 8) {
                Text("🐟 \(fun.mascot.fish) 小鱼干").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                    .padding(.horizontal, 9).padding(.vertical, 5).background(.white.opacity(0.20), in: Capsule())
                Text("🔥 最长连续 \(fun.mascot.bestStreak) 天").font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                    .padding(.horizontal, 9).padding(.vertical, 5).background(.white.opacity(0.20), in: Capsule())
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    private var badgeGrid: some View {
        let cur = input
        return LazyVGrid(columns: columns, spacing: 12) {
            ForEach(Array(AchievementEngine.catalog.enumerated()), id: \.offset) { pair in
                let idx = pair.offset
                let b = pair.element
                let unlocked = fun.isAchieved(b.id)
                let prog = AchievementEngine.progress(id: b.id, input: cur)
                Button {
                    Haptics.tap()
                    selected = b
                } label: {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Text(unlocked ? b.emoji : (b.hidden ? "❔" : "🔒"))
                                .font(.system(size: 30))
                                .frame(width: 52, height: 52)
                                .background(unlocked ? AnyShapeStyle(XMColor.funGradients[idx % XMColor.funGradients.count]) : AnyShapeStyle(Color.white.opacity(0.5)), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(.white.opacity(0.75), lineWidth: 1))
                                .saturation(unlocked ? 1 : 0.15)
                            Spacer(minLength: 0)
                            if unlocked {
                                Text("+\(b.rewardFish) 🐟").font(.system(size: 10.5, weight: .heavy, design: .rounded)).foregroundStyle(XMColor.green)
                                    .padding(.horizontal, 7).padding(.vertical, 3).background(XMColor.green.opacity(0.14), in: Capsule())
                            } else {
                                Image(systemName: "lock.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                            }
                        }
                        Text(b.hidden && !unlocked ? "隐藏成就" : b.title)
                            .font(XMFont.rounded(15, weight: .heavy)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        Text(unlocked ? b.detail : b.hint)
                            .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                        if !unlocked && !b.hidden {
                            TrackBar(progress: prog.target > 0 ? Double(min(prog.current, prog.target)) / Double(prog.target) : 0,
                                     tint: XMColor.funColors[idx % XMColor.funColors.count], height: 5)
                            Text("\(min(prog.current, prog.target)) / \(prog.target)").font(.system(size: 10.5, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                        }
                    }
                    .padding(13).frame(maxWidth: .infinity, minHeight: 162, alignment: .topLeading)
                    .glassCard(radius: 24, tint: unlocked ? XMColor.funColors[idx % XMColor.funColors.count].opacity(0.10) : nil, interactive: true)
                    .opacity(unlocked ? 1 : 0.86)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var eggTipCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("🥚").font(.system(size: 20))
            Text("还有 3 枚隐藏成就藏在细节里：试试记一笔 0.01 元的账单、在备注里写下「暴富」，或者连续记账 100 天。")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }
}

struct BadgeDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let badge: Badge
    let unlocked: Bool
    let progress: (current: Int, target: Int)

    var body: some View {
        ZStack {
            AuroraBackground()
            VStack(spacing: 14) {
                Spacer(minLength: 8)
                Text(unlocked ? badge.emoji : (badge.hidden ? "❔" : "🔒")).font(.system(size: 78))
                    .frame(width: 130, height: 130)
                    .background(unlocked ? AnyShapeStyle(XMColor.heroGradient) : AnyShapeStyle(Color.white.opacity(0.55)), in: RoundedRectangle(cornerRadius: 40, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 40, style: .continuous).strokeBorder(.white.opacity(0.8), lineWidth: 1.5))
                Text(badge.hidden && !unlocked ? "隐藏成就" : badge.title).font(XMFont.rounded(24, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                Text(unlocked ? badge.detail : badge.hint).font(.system(size: 14.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).multilineTextAlignment(.center)
                if !unlocked && !badge.hidden {
                    VStack(spacing: 6) {
                        TrackBar(progress: progress.target > 0 ? Double(min(progress.current, progress.target)) / Double(progress.target) : 0, tint: XMColor.blue, height: 8)
                        Text("进度 \(min(progress.current, progress.target)) / \(progress.target)").font(.system(size: 12.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                    }.padding(.horizontal, 30).padding(.top, 4)
                } else if unlocked {
                    FunPill(text: "已解锁 · 奖励 +\(badge.rewardFish) 小鱼干", emoji: "🎉", index: 1)
                }
                Spacer()
                GlassPrimaryButton("好的", systemImage: "checkmark") { dismiss() }.padding(.horizontal, 24).padding(.bottom, 24)
            }
            .padding(.horizontal, 20)
        }
        .presentationDetents([.medium])
    }
}
