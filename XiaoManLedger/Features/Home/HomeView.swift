import SwiftUI

struct HomeView: View {
    @Environment(LedgerStore.self) private var store
    @Environment(UIRouter.self) private var router
    @Environment(FunStore.self) private var fun
    @Environment(\.colorScheme) private var scheme
    @AppStorage(PrivacyTools.maskKey) private var privacyMask: Bool = false
    @AppStorage("xm.appearance") private var appearanceRaw: String = XMAppearance.system.rawValue
    @AppStorage("xm.homeCompact") private var compactHome: Bool = false

    private var currentYM: String { DateKey.currentYM() }

    /// 每天换一句俏皮问候，让首页不那么单调
    private var playfulGreeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let day = Calendar.current.component(.day, from: Date())
        let morning = ["元气满满 ☀️", "早安小财迷 🌤️", "今天也要开心记账 🍞"]
        let noon = ["记得好好吃饭 🍜", "午间小憩一下 ☕️", "奶茶可以，记账别忘了 🧋"]
        let evening = ["今天辛苦啦 🌙", "数数小钱钱 ✨", "睡前记一笔，好梦 🌟"]
        let pool = hour < 11 ? morning : (hour < 18 ? noon : evening)
        return pool[day % pool.count]
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    header
                    if let event = FunContent.seasonalEvent() { SeasonalBanner(event: event) }
                    if store.settings.isSample { sampleBanner }
                    heroCard
                    quickActions
                    whaleStrip
                    if !compactHome {
                        insightCard
                        DailyFactCard()
                        goalStrip
                    }
                    netWorthStrip
                    recentSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                _ = fun.sync(store: store)
                Haptics.soft()
                store.showToast("小鲸鱼喷水啦 💦 已同步最新账本", style: .info)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task { _ = fun.sync(store: store) }
        .animation(.spring(response: 0.42, dampingFraction: 0.86), value: compactHome)
    }

    // MARK: 头部

    private var header: some View {
        let today = DateKey.todayKey()
        return HStack(spacing: 12) {
            Button {
                store.showToast(fun.poke(), style: .info)
            } label: {
                MascotAvatar(emoji: fun.titleInfo.emoji, size: 48, accessory: fun.currentAccessory?.emoji ?? "", gradientIndex: fun.level % 6)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("Ledger")
                        .font(XMFont.rounded(24, weight: .heavy))
                        .foregroundStyle(XMColor.textPrimary)
                    FunPill(text: "Lv.\(fun.level) 🔥\(fun.mascot.streakDays)天", emoji: "✨", index: 3)
                }
                Text("\(DateKey.dayLabel(today)) · \(DateKey.weekdayShort(today)) · \(playfulGreeting)")
                    .font(.system(size: 13))
                    .foregroundStyle(XMColor.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 4)
            GlassIconButton(systemImage: compactHome ? "rectangle.expand.vertical" : "rectangle.compress.vertical", tint: XMColor.blue) {
                Haptics.soft()
                withAnimation(.spring(response: 0.42, dampingFraction: 0.85)) { compactHome.toggle() }
            }
            .accessibilityLabel(compactHome ? "展开首页卡片" : "收起首页卡片")
            GlassIconButton(systemImage: scheme == .dark ? "sun.max.fill" : "moon.fill", tint: XMColor.blue) {
                appearanceRaw = scheme == .dark ? XMAppearance.light.rawValue : XMAppearance.dark.rawValue
            }
        }
        .padding(.top, 4)
    }

    private var sampleBanner: some View {
        Button {
            Haptics.success()
            store.clearSample()
        } label: {
            HStack(spacing: 8) {
                Text("🧪")
                Text("示例数据 · 点这里清空")
                    .font(XMFont.rounded(13, weight: .semibold))
                    .foregroundStyle(XMColor.textPrimary)
                Spacer(minLength: 6)
                Text("清空示例")
                    .font(XMFont.rounded(13, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(XMColor.blue))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassCard(radius: 24)
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("清空示例数据")
    }

    // MARK: 本月 hero

    private var heroCard: some View {
        let st = store.monthStats(currentYM)
        let budget = store.settings.totalBudget
        let remaining = budget - st.expense
        let pct = budget > 0 ? st.expense / budget : 0
        let daysLeft = DateKey.daysLeft(in: currentYM)
        let footer: String = {
            if privacyMask { return budget > 0 ? "预算已开启隐私遮罩 · 明细金额已隐藏" : "还没有设置月度预算，点右上角设一个" }
            if budget <= 0 { return "还没有设置月度预算，点右上角设一个" }
            if remaining >= 0 {
                if daysLeft > 0 { return "预算还剩 \(Money.symbol(remaining)) · 今天起日均可用 \(Money.symbol(remaining / Double(daysLeft)))" }
                return "预算还剩 \(Money.symbol(remaining))"
            }
            return "本月已超预算 \(Money.symbol(-remaining))，后面几天稍微收着点"
        }()

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("\(DateKey.month(of: currentYM))月支出 · 本月概览")
                    .font(XMFont.rounded(14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
                NavigationLink(value: AppRoute.budget) {
                    HStack(spacing: 3) {
                        Text(budget > 0 ? "预算 \(Int(min(999, pct * 100)))%" : "设预算")
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold))
                    }
                    .font(XMFont.rounded(13, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(.white.opacity(0.18)))
                    .overlay(Capsule().strokeBorder(.white.opacity(0.38), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
            }

            Group {
                if privacyMask {
                    Text(PrivacyTools.maskedSymbol(st.expense))
                        .font(XMFont.amount(44, weight: .heavy)).foregroundStyle(.white)
                } else {
                    RollingNumberText(value: st.expense, font: XMFont.amount(44, weight: .heavy), color: .white)
                }
            }
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            .padding(.top, 12)
            .contentTransition(.numericText())
            .accessibilityLabel(privacyMask ? "本月支出已隐藏" : "本月支出 \(Money.symbol(st.expense))")
            .accessibilityIdentifier("home.monthExpense")

            HStack(spacing: 12) {
                Text("收入 \(privacyMask ? "¥••••" : Money.symbol(st.income))")
                Rectangle().fill(.white.opacity(0.35)).frame(width: 1, height: 12)
                Text("结余 \(privacyMask ? "¥••••" : Money.symbol(st.balance))")
            }
            .font(XMFont.rounded(14, weight: .semibold))
            .foregroundStyle(.white.opacity(0.95))
            .padding(.top, 8)

            if budget > 0 {
                ProgressBar(progress: pct, tint: pct > 1 ? Color(hex: 0xFFD86B) : Color.white, height: 8)
                    .padding(.top, 18)
            }
            Text(footer)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.9))
                .padding(.top, 10)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heroBlue()
    }

    // MARK: 快捷入口

    private var quickActions: some View {
        HStack(spacing: 12) {
            Button { router.presentAdd() } label: {
                HStack(spacing: 12) {
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(.white.opacity(0.20)))
                        .overlay(Circle().strokeBorder(.white.opacity(0.42), lineWidth: 0.8))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("记一笔")
                            .font(XMFont.rounded(18, weight: .bold))
                            .foregroundStyle(.white)
                        Text("3 秒记下今天的花销")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.86))
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .frame(maxWidth: .infinity)
                .heroBlue(radius: 26)
            }
            .buttonStyle(PressableGlassStyle())

            Button { router.presentQuick() } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text("✨").font(.system(size: 20))
                    Text("说一句话记账")
                        .font(XMFont.rounded(16, weight: .bold))
                        .foregroundStyle(XMColor.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Text("“午饭 25 微信”")
                        .font(.system(size: 11.5))
                        .foregroundStyle(XMColor.textSecondary)
                        .lineLimit(1)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(radius: 26, interactive: true)
            }
            .buttonStyle(PressableGlassStyle())
        }
        .frame(height: 108)
    }

    // MARK: 小鲸鱼趣味条

    private var whaleStrip: some View {
        NavigationLink(value: AppRoute.mascot) {
            HStack(spacing: 12) {
                MascotAvatar(emoji: fun.titleInfo.emoji, size: 50, accessory: fun.currentAccessory?.emoji ?? "", gradientIndex: (fun.level + 1) % 6)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("Lv.\(fun.level) \(fun.titleInfo.title)")
                            .font(XMFont.rounded(15, weight: .heavy)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        if fun.canFeedToday { FunPill(text: "可喂食", emoji: "🍽️", index: 2) }
                    }
                    Text("🐟 \(fun.mascot.fish) 小鱼干 · 已投喂 \(fun.mascot.fedCount) 次 · 连续记账 \(fun.mascot.streakDays) 天")
                        .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary).lineLimit(1).minimumScaleFactor(0.75)
                }
                Spacer(minLength: 2)
                VStack(spacing: 1) {
                    Text("戳一戳").font(.system(size: 10, weight: .heavy)).foregroundStyle(XMColor.blue)
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 24, tint: XMColor.mint.opacity(0.10), interactive: true)
        }
        .buttonStyle(PressableGlassStyle(radius: 24))
    }

    private var insightCard: some View {
        let insight = store.homeInsight(currentYM)
        return HStack(alignment: .top, spacing: 12) {
            Text(insight.icon)
                .font(.system(size: 20))
                .frame(width: 38, height: 38)
                .background(XMColor.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text("Ledger 洞察")
                    .font(XMFont.rounded(13, weight: .bold))
                    .foregroundStyle(XMColor.blue)
                Text(insight.text)
                    .font(.system(size: 14.5))
                    .foregroundStyle(XMColor.textSecondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(15)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 26)
    }

    private var goalStrip: some View {
        let summary = store.goalsSummary()
        return NavigationLink(value: AppRoute.goals) {
            HStack(spacing: 10) {
                Text("🐷").font(.system(size: 18))
                Text("存钱目标")
                    .font(XMFont.rounded(14, weight: .semibold))
                    .foregroundStyle(XMColor.textSecondary)
                Text(Money.symbol(summary.saved))
                    .font(XMFont.amount(19, weight: .bold))
                    .foregroundStyle(XMColor.textPrimary)
                Spacer(minLength: 6)
                Text(summary.count == 0 ? "新建目标" : "已达成 \(summary.doneCount)/\(summary.count) · 去存钱")
                    .font(XMFont.rounded(13, weight: .semibold))
                    .foregroundStyle(XMColor.blue)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(XMColor.textTertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 15)
            .glassCard(radius: 24)
        }
        .buttonStyle(PressableGlassStyle())
    }

    private var netWorthStrip: some View {
        let nw = store.netWorth()
        return NavigationLink(value: AppRoute.assets) {
            HStack(spacing: 10) {
                Text("净资产")
                    .font(XMFont.rounded(14, weight: .semibold))
                    .foregroundStyle(XMColor.textSecondary)
                Text(Money.symbol(nw.net))
                    .font(XMFont.amount(19, weight: .bold))
                    .foregroundStyle(XMColor.textPrimary)
                Spacer(minLength: 6)
                Text("\(store.accounts.count) 个账户")
                    .font(XMFont.rounded(13, weight: .semibold))
                    .foregroundStyle(XMColor.textSecondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(XMColor.textTertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 15)
            .glassCard(radius: 24)
        }
        .buttonStyle(PressableGlassStyle())
    }

    private var recentSection: some View {
        let recent = Array(store.sortedTransactions.prefix(5))
        return VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "最近账单", trailingText: recent.isEmpty ? nil : "共 \(store.data.transactions.count) 笔")
            if recent.isEmpty {
                EmptyStateView(icon: "🧾", title: "还没有账单", message: "点下方「记一笔」，或试试说一句话记账", actionTitle: "记一笔") {
                    router.presentAdd()
                }
            } else {
                GlassCard(radius: 26, padding: 14) {
                    VStack(spacing: 0) {
                        ForEach(Array(recent.enumerated()), id: \.element.id) { index, tx in
                            Button {
                                router.presentEdit(tx, accounts: store.accounts)
                            } label: {
                                TxRow(tx: tx)
                            }
                            .buttonStyle(.plain)
                            .disabled(tx.goalId != nil)
                            if index < recent.count - 1 {
                                Divider().overlay(XMColor.separator)
                            }
                        }
                    }
                }
            }
        }
        .padding(.top, 8)
    }
}