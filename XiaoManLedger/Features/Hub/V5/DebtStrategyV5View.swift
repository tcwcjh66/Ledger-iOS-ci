import SwiftUI

// MARK: - v5.0 债务策略 2.0：雪球法 / 雪崩法 / 提前还款模拟

struct DebtStrategyV5View: View {
    @Environment(LedgerStore.self) private var store
    @State private var method: DebtStrategyMethod = .avalanche
    @State private var budgetText = ""
    @State private var extraText = ""

    private var activeDebts: [Debt] { store.debts.filter { $0.direction == .borrow && !$0.settled } }
    private var budget: Double { Double(budgetText) ?? 0 }
    private var extra: Double { Double(extraText) ?? 0 }
    private var plan: DebtStrategyPlan {
        DebtStrategyEngine.plan(debts: store.debts, meta: store.debtMeta, monthlyBudget: budget, method: method)
    }
    private var comparison: (snowball: DebtStrategyPlan, avalanche: DebtStrategyPlan) {
        DebtStrategyEngine.compare(debts: store.debts, meta: store.debtMeta, monthlyBudget: budget)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("债务策略 2.0")
                    if activeDebts.isEmpty {
                        emptyCard
                    } else {
                        configCard
                        heroCard
                        compareCard
                        orderCard
                        prepayCard
                    }
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { prefillBudget() }
    }

    private var emptyCard: some View {
        VStack(spacing: 12) {
            Text("🎉").font(.system(size: 46))
            Text("没有需要偿还的欠款").font(XMFont.rounded(18, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            Text("在「借还款」里添加借入的债务，并设置年化利率与最低还款，就能在这里生成雪球法 / 雪崩法还款计划。")
                .font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary).multilineTextAlignment(.center)
            NavigationLink(value: HubDestination.debts) {
                Text("去添加债务").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(.white)
                    .padding(.horizontal, 22).padding(.vertical, 11)
                    .background(XMColor.heroGradient, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(22).frame(maxWidth: .infinity).glassCard(radius: 26)
    }

    private var configCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "选择还款策略", trailingText: "\(activeDebts.count) 笔待还")
            GlassSegmented(options: DebtStrategyMethod.allCases.map { ($0, "\($0.emoji) \($0.title)") }, selection: $method)
            Text(method.subtitle).font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("每月可还款（元）").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    TextField("最低还款合计", text: $budgetText)
                        .keyboardType(.decimalPad)
                        .font(XMFont.amount(20, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                }
                .padding(11).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                Button {
                    prefillBudget()
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "arrow.counterclockwise").font(.system(size: 14, weight: .bold))
                        Text("最低合计").font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(XMColor.blue).frame(width: 72, height: 54)
                    .background(Color.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var heroCard: some View {
        let p = plan
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("待还总额").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    Text(Money.symbol(p.totalBalance)).font(XMFont.amount(30, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                }
                Spacer()
                FunPill(text: p.method == .avalanche ? "利息最优" : "最快清一笔", emoji: p.method.emoji, index: p.method == .avalanche ? 0 : 2)
            }
            HStack(spacing: 8) {
                statBox("还清时间", p.feasible ? "\(p.monthsToDebtFree) 个月" : "—", XMColor.blue)
                statBox("预计总利息", Money.symbol(p.totalInterest), XMColor.red)
                statBox("最低还款合计", Money.symbol(p.totalMinimum), XMColor.textSecondary)
            }
            Text(p.note).font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Image(systemName: "calendar").font(.system(size: 12, weight: .semibold))
                Text("预计还清日期：\(p.debtFreeDateKey)").font(.system(size: 12.5, weight: .semibold))
            }
            .foregroundStyle(XMColor.blue)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var compareCard: some View {
        let c = comparison
        let diff = Money.round2(c.snowball.totalInterest - c.avalanche.totalInterest)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "雪球 vs 雪崩", trailingText: diff > 0.5 ? "雪崩省 \(Money.symbol(diff))" : "两者接近")
            HStack(spacing: 10) {
                compareColumn("⛄️ 雪球法", c.snowball, highlighted: method == .snowball)
                compareColumn("🏔️ 雪崩法", c.avalanche, highlighted: method == .avalanche)
            }
            Text(diff > 0.5 ? "同样月供下，雪崩法比雪球法少付约 \(Money.symbol(diff)) 利息；但雪球法通常能更早清掉第一笔小债，更有坚持的动力。"
                            : "两种策略利息差距很小，选一个你能坚持下去的就好。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func compareColumn(_ title: String, _ p: DebtStrategyPlan, highlighted: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            Text(p.feasible ? "\(p.monthsToDebtFree) 个月" : "不可行").font(XMFont.amount(18, weight: .heavy)).foregroundStyle(highlighted ? XMColor.blue : XMColor.textPrimary)
            Text("总利息 \(Money.symbol(p.totalInterest))").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
        }
        .padding(11).frame(maxWidth: .infinity, alignment: .leading)
        .background(highlighted ? Color.white.opacity(0.85) : Color.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(highlighted ? XMColor.blue.opacity(0.5) : Color.clear, lineWidth: 1.5))
    }

    private var orderCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "建议还款顺序", trailingText: method.title)
            ForEach(plan.items) { item in
                HStack(spacing: 10) {
                    ZStack {
                        Circle().fill(XMColor.heroGradient).frame(width: 28, height: 28)
                        Text("\(item.order)").font(.system(size: 13, weight: .heavy)).foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        Text("余额 \(Money.symbol(item.originalBalance)) · 年化 \(String(format: "%.1f", item.aprPercent))% · 最低 \(Money.symbol(item.minimumPayment))")
                            .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(item.payoffMonth > 0 ? "第 \(item.payoffMonth) 月清" : "—")
                            .font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.blue)
                        Text("利息 \(Money.symbol(item.interestPaid))")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    }
                    if item.isHighRate {
                        FunPill(text: "高息", emoji: "🔥", index: 2)
                    }
                }
                if item.id != plan.items.last?.id { Divider().opacity(0.3) }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var prepayCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "提前还款模拟", trailingText: "额外一次性还款")
            Text("如果现在多拿出一笔钱提前还最高息的债务，能省多少？")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            HStack(spacing: 10) {
                TextField("例如 5000", text: $extraText)
                    .keyboardType(.decimalPad)
                    .font(XMFont.amount(20, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                    .padding(11).background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                if extra > 0 {
                    Button {
                        extraText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 20)).foregroundStyle(XMColor.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            if extra > 0 {
                let sim = DebtStrategyEngine.simulatePrepay(debts: store.debts, meta: store.debtMeta, monthlyBudget: budget, extra: extra, method: method)
                HStack(spacing: 8) {
                    statBox("节省利息", Money.symbol(sim.interestSaved), XMColor.green)
                    statBox("提前还清", "\(sim.monthsSaved) 个月", XMColor.blue)
                    statBox("剩余总利息", Money.symbol(sim.after.totalInterest), XMColor.textSecondary)
                }
                Text(sim.after.feasible ? "提前还款后预计第 \(sim.after.monthsToDebtFree) 个月还清，共还 \(Money.symbol(sim.after.totalPaid))。" : "该金额仍不足以在 50 年内还清，请提高月供。")
                    .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func statBox(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            Text(value).font(XMFont.amount(14, weight: .bold)).foregroundStyle(color).minimumScaleFactor(0.6).lineLimit(1)
        }
        .padding(9).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func prefillBudget() {
        let totalMin = activeDebts.reduce(0.0) { acc, debt in
            let m = store.debtMeta[debt.id]
            return acc + (m?.minimumPayment ?? max(20, Money.round2(debt.remaining * 0.05)))
        }
        budgetText = totalMin > 0 ? String(format: "%.0f", totalMin) : ""
    }
}