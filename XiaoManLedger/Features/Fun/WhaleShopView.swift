import SwiftUI

// MARK: - v3.6 小鲸鱼鱼干商店 / 限定换装

struct WhaleShopView: View {
    @Environment(LedgerStore.self) private var store
    @Environment(FunStore.self) private var fun

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("鱼干商店") {
                        HStack(spacing: 3) {
                            Text("🐟").font(.system(size: 14))
                            Text("\(fun.mascot.fish)").font(XMFont.amount(14, weight: .heavy)).foregroundStyle(XMColor.blue)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 6)
                        .background(Color.white.opacity(0.65), in: Capsule())
                    }
                    heroCard
                    grid
                    Text("小鱼干来源：每日记账、完成任务、连续打卡、存钱挑战。购买配饰只会扣除可用小鱼干，不会降等级；买到的配饰永久保留。")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var heroCard: some View {
        HStack(spacing: 14) {
            ZStack {
                MascotOrb(emoji: "🐳", size: 74, gradientIndex: 0)
                if let acc = fun.currentAccessory {
                    Text(acc.emoji).font(.system(size: 28)).offset(y: -33)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("🛍️ 小鲸鱼的鱼干商店").font(XMFont.rounded(17, weight: .heavy)).foregroundStyle(.white)
                Text("当前佩戴：\(fun.currentAccessory?.name ?? "原味小鲸鱼")")
                    .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                Text("可用小鱼干 \(fun.mascot.fish) 条 · 已拥有 \(WhaleShopEngine.items.filter { fun.isUnlocked($0.accessory) }.count)/\(WhaleShopEngine.items.count) 件")
                    .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.white.opacity(0.88))
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 1))
    }

    private var grid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(WhaleShopEngine.items) { item in
                card(item)
            }
        }
    }

    private func card(_ item: WhaleShopItem) -> some View {
        let owned = fun.isUnlocked(item.accessory)
        let wearing = fun.mascot.accessoryId == item.id
        let canBuy = WhaleShopEngine.canBuy(item, state: fun.mascot)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(owned ? item.accessory.emoji : "🎁").font(.system(size: 34))
                Spacer()
                if wearing { FunPill(text: "佩戴中", emoji: "✨", index: 1) }
                else if owned { FunPill(text: "已拥有", emoji: "✅", index: 3) }
            }
            Text(item.accessory.name).font(XMFont.rounded(15.5, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
            Text(item.blurb).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if wearing {
                Button { fun.selectAccessory("") } label: {
                    Text("取下配饰").font(XMFont.rounded(12.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                        .frame(maxWidth: .infinity).padding(.vertical, 9)
                        .background(Color.white.opacity(0.6), in: Capsule())
                }.buttonStyle(.plain)
            } else if owned {
                Button { fun.selectAccessory(item.id) } label: {
                    Text("戴上它").font(XMFont.rounded(12.5, weight: .bold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 9)
                        .background(XMColor.heroGradient, in: Capsule())
                }.buttonStyle(.plain)
            } else {
                Button {
                    _ = fun.buyAccessory(item.id)
                } label: {
                    Text("🐟 \(item.price) 购买").font(XMFont.rounded(12.5, weight: .bold)).foregroundStyle(canBuy ? .white : XMColor.textTertiary)
                        .frame(maxWidth: .infinity).padding(.vertical, 9)
                        .background(canBuy ? AnyShapeStyle(XMColor.heroGradient) : AnyShapeStyle(Color.white.opacity(0.55)), in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(!canBuy)
                .accessibilityLabel("用 \(item.price) 条小鱼干购买 \(item.accessory.name)")
            }
        }
        .padding(13).frame(maxWidth: .infinity, minHeight: 198, alignment: .topLeading)
        .glassCard(radius: 24, interactive: true)
    }
}
