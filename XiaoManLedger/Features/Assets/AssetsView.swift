import SwiftUI

struct AssetsView: View {
    @Environment(LedgerStore.self) private var store
    @State private var editingAccount: LedgerAccount?
    @State private var showNewAccount = false
    @State private var showTransfer = false

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    SubHeader("资产") {
                        Button {
                            showNewAccount = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                                .frame(width: 38, height: 38)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .glassCard(radius: 19, interactive: true)
                        .accessibilityLabel("添加账户")
                    }

                    netWorthCard
                    investmentCard
                    assetCenterCard
                    goalsStrip
                    accountsSection
                    actionRow
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 60)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showNewAccount) {
            AccountEditorSheet(editing: nil)
        }
        .sheet(item: $editingAccount) { acc in
            AccountEditorSheet(editing: acc)
        }
        .sheet(isPresented: $showTransfer) {
            TransferSheet(prefillFromId: nil)
        }
    }

    private var netWorthCard: some View {
        let nw = store.netWorth()
        return VStack(alignment: .leading, spacing: 0) {
            Text("净资产")
                .font(XMFont.rounded(14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
            Text(Money.symbol(nw.net))
                .font(XMFont.amount(40, weight: .heavy))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .padding(.top, 6)
                .contentTransition(.numericText())
            HStack(spacing: 0) {
                metricBlock("总资产", Money.symbol(nw.asset))
                Divider().frame(height: 32).overlay(Color.white.opacity(0.3))
                metricBlock("总负债", Money.symbol(nw.debt))
                Divider().frame(height: 32).overlay(Color.white.opacity(0.3))
                metricBlock("账户", "\(store.accounts.count) 个")
            }
            .padding(.top, 16)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heroBlue(radius: 30, gradient: XMColor.assetGradient, glow: Color(hex: 0x3E8FEF))
    }

    // MARK: 投资资产（v3.5）

    private var investmentCard: some View {
        let s = store.investmentSummary()
        let rateText = String(format: "%+.2f%%", s.profitRate * 100)
        return NavigationLink(value: AppRoute.investment) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "📈", size: 44, gradientIndex: 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text("投资资产 · 基金 / 股票 / 定期")
                        .font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text(s.count == 0 ? "点进来添加持仓，净值与收益一屏看清" : "总市值 \(Money.symbol(s.marketValue)) · 浮动盈亏 \(Money.symbol(s.profit, showsPlus: true))")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 4)
                if s.count > 0 {
                    Text(rateText)
                        .font(XMFont.amount(13, weight: .heavy))
                        .foregroundStyle(s.profit >= 0 ? XMColor.green : XMColor.red)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary)
            }
            .padding(12)
            .glassCard(radius: 24, interactive: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("投资资产，总市值 \(Money.symbol(s.marketValue))")
    }

    private func metricBlock(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.78))
            Text(value)
                .font(XMFont.amount(15, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
    }

    private var assetCenterCard: some View {
        let b = store.netWorthBreakdown()
        return NavigationLink(value: AppRoute.netWorth) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🧮", size: 44, gradientIndex: 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text("资产与负债 2.0 · 净资产走势")
                        .font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("净资产 \(Money.symbol(b.net)) · 信用卡欠款 \(Money.symbol(b.creditDebt)) · 别人欠我 \(Money.symbol(b.receivables))")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary)
            }
            .padding(12).glassCard(radius: 24, interactive: true)
        }.buttonStyle(.plain)
    }

    private var goalsStrip: some View {
        let summary = store.goalsSummary()
        return NavigationLink(value: AppRoute.goals) {
            HStack(spacing: 12) {
                Text("🐷")
                    .font(.system(size: 20))
                    .frame(width: 40, height: 40)
                    .background(XMColor.orange.opacity(0.16), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("存钱目标")
                        .font(XMFont.rounded(15, weight: .bold))
                        .foregroundStyle(XMColor.textPrimary)
                    Text(summary.count == 0 ? "还没有目标，新建一个开始攒钱" : "已存 \(Money.symbol(summary.saved)) / \(Money.symbol(summary.target)) · 达成 \(summary.doneCount)/\(summary.count)")
                        .font(.system(size: 12.5))
                        .foregroundStyle(XMColor.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(XMColor.textTertiary)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .glassCard(radius: 24)
        }
        .buttonStyle(PressableGlassStyle())
    }

    private var accountsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "我的账户", trailingText: "共 \(store.accounts.count) 个")
            GlassCard(radius: 26, padding: 14) {
                VStack(spacing: 0) {
                    ForEach(Array(store.accounts.enumerated()), id: \.element.id) { index, acc in
                        NavigationLink(value: AppRoute.account(acc.id)) {
                            accountRow(acc)
                        }
                        .buttonStyle(.plain)
                        if index < store.accounts.count - 1 {
                            Divider().overlay(XMColor.separator)
                        }
                    }
                }
            }
        }
    }

    private func accountRow(_ acc: LedgerAccount) -> some View {
        let bal = store.balance(acc)
        return HStack(spacing: 12) {
            CategoryIconBadge(icon: acc.icon, colorHex: acc.colorHex, size: 42)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(acc.name)
                        .font(XMFont.rounded(16, weight: .semibold))
                        .foregroundStyle(XMColor.textPrimary)
                    if acc.id == Vault.id {
                        Text("目标专户")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(XMColor.orange)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(XMColor.orange.opacity(0.14)))
                    }
                }
                Text(subtitle(acc))
                    .font(.system(size: 12.5))
                    .foregroundStyle(XMColor.textSecondary)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 3) {
                Text(Money.symbol(bal))
                    .font(XMFont.amount(16.5, weight: .bold))
                    .foregroundStyle(bal < 0 ? XMColor.red : XMColor.textPrimary)
                if acc.isCredit && acc.creditLimit > 0 {
                    Text("额度 \(Money.symbol(acc.creditLimit))")
                        .font(.system(size: 11))
                        .foregroundStyle(XMColor.textTertiary)
                }
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(XMColor.textTertiary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    private func subtitle(_ acc: LedgerAccount) -> String {
        if acc.id == Vault.id { return "存钱目标的钱放在这里，随时可取回" }
        let count = store.data.transactions.filter { $0.accountId == acc.id || $0.toAccountId == acc.id }.count
        return "\(acc.type.title) · \(count) 笔流水"
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            GlassSecondaryButton("账户转账", systemImage: "arrow.left.arrow.right") { showTransfer = true }
            GlassSecondaryButton("添加账户", systemImage: "plus") { showNewAccount = true }
        }
        .padding(.top, 4)
    }
}