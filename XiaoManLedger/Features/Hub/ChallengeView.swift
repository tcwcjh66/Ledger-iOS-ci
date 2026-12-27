import SwiftUI

// MARK: - v3.3 存钱挑战游戏化：365 天存钱 / 52 周挑战 / 盲盒存钱 / 愿望清单

struct ChallengeView: View {
    @Environment(LedgerStore.self) private var store
    @State private var kind: ChallengeKind = .daily365
    @State private var amountText: String = ""
    @State private var confetti = 0
    @State private var showAddWish = false
    @State private var savingWish: WishItem?

    private var today: String { DateKey.todayKey() }
    private var state: SavingsChallengeState { store.challenges }
    private var suggested: Double { SavingsChallengeEngine.suggestedAmount(kind: kind, dayKey: today) }
    private var stamped: Bool { SavingsChallengeEngine.hasStamp(state, kind: kind, dayKey: today) }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("存钱挑战")
                    heroCard
                    GlassSegmented(options: ChallengeKind.allCases.map { ($0, "\($0.emoji) \($0.title)") }, selection: $kind)
                    stampCard
                    mapCard
                    wishSection
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
            ConfettiBurstView(trigger: confetti).ignoresSafeArea()
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { if amountText.isEmpty { amountText = TxDraft.text(from: suggested) } }
        .onChange(of: kind) { _, _ in
            amountText = TxDraft.text(from: suggested)
            Haptics.tap()
        }
        .sheet(isPresented: $showAddWish) { AddWishSheet().environment(store) }
        .sheet(item: $savingWish) { wish in
            WishSaveSheet(wish: wish) { updated in
                confetti += 1
                Haptics.success()
                FunStore.shared.celebrate(message: updated.isDone ? "愿望达成！\(wish.emoji) \(wish.name)" : "又给心愿存了一笔 ✨", emoji: updated.isDone ? "🎉" : "🐷")
            }
            .environment(store)
        }
    }

    private var heroCard: some View {
        let all = ChallengeKind.allCases.flatMap { SavingsChallengeEngine.stamps(state, kind: $0) }
        let total = SavingsChallengeEngine.totalSaved(state)
        let streak = SavingsChallengeEngine.currentStreak(state, today: today)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🏦", size: 46, gradientIndex: 2)
                VStack(alignment: .leading, spacing: 1) {
                    Text("我的挑战存款").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                    RollingNumberText(value: total, prefix: "¥", font: XMFont.amount(32, weight: .heavy), color: .white)
                    Text("已盖章 \(all.count) 次 · 连续 \(streak) 天").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                pill("365 天", "\(SavingsChallengeEngine.stamps(state, kind: .daily365).count)/365", "📅")
                pill("52 周", "\(SavingsChallengeEngine.stamps(state, kind: .weekly52).count)/52", "🗓️")
                pill("盲盒", "\(SavingsChallengeEngine.stamps(state, kind: .blindBox).count) 次", "🎁")
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    private func pill(_ title: String, _ value: String, _ emoji: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(emoji) \(title)").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.88))
            Text(value).font(XMFont.amount(14, weight: .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 8).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var stampCard: some View {
        let idx = SavingsChallengeEngine.periodIndex(kind: kind, dayKey: today)
        let maxN = kind == .blindBox ? 0 : SavingsChallengeEngine.totalPeriods(kind)
        let savedThis = SavingsChallengeEngine.totalSaved(state, kind: kind)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text(kind.emoji).font(.system(size: 28))
                    .frame(width: 48, height: 48)
                    .background(XMColor.funGradients[kindIndex % XMColor.funGradients.count].opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.title).font(XMFont.rounded(18, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                    Text(kind.subtitle).font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                if maxN > 0 {
                    FunPill(text: "第 \(min(idx, maxN)) / \(maxN) \(kind.unit)", emoji: "📍", index: 0)
                } else {
                    FunPill(text: "今日盲盒 ¥\(String(format: "%.1f", suggested))", emoji: "🎲", index: 4)
                }
                FunPill(text: "本挑战已存 \(Money.symbol(savedThis))", emoji: "💰", index: 2)
            }
            HStack(spacing: 10) {
                HubField(placeholder: "今天要存的金额", text: $amountText, keyboard: .decimalPad)
                Button {
                    if kind == .blindBox && amountText.isEmpty { amountText = TxDraft.text(from: suggested) }
                } label: {
                    VStack(spacing: 1) {
                        Text("换一个").font(.system(size: 11, weight: .heavy)).foregroundStyle(XMColor.blue)
                        Text("金额").font(.system(size: 11, weight: .heavy)).foregroundStyle(XMColor.blue)
                    }
                    .frame(width: 58, height: 44)
                    .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }.buttonStyle(.plain)
            }
            if stamped {
                HStack(spacing: 8) {
                    Text("✅ 今天已经盖章啦，明天再来～").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.green)
                    Spacer()
                    Text("+\(Money.symbol(SavingsChallengeEngine.stamps(state, kind: kind).first(where: { $0.dayKey == today })?.amount ?? 0))")
                        .font(XMFont.amount(14, weight: .heavy)).foregroundStyle(XMColor.green)
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(XMColor.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                GlassPrimaryButton("今天存入 \(Money.symbol(Double(amountText) ?? suggested)) 并盖章", systemImage: "checkmark.seal.fill") {
                    let amt = Money.round2(Double(amountText) ?? 0)
                    guard amt > 0 else { store.showToast("请输入大于 0 的金额", style: .warning); return }
                    if store.addChallengeStamp(kind: kind, amount: amt, note: kind.title) {
                        confetti += 1
                        Haptics.success()
                        store.showToast("盖章成功！今天也离目标更近一步 🎯", style: .success)
                        FunStore.shared.celebrate(message: "存钱盖章 +1 · 已存 \(Money.symbol(amt))", emoji: "🎯")
                    }
                }
            }
            Text("这是你的存钱打卡记录，不会自动扣款；实际存钱时记得把钱转进存钱罐或单独账户哦。")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var kindIndex: Int {
        switch kind {
        case .daily365: return 0
        case .weekly52: return 1
        case .blindBox: return 4
        }
    }

    private var mapCard: some View {
        let stampedKeys = Set(SavingsChallengeEngine.stamps(state, kind: kind).map { $0.dayKey })
        let current = SavingsChallengeEngine.periodIndex(kind: kind, dayKey: today)
        let total = SavingsChallengeEngine.totalPeriods(kind)
        let cols = Array(repeating: GridItem(.flexible(), spacing: 4), count: 15)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("进度地图").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text(kind == .weekly52 ? "52 周 · 每周一个格子" : "365 天 · 每天一个格子").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
            LazyVGrid(columns: cols, spacing: 4) {
                ForEach(1...total, id: \.self) { n in
                    let filled: Bool = {
                        if kind == .daily365 {
                            return stampedKeys.contains(where: { SavingsChallengeEngine.dayOfYear(for: $0) == n })
                        } else if kind == .weekly52 {
                            return stampedKeys.contains(where: { SavingsChallengeEngine.weekNumber(for: $0) == n })
                        }
                        return false
                    }()
                    let isToday = kind != .blindBox && n == current
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(filled ? AnyShapeStyle(XMColor.funGradients[n % XMColor.funGradients.count]) : AnyShapeStyle(n < current ? XMColor.blue.opacity(0.12) : Color.white.opacity(0.55)))
                        .frame(height: kind == .weekly52 ? 18 : 12)
                        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(isToday ? XMColor.blue : Color.clear, lineWidth: 1.5))
                        .accessibilityLabel(filled ? "第 \(n) \(kind.unit) 已盖章" : "第 \(n) \(kind.unit) 未盖章")
                }
            }
            if kind == .blindBox {
                Text("盲盒存钱没有固定格子：每天拆一个 ¥5–¥88 的随机金额，盖一次章就多一颗糖 🍬")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
            HStack(spacing: 10) {
                legend(color: XMColor.blue, text: "今天")
                legend(color: XMColor.mint, text: "已盖章")
                legend(color: XMColor.blue.opacity(0.15), text: "已过去")
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func legend(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            RoundedRectangle(cornerRadius: 3, style: .continuous).fill(color).frame(width: 10, height: 10)
            Text(text).font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
        }
    }

    private var wishSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "愿望清单 · 心愿池", trailingText: "＋ 新愿望")
            Button {
                showAddWish = true
                Haptics.tap()
            } label: {
                HStack(spacing: 8) {
                    Text("✨").font(.system(size: 18))
                    Text("把想要的东西写下来，一点一点存给它").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Spacer()
                    Image(systemName: "plus.circle.fill").foregroundStyle(XMColor.blue)
                }
                .padding(13).frame(maxWidth: .infinity, alignment: .leading)
                .background(XMColor.lilac.opacity(0.16), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("添加新愿望")
            if state.wishes.isEmpty {
                EmptyStateView(icon: "🎁", title: "心愿池还是空的", message: "比如「AirPods ¥1299」「暑假旅行 ¥3000」，每存一笔就看到进度条往前走。")
            } else {
                ForEach(state.wishes) { wish in
                    wishRow(wish)
                }
            }
        }
    }

    private func wishRow(_ wish: WishItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(wish.emoji).font(.system(size: 26))
                    .frame(width: 46, height: 46)
                    .background(XMColor.funGradients[abs(wish.name.hashValue) % XMColor.funGradients.count].opacity(0.45), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(wish.name).font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                    Text(wish.isDone ? "🎉 愿望达成！" : "已存 \(Money.symbol(wish.saved)) / \(Money.symbol(wish.target)) · 还差 \(Money.symbol(wish.remaining))")
                        .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(wish.isDone ? XMColor.green : XMColor.textSecondary).lineLimit(1).minimumScaleFactor(0.75)
                }
                Spacer(minLength: 2)
                Button {
                    savingWish = wish
                    Haptics.tap()
                } label: {
                    Text("+ 存一笔").font(.system(size: 12, weight: .heavy)).foregroundStyle(.white)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(XMColor.blue, in: Capsule())
                }.buttonStyle(.plain)
                .accessibilityLabel("给\(wish.name)存一笔")
            }
            TrackBar(progress: wish.progress, tint: wish.isDone ? XMColor.green : XMColor.blue, height: 8)
            HStack {
                Text("\(Int((wish.progress * 100).rounded()))%").font(.system(size: 11, weight: .heavy)).foregroundStyle(XMColor.blue)
                Spacer()
                Button("删除") {
                    store.deleteWish(id: wish.id)
                    Haptics.soft()
                }.font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textTertiary).buttonStyle(.plain)
            }
        }
        .padding(13).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }
}

// MARK: - 新愿望

struct AddWishSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var targetText = ""
    @State private var emoji = "🎁"
    private let emojis = ["🎁", "🎧", "📱", "✈️", "👟", "💻", "📷", "🎮", "🍰", "💄", "🐳", "✨"]

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("新的愿望").font(XMFont.rounded(22, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("选个图标").font(.system(size: 12.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 8) {
                            ForEach(emojis, id: \.self) { e in
                                Button {
                                    emoji = e; Haptics.tap()
                                } label: {
                                    Text(e).font(.system(size: 24))
                                        .frame(maxWidth: .infinity).frame(height: 46)
                                        .background(emoji == e ? AnyShapeStyle(XMColor.funGradients[emojis.firstIndex(of: e)! % XMColor.funGradients.count].opacity(0.65)) : AnyShapeStyle(Color.white.opacity(0.55)), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(emoji == e ? XMColor.blue.opacity(0.45) : Color.white.opacity(0.8), lineWidth: 1))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(14).glassCard(radius: 22)
                    VStack(spacing: 10) {
                        HubField(placeholder: "愿望名称，比如：AirPods", text: $name)
                        HubField(placeholder: "目标金额（元）", text: $targetText, keyboard: .decimalPad)
                    }
                    GlassPrimaryButton("创建愿望", systemImage: "sparkles", isEnabled: !name.trimmingCharacters(in: .whitespaces).isEmpty && (Double(targetText) ?? 0) > 0) {
                        if store.addWish(name: name, emoji: emoji, target: Double(targetText) ?? 0) != nil {
                            Haptics.success()
                            store.showToast("愿望已放入心愿池 ✨", style: .success)
                            dismiss()
                        }
                    }
                }
                .padding(20).padding(.top, 8)
            }
        }
        .presentationDetents([.large])
    }
}

// MARK: - 给心愿存一笔

struct WishSaveSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let wish: WishItem
    var onSaved: (WishItem) -> Void
    @State private var amountText = ""

    var body: some View {
        ZStack {
            AuroraBackground()
            VStack(spacing: 14) {
                Text(wish.emoji).font(.system(size: 54))
                Text("给「\(wish.name)」存一笔").font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                Text("已存 \(Money.symbol(wish.saved)) / \(Money.symbol(wish.target)) · 还差 \(Money.symbol(wish.remaining))")
                    .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                TrackBar(progress: wish.progress, tint: XMColor.blue, height: 9).padding(.horizontal, 12)
                HubField(placeholder: "存入金额（元）", text: $amountText, keyboard: .decimalPad)
                HStack(spacing: 8) {
                    ForEach([10.0, 20.0, 50.0, 100.0], id: \.self) { v in
                        Button("¥\(Int(v))") {
                            amountText = TxDraft.text(from: v); Haptics.tap()
                        } .font(.system(size: 13, weight: .heavy)).foregroundStyle(XMColor.blue)
                            .frame(maxWidth: .infinity).padding(.vertical, 9)
                            .background(Color.white.opacity(0.65), in: Capsule())
                            .buttonStyle(.plain)
                    }
                }
                GlassPrimaryButton("存进去", systemImage: "arrow.down.to.line", isEnabled: (Double(amountText) ?? 0) > 0) {
                    let amt = Money.round2(Double(amountText) ?? 0)
                    if store.saveToWish(id: wish.id, amount: amt) {
                        let updated = store.challenges.wishes.first(where: { $0.id == wish.id }) ?? wish
                        if updated.isDone { store.showToast("愿望达成！🎉", style: .success) }
                        else { store.showToast("已存入 \(Money.symbol(amt))，离愿望更近啦", style: .success) }
                        onSaved(updated)
                        dismiss()
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(20).padding(.top, 24)
        }
        .presentationDetents([.medium])
    }
}
