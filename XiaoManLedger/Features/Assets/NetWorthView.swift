import SwiftUI

// MARK: - v3.6 资产与负债 2.0：净资产走势、资产构成、信用卡额度与最低还款体检

struct NetWorthView: View {
    @Environment(LedgerStore.self) private var store
    @State private var tick = Date()
    @State private var months = 6

    private var breakdown: NetWorthBreakdown { store.netWorthBreakdown(now: tick) }
    private var trend: [NetWorthPoint] { store.netWorthTrend(months: months, now: tick) }
    private var cards: [CreditCardStatus] { store.creditCardStatuses(now: tick) }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("资产与负债 2.0") {
                        GlassIconButton(systemImage: "plus", size: 38) { }
                            .opacity(0)
                    }
                    heroCard
                    compositionCard
                    trendCard
                    creditCardSection
                    quickLinks
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { tick = Date() }
    }

    private var heroCard: some View {
        let b = breakdown
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("总净资产").font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                Spacer()
                FunPill(text: "含投资 · 借还 · 信用卡", emoji: "🧮", index: 1)
            }
            RollingNumberText(value: abs(b.net), prefix: b.net >= 0 ? "¥" : "−¥", font: XMFont.amount(40, weight: .heavy), color: .white)
                .minimumScaleFactor(0.6).lineLimit(1)
                .accessibilityLabel("总净资产 \(Money.symbol(b.net))")
            HStack(spacing: 8) {
                miniStat("总资产", Money.symbol(b.assets))
                miniStat("总负债", Money.symbol(b.liabilities))
                miniStat("投资市值", Money.symbol(b.investments))
                miniStat("应收借出", Money.symbol(b.receivables))
            }
            Text("净资产 = 现金账户 + 投资市值 + 别人欠你的 − 信用卡欠款 − 你欠别人的；全部在本机计算，不连接任何银行。")
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.92)).lineSpacing(2)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    private func miniStat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.82)).lineLimit(1).minimumScaleFactor(0.7)
            Text(value).font(XMFont.amount(13, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.55)
        }
        .padding(.horizontal, 8).padding(.vertical, 7).frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    private var compositionCard: some View {
        let b = breakdown
        let rows: [(String, String, Double, Color, Int)] = [
            ("💧", "现金与账户余额", b.cash, XMColor.blue, 0),
            ("📈", "投资当前估值", b.investments, XMColor.mint, 1),
            ("🤝", "别人欠我（借出）", b.receivables, XMColor.green, 2),
            ("💳", "信用卡欠款", b.creditDebt, XMColor.orange, 3),
            ("🫴", "我欠别人（借入）", b.payables, XMColor.pink, 4)
        ]
        let total = max(1, rows.reduce(0) { $0 + $1.2 })
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🧩").font(.system(size: 18))
                Text("资产构成").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("共 \(store.accounts.count) 个账户 · \(store.investments.count) 笔持仓 · \(store.debts.filter { !$0.settled }.count) 笔借还")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(row.0).font(.system(size: 15))
                        Text(row.1).font(XMFont.rounded(13.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        Text(Money.symbol(row.2)).font(XMFont.amount(13, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                    }
                    TrackBar(progress: max(0, row.2) / total, tint: row.3, height: 6)
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var trendCard: some View {
        let points = trend
        let maxAbs = max(1.0, points.map { abs($0.net) }.max() ?? 1)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("📈").font(.system(size: 18))
                Text("净资产走势").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                GlassSegmented(options: [(6, "6 个月"), (12, "12 个月")], selection: $months)
                    .frame(width: 150)
            }
            if points.count < 2 {
                Text("记录几个月账单后，这里会出现你的净资产曲线。")
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(points) { p in
                        VStack(spacing: 4) {
                            Text(Money.compact(p.net))
                                .font(.system(size: 8.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary).lineLimit(1).minimumScaleFactor(0.6)
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(p.net >= 0 ? AnyShapeStyle(XMColor.funGradients[0]) : AnyShapeStyle(XMColor.funGradients[2]))
                                .frame(height: max(8, CGFloat(abs(p.net) / maxAbs) * 96))
                            Text(p.label).font(.system(size: 10, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("\(DateKey.monthTitle(p.ym)) 净资产 \(Money.symbol(p.net))")
                    }
                }
                .padding(.top, 4)
            }
            Text("说明：历史月份按当时已发生的流水计算，投资部分统一按当前估值计入，用于趋势参考。")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var creditCardSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "信用卡体检", trailingText: cards.isEmpty ? "还没有信用卡账户" : "共 \(cards.count) 张")
            if cards.isEmpty {
                VStack(spacing: 8) {
                    Text("💳").font(.system(size: 30))
                    Text("在账户里添加一张「信用卡」并填好额度，这里会算出已用额度、最低还款、到期日与预计利息。")
                        .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).multilineTextAlignment(.center).lineSpacing(2)
                }
                .padding(18).frame(maxWidth: .infinity).glassCard(radius: 24)
            } else {
                ForEach(cards) { c in creditCard(c) }
            }
        }
    }

    private func creditCard(_ c: CreditCardStatus) -> some View {
        let tint: Color = c.healthIndex == 0 ? XMColor.green : (c.healthIndex == 1 ? XMColor.orange : XMColor.red)
        let plan = CreditCardEngine.payoffPlan(balance: c.balance, aprPercent: 18.25, monthlyPayment: c.minimumPayment)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                MascotOrb(emoji: "💳", size: 40, gradientIndex: 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.name).font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text(c.healthLabel).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(tint)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(Money.symbol(c.balance)).font(XMFont.amount(17, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                    Text("应还欠款").font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                }
            }
            TrackBar(progress: c.utilization, tint: tint, height: 8)
            HStack {
                Text("已用 \(String(format: "%.0f%%", min(999, c.utilization * 100)))" + (c.limit > 0 ? " · 可用 \(Money.symbol(c.available))" : " · 未设额度"))
                    .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                Spacer()
                Text("还款日 \(DateKey.dayLabel(c.dueDateKey))").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            }
            if c.balance > 0 {
                HStack(spacing: 8) {
                    infoTile("最低还款", Money.symbol(c.minimumPayment))
                    infoTile("预计月息", Money.symbol(c.estimatedMonthlyInterest))
                    infoTile("只还最低约", plan.map { "\($0.months) 个月" } ?? "—")
                }
                Text("按年化 18.25% 估算；最低还款额 = 欠款 10%（不低于 ¥10）。实际以发卡行账单为准。")
                    .font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func infoTile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            Text(value).font(XMFont.amount(13, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(9).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.48), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }

    private var quickLinks: some View {
        VStack(spacing: 8) {
            NavigationLink(value: AppRoute.investmentTrades) {
                linkRow("🧾", "投资交易流水", "买入 / 卖出 / 分红 / 费用，算出已实现收益")
            }.buttonStyle(.plain)
            NavigationLink(value: AppRoute.investment) {
                linkRow("📈", "投资持仓", "基金管理、股票与定期存款估值")
            }.buttonStyle(.plain)
            NavigationLink(value: AppRoute.installmentCalc) {
                linkRow("🧮", "真实利率计算器", "IRR 算清分期与信用卡分期的真实年化")
            }.buttonStyle(.plain)
        }
    }

    private func linkRow(_ emoji: String, _ title: String, _ subtitle: String) -> some View {
        HStack(spacing: 12) {
            Text(emoji).font(.system(size: 22)).frame(width: 42, height: 42)
                .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Text(subtitle).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary)
        }
        .padding(12).glassCard(radius: 22, interactive: true)
    }
}
