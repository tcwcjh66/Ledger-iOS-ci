import SwiftUI

// MARK: - 小鲸鱼养成：投喂 / 戳一戳 / 等级 / 配饰 / 连续打卡 / 每日任务

struct MascotView: View {
    @Environment(LedgerStore.self) private var store
    @Environment(FunStore.self) private var fun
    @State private var speech: String = "噗噜噗噜～今天记一笔了吗？"
    @State private var wiggle = false

    @State private var showShop = false
    @State private var showAR = false

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("小鲸鱼")
                    heroCard
                    Whale3DCard(level: fun.level, title: fun.titleInfo.title, accessory: fun.currentAccessory?.emoji ?? "")
                    levelCard
                    storyCard
                    accessoryCard
                    questCard
                    NavigationLink(value: AppRoute.achievements) {
                        HStack(spacing: 12) {
                            Text("🏅").font(.system(size: 26))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("成就徽章墙").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                Text("已解锁 \(fun.achievedIDs.count) / \(AchievementEngine.catalog.count) 枚 · 还有隐藏成就等你发现")
                                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24, interactive: true)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showShop) { NavigationStack { WhaleShopView() } }
        .sheet(isPresented: $showAR) {
            if let url = Bundle.main.url(forResource: "WhaleAR", withExtension: "usdz") {
                WhaleARView(url: url).ignoresSafeArea()
            } else {
                VStack(spacing: 12) {
                    Text("🐳").font(.system(size: 54))
                    Text("AR 小鲸鱼模型没有打包进来").font(XMFont.rounded(17, weight: .bold))
                    Text("请重新构建安装一次，就能把鲸鱼放到桌面上了。")
                        .font(.system(size: 13)).foregroundStyle(XMColor.textSecondary)
                }
                .padding(24)
            }
        }
        .onAppear {
            _ = fun.sync(store: store)
            speech = MascotEngine.pokeLines[abs(fun.mascot.pokeCount) % MascotEngine.pokeLines.count]
        }
    }

    private var heroCard: some View {
        let t = fun.titleInfo
        return VStack(spacing: 12) {
            // 对话气泡
            Text(speech)
                .font(XMFont.rounded(13.5, weight: .bold))
                .foregroundStyle(XMColor.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14).padding(.vertical, 9)
                .background(Color.white.opacity(0.82), in: Capsule())
                .overlay(Capsule().strokeBorder(.white, lineWidth: 1))
                .padding(.horizontal, 6)

            Button {
                wiggle.toggle()
                speech = fun.poke()
            } label: {
                ZStack(alignment: .bottomTrailing) {
                    MascotAvatar(emoji: t.emoji, size: 112, accessory: fun.currentAccessory?.emoji ?? "", gradientIndex: fun.level % 6)
                    Text("Lv.\(fun.level)")
                        .font(XMFont.rounded(12, weight: .heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(XMColor.blue, in: Capsule())
                        .overlay(Capsule().strokeBorder(.white, lineWidth: 1.5))
                        .offset(x: 6, y: 2)
                }
                .scaleEffect(wiggle ? 1.05 : 1.0)
                .animation(.spring(response: 0.3, dampingFraction: 0.55), value: wiggle)
            }
            .buttonStyle(.plain)

            Text("Lv.\(fun.level) · \(t.title)").font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(.white)
            HStack(spacing: 8) {
                pill(emoji: "🐟", text: "\(fun.mascot.fish) 小鱼干")
                pill(emoji: "🔥", text: "连续 \(fun.mascot.streakDays) 天")
                pill(emoji: "🍽️", text: "已投喂 \(fun.mascot.fedCount) 次")
            }
            HStack(spacing: 8) {
                Button {
                    fun.feed()
                } label: {
                    Label(fun.fedToday ? "今天已投喂" : (fun.mascot.fish >= MascotEngine.feedCost ? "喂小鱼干（-\(MascotEngine.feedCost)）" : "小鱼干不够啦"), systemImage: "fork.knife")
                        .font(XMFont.rounded(14, weight: .heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 11)
                        .background(.white.opacity(fun.canFeedToday ? 0.28 : 0.14), in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.55), lineWidth: 1))
                }
                .buttonStyle(.plain)
                Button {
                    speech = fun.poke()
                    Haptics.soft()
                } label: {
                    Label("戳一戳", systemImage: "hand.tap.fill")
                        .font(XMFont.rounded(14, weight: .heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 11)
                        .background(.white.opacity(0.20), in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(0.55), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            Button {
                Haptics.soft()
                showAR = true
            } label: {
                Label("AR 放到桌面", systemImage: "arkit")
                    .font(XMFont.rounded(14, weight: .heavy)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(.white.opacity(0.22), in: Capsule())
                    .overlay(Capsule().strokeBorder(.white.opacity(0.6), lineWidth: 1))
            }
            .buttonStyle(.plain)
            Text("每记一笔 +1 小鱼干 · 完成每日任务 / 解锁成就也有奖励 · 小鱼干首次投喂 3 条")
                .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                .multilineTextAlignment(.center)
        }
        .padding(18).frame(maxWidth: .infinity)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.24), radius: 18, y: 9)
    }

    private func pill(emoji: String, text: String) -> some View {
        Text("\(emoji) \(text)")
            .font(.system(size: 11.5, weight: .heavy, design: .rounded)).foregroundStyle(.white)
            .padding(.horizontal, 9).padding(.vertical, 6)
            .background(.white.opacity(0.20), in: Capsule())
            .lineLimit(1).minimumScaleFactor(0.7)
    }

    private var levelCard: some View {
        let lp = fun.levelProgress
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("成长进度").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "Lv.\(lp.level) → Lv.\(lp.level + 1)", emoji: "🌱", index: 1)
            }
            HStack(spacing: 14) {
                LiquidProgressRing(progress: lp.fraction, tint: XMColor.blue, size: 78, centerText: "\(Int(lp.fraction * 100))%")
                VStack(alignment: .leading, spacing: 5) {
                    Text("累计 \(fun.mascot.totalFish) 条小鱼干").font(XMFont.rounded(15.5, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                    Text("再攒 \(max(0, lp.needed - lp.current)) 条就能升级，解锁新配饰和称号～")
                        .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
                    Text("最长连续 \(fun.mascot.bestStreak) 天 · 连续记账 7/30/100 天有隐藏徽章")
                        .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var storyCard: some View {
        let chapters: [(String, String, Int)] = [
            ("第一章 · 初遇", "你在记账的海边捡到一只会发光的小鲸鱼，它说只要坚持记账，就能一起游向深海。", 0),
            ("第二章 · 深海学徒", "小鲸鱼学会了辨认你的每一笔开销，开始帮你收集散落的蓝光贝壳。", 3),
            ("第三章 · 珊瑚湾守护者", "珊瑚湾的账本灯塔重新亮起，小鲸鱼有了自己的第一枚守护徽章。", 6),
            ("第四章 · 星海领航员", "你已经能从容掌控每一笔钱，小鲸鱼载着你去看星海尽头的极光。", 10)
        ]
        let current = chapters.lastIndex(where: { fun.level >= $0.2 }) ?? 0
        let nextLevel = current + 1 < chapters.count ? chapters[current + 1].2 : nil
        let progress: Double = {
            guard let next = nextLevel, next > chapters[current].2 else { return 1 }
            return min(1, max(0, Double(fun.level - chapters[current].2) / Double(next - chapters[current].2)))
        }()
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("小鲸鱼养成剧情").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "第 \(current + 1) / \(chapters.count) 章", emoji: "📖", index: 2)
            }
            ForEach(Array(chapters.enumerated()), id: \.offset) { idx, ch in
                HStack(alignment: .top, spacing: 9) {
                    Text(fun.level >= ch.2 ? (idx == current ? "📖" : "✅") : "🔒")
                        .font(.system(size: 15))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ch.0)
                            .font(XMFont.rounded(13.5, weight: .bold))
                            .foregroundStyle(idx == current ? XMColor.blue : (fun.level >= ch.2 ? XMColor.textPrimary : XMColor.textTertiary))
                        if idx == current {
                            Text(ch.1)
                                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
                        } else if fun.level < ch.2 {
                            Text("Lv.\(ch.2) 解锁")
                                .font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 5).padding(.horizontal, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(idx == current ? Color.white.opacity(0.66) : Color.clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            ProgressView(value: progress).tint(XMColor.blue)
            Text(nextLevel == nil ? "剧情已完结，继续记账还能解锁隐藏成就～" : "升到 Lv.\(nextLevel ?? 0) 解锁下一章（当前 Lv.\(fun.level)）")
                .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var accessoryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("小鲸鱼的衣柜").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Button {
                    showShop = true
                } label: {
                    Text("🛍️ 鱼干商店")
                        .font(XMFont.rounded(12.5, weight: .bold)).foregroundStyle(XMColor.blue)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Color.white.opacity(0.62), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("打开鱼干商店")
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(WhaleShopEngine.allAccessories()) { acc in
                    let unlocked = fun.isUnlocked(acc)
                    let wearing = fun.mascot.accessoryId == acc.id
                    let shopItem = WhaleShopEngine.item(acc.id)
                    Button {
                        if unlocked { fun.selectAccessory(wearing ? "" : acc.id) }
                        else if let shopItem { showShop = true; store.showToast("商店里用 \(shopItem.price) 小鱼干购买「\(acc.name)」", style: .info) }
                        else { store.showToast("升到 Lv.\(acc.requiredLevel) 解锁「\(acc.name)」", style: .info); Haptics.warning() }
                    } label: {
                        VStack(spacing: 4) {
                            Text(unlocked ? acc.emoji : "🔒").font(.system(size: 23)).opacity(unlocked ? 1 : 0.55)
                            Text(acc.name).font(.system(size: 11.5, weight: .bold)).foregroundStyle(unlocked ? XMColor.textPrimary : XMColor.textTertiary).lineLimit(1)
                            Text(unlocked ? (wearing ? "佩戴中 ✓" : "点击佩戴") : (shopItem != nil ? "🐟 \(shopItem?.price ?? 0) 购买" : "Lv.\(acc.requiredLevel) 解锁"))
                                .font(.system(size: 10, weight: .bold)).foregroundStyle(wearing ? XMColor.blue : XMColor.textTertiary)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 9)
                        .background(wearing ? AnyShapeStyle(XMColor.funGradients[1].opacity(0.55)) : AnyShapeStyle(Color.white.opacity(unlocked ? 0.68 : 0.4)), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(wearing ? XMColor.blue.opacity(0.35) : Color.white.opacity(0.8), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var questCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("今日小任务").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "每天 0 点刷新", emoji: "⏰", index: 4)
            }
            ForEach(Array(DailyQuestEngine.daily.enumerated()), id: \.offset) { pair in
                let idx = pair.offset
                let q = pair.element
                let prog = fun.questProgress(q, store: store)
                let done = prog >= q.target
                let claimed = fun.isQuestClaimed(q)
                HStack(spacing: 11) {
                    Text(q.emoji).font(.system(size: 21))
                        .frame(width: 40, height: 40)
                        .background(XMColor.funGradients[idx % XMColor.funGradients.count].opacity(0.5), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(q.title).font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        Text(q.detail).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    if claimed {
                        Text("已领取 ✓").font(.system(size: 12, weight: .heavy)).foregroundStyle(XMColor.green)
                    } else if done {
                        CandyButton(title: "领 +\(q.rewardFish)", emoji: "🐟", index: idx) {
                            fun.claimQuest(q, store: store)
                        }
                    } else {
                        Text("\(prog)/\(q.target) · 🐟+\(q.rewardFish)").font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                    }
                }
                .padding(.vertical, 3)
                if idx < DailyQuestEngine.daily.count - 1 { Divider().overlay(XMColor.separator) }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }
}
