import SwiftUI

// MARK: - v6.0 预算 5.0 + 现金流日历（零基预算 / 周预算 / 信封滚存 / 90 天固定账单）

struct BudgetV6View: View {
    @Environment(LedgerStore.self) private var store
    @AppStorage("xm.weeklyBudget.v6") private var weeklyBudget: Double = 500
    @State private var incomeText = ""
    @State private var loaded = false

    private var now: Date { Date() }
    private var ym: String { DateKey.currentYM(now: now) }
    private var events: [CashflowEvent] {
        CashflowEngine.events(recurring: store.data.recurring, installments: store.installments, now: now, days: 90)
    }
    private var calendar: CashflowCalendarV6 { BudgetV6Engine.calendar(events: events, now: now, days: 90) }
    private var weekly: WeeklyBudgetV6 { BudgetV6Engine.weekly(weeklyBudget: weeklyBudget, txs: store.data.transactions, now: now) }
    private var plan: ZeroBasedPlanV6 {
        BudgetV6Engine.zeroBased(income: Double(incomeText) ?? 0, categories: store.data.categories,
                                txs: store.data.transactions, ym: ym)
    }
    private var safe: SafeToSpend {
        let upcoming = CashflowEngine.upcomingTotal(events, ym: ym)
        return BudgetV6Engine.safeToSpend(budget: store.settings.totalBudget, data: store.data, upcoming: upcoming, now: now)
    }
    private var envelopes: [BudgetEnvelope] {
        EnvelopeBudgetEngine.envelopes(categories: store.data.categories, carry: store.envelopeCarry,
                                       txs: store.data.transactions, ym: ym)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("预算 5.0 · 现金流日历")
                    heroCard
                    zeroBasedCard
                    weeklyCard
                    envelopeCard
                    calendarCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let income = LedgerMath.monthStats(ym, txs: store.data.transactions).income
            incomeText = TxDraft.text(from: max(income, store.settings.totalBudget))
        }
    }

    private var heroCard: some View {
        let s = safe
        return VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "📅", size: 48, gradientIndex: 0)
                VStack(alignment: .leading, spacing: 3) {
                    Text("今天起还能放心花")
                        .font(XMFont.rounded(14, weight: .bold))
                        .foregroundStyle(XMColor.textPrimary)
                    Text(Money.symbol(s.perDay))
                        .font(XMFont.amount(30, weight: .heavy))
                        .foregroundStyle(s.isOver ? XMColor.red : XMColor.blue)
                    Text(s.isOver ? "已超出预算 \(Money.symbol(-s.available))，先暂停非必要支出" : "预留固定账单后可用 \(Money.symbol(s.available))，剩 \(s.daysLeft) 天")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                V6MetricBox(title: "本月预算", value: Money.symbol(s.monthlyBudget), tint: XMColor.blue)
                V6MetricBox(title: "本月已花", value: Money.symbol(s.spent), tint: XMColor.orange)
                V6MetricBox(title: "预留账单", value: Money.symbol(s.upcoming), tint: XMColor.purple)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var zeroBasedCard: some View {
        let p = plan
        return VStack(alignment: .leading, spacing: 11) {
            SectionHeader(title: "零基预算 · 每一元都有去处", trailingText: p.isBalanced ? "已平衡" : (p.unallocated >= 0 ? "待分配 \(Money.symbol(p.unallocated))" : "超配 \(Money.symbol(-p.unallocated))"))
            HStack(spacing: 8) {
                V6MetricBox(title: "本月可分配收入", value: Money.symbol(p.income), tint: XMColor.blue)
                V6MetricBox(title: "分类已分配", value: Money.symbol(p.allocated), tint: XMColor.teal)
                V6MetricBox(title: "未分配", value: Money.symbol(p.unallocated), tint: p.unallocated < 0 ? XMColor.red : XMColor.orange)
            }
            HubField(placeholder: "输入本月可分配收入", text: $incomeText, keyboard: .decimalPad)
            V6InfoBanner(icon: p.isBalanced ? "✅" : "🎯", title: "零基建议", message: p.suggestion,
                         color: p.isBalanced ? XMColor.green : XMColor.blue)
            if !p.lines.isEmpty {
                ForEach(p.lines) { line in
                    V6ProgressRow(title: "\(line.icon) \(line.name)",
                                  leading: "\(Money.symbol(line.spent)) / \(Money.symbol(line.budget))",
                                  trailing: line.isOver ? "超 \(Money.symbol(-line.remaining))" : "余 \(Money.symbol(line.remaining))",
                                  progress: line.progress, tint: line.isOver ? XMColor.red : XMColor.blue)
                }
                if p.unallocated > 0.005, let target = p.lines.max(by: { ($0.spent / max(0.01, $0.budget)) < ($1.spent / max(0.01, $1.budget)) }) {
                    GlassSecondaryButton("把未分配的 \(Money.symbol(p.unallocated)) 补给「\(target.name)」", systemImage: "arrow.down.circle.fill", tint: XMColor.blue) {
                        store.setCategoryBudget(categoryId: target.id, amount: target.budget + p.unallocated)
                        store.showToast("已补给「\(target.name)」\(Money.symbol(p.unallocated))", style: .success)
                        Haptics.success()
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var weeklyCard: some View {
        let w = weekly
        return VStack(alignment: .leading, spacing: 11) {
            SectionHeader(title: "周预算 · 自定义额度", trailingText: "\(w.weekStartKey) ~ \(w.weekEndKey)")
            HStack(spacing: 8) {
                V6MetricBox(title: "本周预算", value: Money.symbol(w.weeklyBudget), tint: XMColor.blue)
                V6MetricBox(title: "本周已花", value: Money.symbol(w.spent), tint: XMColor.orange)
                V6MetricBox(title: "本周剩余", value: Money.symbol(w.remaining), tint: w.isOver ? XMColor.red : XMColor.green)
            }
            HStack(spacing: 8) {
                HubField(placeholder: "调整周预算", text: Binding(
                    get: { TxDraft.text(from: weeklyBudget) },
                    set: { weeklyBudget = max(0, Double($0) ?? 0) }
                ), keyboard: .decimalPad)
                V6ChipButton(title: "+100", isSelected: true, tint: XMColor.blue) {
                    weeklyBudget = max(0, weeklyBudget + 100)
                    Haptics.soft()
                }
                V6ChipButton(title: "−50", tint: XMColor.orange) {
                    weeklyBudget = max(0, weeklyBudget - 50)
                    Haptics.soft()
                }
            }
            ProgressBar(progress: w.weeklyBudget > 0 ? min(1, w.spent / w.weeklyBudget) : 0,
                        tint: w.isOver ? XMColor.red : XMColor.blue, height: 8)
            Text(w.isOver ? "本周已超预算 \(Money.symbol(-w.remaining))，后面 \(w.daysLeft) 天先稳住基本盘。" : "剩 \(w.daysLeft) 天，每天约可花 \(Money.symbol(w.perDay))。周预算独立于月预算，适合控制外卖、咖啡等高频小额支出。")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var envelopeCard: some View {
        let hints = EnvelopeBudgetEngine.rebalanceHints(envelopes: envelopes)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "信封预算 · 结余滚存", trailingText: envelopes.isEmpty ? "分类预算为 0" : "\(envelopes.count) 个信封")
            if envelopes.isEmpty {
                Text("给任意支出分类设置月预算后，这里会自动展示信封额度、结余滚存与超支调拨建议。")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(envelopes) { env in
                    VStack(alignment: .leading, spacing: 5) {
                        V6ProgressRow(title: "\(env.icon) \(env.name)",
                                      leading: "预算 \(Money.symbol(env.budget))" + (env.carryIn > 0.005 ? " + 滚存 \(Money.symbol(env.carryIn))" : ""),
                                      trailing: env.isOver ? "超支 \(Money.symbol(env.overspend))" : "可用 \(Money.symbol(env.available))",
                                      progress: env.available > 0 ? env.spent / max(0.01, env.budget + env.carryIn) : 1,
                                      tint: env.isOver ? XMColor.red : XMColor.teal)
                        if env.isOver {
                            Text("已花 \(Money.symbol(env.spent))，超出 \(Money.symbol(env.overspend))")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(XMColor.red)
                        }
                    }
                }
                ForEach(Array(hints.enumerated()), id: \.offset) { _, hint in
                    Text("💡 \(hint)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var calendarCard: some View {
        let c = calendar
        let upcomingDays = c.days.filter(\.hasEvents)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "未来 90 天现金流日历", trailingText: "\(c.upcomingCount) 笔固定账单")
            HStack(spacing: 8) {
                V6MetricBox(title: "未来 30 天", value: Money.symbol(c.next30Expense), tint: XMColor.blue)
                V6MetricBox(title: "未来 60 天", value: Money.symbol(c.next60Expense), tint: XMColor.purple)
                V6MetricBox(title: "未来 90 天", value: Money.symbol(c.next90Expense), tint: XMColor.orange)
            }
            if let busiest = c.busiestDay {
                V6InfoBanner(icon: "📌", title: "压力最大的一天：\(DateKey.dayLabel(busiest.date))",
                             message: "当天需支付 \(Money.symbol(busiest.expense))，提前留好余额；未来 30 天还有收入 \(Money.symbol(c.next30Income))。",
                             color: XMColor.orange)
            }
            if upcomingDays.isEmpty {
                V6InfoBanner(icon: "🌤️", title: "未来 90 天没有固定账单",
                             message: "在「分期与订阅」里添加周期账单或分期计划后，这里会自动排成 90 天日历。",
                             color: XMColor.teal)
            } else {
                ForEach(upcomingDays.prefix(18)) { day in
                    HStack(alignment: .top, spacing: 9) {
                        VStack(spacing: 1) {
                            Text(String(day.date.suffix(2)))
                                .font(XMFont.amount(16, weight: .heavy))
                                .foregroundStyle(XMColor.blue)
                            Text(DateKey.weekdayShort(day.date))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(XMColor.textTertiary)
                        }
                        .frame(width: 36)
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(day.events) { e in
                                HStack(spacing: 5) {
                                    Text(e.icon).font(.system(size: 12))
                                    Text(e.title)
                                        .font(XMFont.rounded(12.5, weight: .semibold))
                                        .foregroundStyle(XMColor.textPrimary)
                                        .lineLimit(1)
                                    Spacer(minLength: 4)
                                    Text((e.isIncome ? "+" : "−") + Money.symbol(e.amount))
                                        .font(XMFont.amount(12, weight: .bold))
                                        .foregroundStyle(e.isIncome ? XMColor.green : XMColor.textPrimary)
                                }
                            }
                        }
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.46), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                if upcomingDays.count > 18 {
                    Text("还有 \(upcomingDays.count - 18) 天含固定账单，可到「现金流日历」查看完整 90 天。")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(XMColor.textTertiary)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }
}

// MARK: - v6.0 资产全景 2.0（净值 / 配置 / 账户隐藏 / 信用卡 / 还款日 / 真实年化 / 提前还款）

struct AssetV6View: View {
    @Environment(LedgerStore.self) private var store
    @State private var hiddenIds: Set<String> = []
    @State private var cardMeta: [String: CardMetaV6] = [:]
    @State private var loaded = false
    @State private var prepayBalance = "10000"
    @State private var prepayApr = "18.25"
    @State private var prepayMonthly = "800"
    @State private var prepayExtra = "300"
    @State private var instPrincipal = "6000"
    @State private var instMonthly = "550"
    @State private var instMonths = "12"

    private var snapshot: AssetV6Snapshot {
        AssetV6Engine.snapshot(data: store.data, investments: store.investments, debts: store.debts,
                               debtMeta: store.debtMeta, installments: store.installments,
                               hiddenAccountIds: hiddenIds, cardMeta: cardMeta, now: Date())
    }

    var body: some View {
        let s = snapshot
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("资产全景 2.0")
                    heroCard(s)
                    allocationCard(s)
                    accountsCard(s)
                    creditCardSection(s)
                    deadlineCard(s)
                    installmentCard(s)
                    prepayCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let raw = UserDefaults.standard.data(forKey: AssetV6Engine.hiddenAccountsKey) {
                hiddenIds = AssetV6Engine.decodeHidden(raw)
            }
            if let raw = UserDefaults.standard.data(forKey: AssetV6Engine.cardMetaKey) {
                cardMeta = AssetV6Engine.decodeCardMeta(raw)
            } else if let raw = UserDefaults.standard.data(forKey: "xm.card.meta.v6") {
                cardMeta = AssetV6Engine.decodeCardMeta(raw)
            }
        }
    }

    private func heroCard(_ s: AssetV6Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "💎", size: 48, gradientIndex: 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text("统一净资产")
                        .font(XMFont.rounded(13.5, weight: .bold))
                        .foregroundStyle(XMColor.textSecondary)
                    Text(Money.symbol(s.netWorth))
                        .font(XMFont.amount(30, weight: .heavy))
                        .foregroundStyle(s.netWorth >= 0 ? XMColor.textPrimary : XMColor.red)
                }
                Spacer(minLength: 0)
                if s.hiddenCount > 0 { V6Tag(text: "隐藏 \(s.hiddenCount)", color: XMColor.purple, emoji: "🙈") }
            }
            HStack(spacing: 8) {
                V6MetricBox(title: "总资产", value: Money.symbol(s.assets), tint: XMColor.blue)
                V6MetricBox(title: "总负债", value: Money.symbol(s.liabilities), tint: XMColor.red)
                V6MetricBox(title: "信用卡使用率", value: "\(Int((s.cardUtilization * 100).rounded()))%", tint: s.cardUtilization > 0.7 ? XMColor.red : XMColor.teal)
            }
            HStack(spacing: 8) {
                V6MetricBox(title: "现金 / 储蓄", value: Money.symbol(s.cash), tint: XMColor.teal)
                V6MetricBox(title: "投资市值", value: Money.symbol(s.investments), tint: XMColor.purple)
                V6MetricBox(title: "借出应收", value: Money.symbol(s.receivables), tint: XMColor.green)
            }
            Text("信用卡欠款 \(Money.symbol(s.creditDebt)) · 借入应付 \(Money.symbol(s.payables)) · 隐藏账户不计入合计")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func allocationCard(_ s: AssetV6Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "资产配置", trailingText: "\(s.allocations.count) 类资产")
            if s.allocations.isEmpty {
                Text("还没有正资产：记一笔收入或添加投资持仓后，这里会展示资产配置图。")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
            } else {
                GeometryReader { geo in
                    HStack(spacing: 2) {
                        ForEach(s.allocations) { a in
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(Color(xmHex: a.colorHex))
                                .frame(width: max(4, geo.size.width * max(0.02, a.ratio)))
                        }
                    }
                }
                .frame(height: 14)
                .clipShape(Capsule())
                ForEach(s.allocations) { a in
                    V6ProgressRow(title: "\(a.icon) \(a.name)", leading: Money.symbol(a.amount),
                                  trailing: "\(Int((a.ratio * 100).rounded()))%", progress: a.ratio,
                                  tint: Color(xmHex: a.colorHex))
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func accountsCard(_ s: AssetV6Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "账户一览 · 可隐藏资产", trailingText: "\(s.accountLines.count) 个账户")
            if s.accountLines.isEmpty {
                Text("还没有账户，先到「我的 → 账户管理」添加银行卡、信用卡或电子钱包。")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(s.accountLines) { line in
                    HStack(spacing: 10) {
                        Text(line.icon).font(.system(size: 20))
                            .frame(width: 38, height: 38)
                            .background(Color(xmHex: line.colorHex).opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(line.name)
                                    .font(XMFont.rounded(14, weight: .bold))
                                    .foregroundStyle(XMColor.textPrimary)
                                    .lineLimit(1)
                                if line.isCredit { V6Tag(text: "信用卡", color: XMColor.orange) }
                                if line.isHidden { V6Tag(text: "已隐藏", color: XMColor.purple) }
                            }
                            Text(line.kindTitle)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(XMColor.textTertiary)
                        }
                        Spacer(minLength: 4)
                        Text(line.isHidden ? "¥••••" : Money.symbol(line.balance))
                            .font(XMFont.amount(14.5, weight: .bold))
                            .foregroundStyle(line.balance < 0 ? XMColor.red : XMColor.textPrimary)
                        Button {
                            if hiddenIds.contains(line.id) { hiddenIds.remove(line.id) } else { hiddenIds.insert(line.id) }
                            UserDefaults.standard.set(AssetV6Engine.encodeHidden(hiddenIds), forKey: AssetV6Engine.hiddenAccountsKey)
                            Haptics.tap()
                        } label: {
                            Image(systemName: line.isHidden ? "eye.slash.fill" : "eye.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(line.isHidden ? XMColor.purple : XMColor.textSecondary)
                                .frame(width: 32, height: 32)
                                .background(Color.white.opacity(0.58), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(line.isHidden ? "显示账户" : "隐藏账户")
                    }
                    if line.id != s.accountLines.last?.id { Divider().opacity(0.3) }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func creditCardSection(_ s: AssetV6Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "信用卡账单 · 还款提醒", trailingText: s.creditCards.isEmpty ? "暂无信用卡" : "\(s.creditCards.count) 张")
            if s.creditCards.isEmpty {
                Text("把信用卡账户类型设为「信用卡」并填好额度，这里会显示账单日、还款日、最低还款与额度健康度。")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(s.creditCards) { card in
                    let meta = cardMeta[card.accountId] ?? CardMetaV6(statementDay: card.statementDay, dueDay: card.dueDay, aprPercent: 18.25)
                    VStack(alignment: .leading, spacing: 7) {
                        HStack {
                            Text("💳 \(card.name)")
                                .font(XMFont.rounded(14.5, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                            Spacer()
                            V6Tag(text: card.healthLabel, color: card.healthIndex == 0 ? XMColor.green : (card.healthIndex == 1 ? XMColor.orange : XMColor.red))
                        }
                        V6ProgressRow(title: "已用额度", leading: "\(Money.symbol(card.balance)) / \(Money.symbol(card.limit))",
                                      trailing: "可用 \(Money.symbol(card.available))", progress: card.utilization,
                                      tint: card.healthIndex == 2 ? XMColor.red : XMColor.blue)
                        HStack(spacing: 8) {
                            V6MetricBox(title: "还款日", value: card.dueDateKey.suffix(5).description, tint: XMColor.orange)
                            V6MetricBox(title: "最低还款", value: Money.symbol(card.minimumPayment), tint: XMColor.blue)
                            V6MetricBox(title: "预计月息", value: Money.symbol(card.estimatedMonthlyInterest), tint: XMColor.red)
                        }
                        HStack(spacing: 8) {
                            Text("还款日 \(meta.dueDay) 号")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(XMColor.textSecondary)
                            Stepper("", value: Binding(
                                get: { cardMeta[card.accountId]?.dueDay ?? meta.dueDay },
                                set: { newValue in
                                    var m = cardMeta[card.accountId] ?? meta
                                    m.dueDay = min(28, max(1, newValue))
                                    cardMeta[card.accountId] = m
                                    persistCardMeta()
                                }
                            ), in: 1...28)
                            .labelsHidden()
                            Spacer()
                            Text("账单日 \(meta.statementDay) 号 · 年化 \(String(format: "%.2f", meta.aprPercent))%")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(XMColor.textTertiary)
                        }
                    }
                    .padding(11)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.46), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func deadlineCard(_ s: AssetV6Snapshot) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "近期还款 / 扣款日历", trailingText: "\(s.deadlines.count) 项")
            if s.deadlines.isEmpty {
                Text("未来 45 天没有信用卡还款或分期扣款，轻松～")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(s.deadlines) { d in
                    HStack(spacing: 10) {
                        Text(d.icon).font(.system(size: 18))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(d.title)
                                .font(XMFont.rounded(13.5, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                                .lineLimit(1)
                            Text(d.detail)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(XMColor.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 3) {
                            Text(Money.symbol(d.amount))
                                .font(XMFont.amount(13.5, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                            V6Tag(text: d.daysLeft <= 0 ? "今天到期" : (d.daysLeft == 1 ? "明天" : "\(d.daysLeft) 天后"),
                                  color: d.daysLeft <= 3 ? XMColor.red : (d.daysLeft <= 7 ? XMColor.orange : XMColor.blue))
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.46), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func installmentCard(_ s: AssetV6Snapshot) -> some View {
        let quote = AssetV6Engine.installmentQuote(principal: Double(instPrincipal) ?? 0,
                                                   monthlyPayment: Double(instMonthly) ?? 0,
                                                   months: Int(instMonths) ?? 0)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "分期管理 · 真实年化", trailingText: s.installments.isEmpty ? "暂无分期" : "\(s.installments.count) 笔")
            if s.installments.isEmpty {
                Text("添加分期计划后，这里会显示剩余本金、月供与结束月份。下方可直接计算任意分期的真实年化（IRR）。")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(s.installments) { p in
                    V6ProgressRow(title: "\(p.icon) \(p.name) · 剩 \(p.remainingMonths) 期", leading: "月供 \(Money.symbol(p.monthly))",
                                  trailing: "余 \(Money.symbol(p.remainingAmount))", progress: p.progress, tint: XMColor.purple)
                }
            }
            Divider().opacity(0.3)
            Text("分期真实年化计算器（IRR）")
                .font(XMFont.rounded(13.5, weight: .bold))
                .foregroundStyle(XMColor.textPrimary)
            HStack(spacing: 8) {
                HubField(placeholder: "本金", text: $instPrincipal, keyboard: .decimalPad)
                HubField(placeholder: "每期还款", text: $instMonthly, keyboard: .decimalPad)
                HubField(placeholder: "期数", text: $instMonths, keyboard: .numberPad)
            }
            if let q = quote {
                V6InfoBanner(icon: q.isHighCost ? "⚠️" : "🧮",
                             title: "真实年化 \(String(format: "%.2f", q.effectiveAPR))% · 名义 \(String(format: "%.2f", q.nominalAPR))%",
                             message: "总还款 \(Money.symbol(q.totalRepay))，总费用 \(Money.symbol(q.totalFee))，月供 \(Money.symbol(q.monthlyPayment))。\(q.isHighCost ? "年化超过 24%，属于高成本分期，能提前还就提前还。" : "费率在常见范围内，仍建议按时还款。")",
                             color: q.isHighCost ? XMColor.orange : XMColor.teal)
            } else {
                Text("输入本金、每期还款额与期数即可算出真实年化。")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textTertiary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var prepayCard: some View {
        let result = AssetV6Engine.prepayPlan(balance: Double(prepayBalance) ?? 0,
                                              aprPercent: Double(prepayApr) ?? 0,
                                              monthlyPayment: Double(prepayMonthly) ?? 0,
                                              extraMonthly: Double(prepayExtra) ?? 0)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "提前还款模拟 · 房贷 / 信用卡", trailingText: "按月复利测算")
            HStack(spacing: 8) {
                HubField(placeholder: "剩余本金", text: $prepayBalance, keyboard: .decimalPad)
                HubField(placeholder: "年化 %", text: $prepayApr, keyboard: .decimalPad)
            }
            HStack(spacing: 8) {
                HubField(placeholder: "当前月供", text: $prepayMonthly, keyboard: .decimalPad)
                HubField(placeholder: "每月多还", text: $prepayExtra, keyboard: .decimalPad)
            }
            if let r = result {
                HStack(spacing: 8) {
                    V6MetricBox(title: "原本还清", value: "\(r.baselineMonths) 个月", tint: XMColor.textSecondary, caption: "总利息 \(Money.symbol(r.baselineInterest))")
                    V6MetricBox(title: "加码后", value: "\(r.newMonths) 个月", tint: XMColor.blue, caption: "总利息 \(Money.symbol(r.newInterest))")
                    V6MetricBox(title: "省下", value: Money.symbol(r.interestSaved), tint: XMColor.green, caption: "提前 \(r.monthsSaved) 个月")
                }
                V6InfoBanner(icon: "🚀", title: r.monthsSaved > 0 ? "每月多还 \(Money.symbol(Double(prepayExtra) ?? 0))，可提前 \(r.monthsSaved) 个月上岸" : "当前月供刚好覆盖利息",
                             message: "累计少付利息 \(Money.symbol(r.interestSaved))。模拟结果按月复利估算，实际以银行账单为准。",
                             color: XMColor.green)
            } else {
                Text("输入剩余本金、年化、当前月供与每月多还金额，即可看到提前还清月数和省下的利息。")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func persistCardMeta() {
        UserDefaults.standard.set(AssetV6Engine.encodeCardMeta(cardMeta), forKey: AssetV6Engine.cardMetaKey)
    }
}