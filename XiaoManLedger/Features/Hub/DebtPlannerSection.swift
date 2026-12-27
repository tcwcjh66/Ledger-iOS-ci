import SwiftUI

// MARK: - v3.7 债务 2.0：到期提醒 + 雪球 / 雪崩还款规划 + 利率 / 最低还款设置

struct DebtPlannerSection: View {
    @Environment(LedgerStore.self) private var store
    @State private var strategy: DebtStrategy = .snowball
    @State private var budgetText = ""
    @State private var metaDebt: Debt?

    private var now: Date { Date() }
    private var activeBorrow: [Debt] { store.debts.filter { $0.direction == .borrow && !$0.settled } }
    private var totalMin: Double {
        activeBorrow.reduce(0) { sum, d in
            let meta = store.debtMeta(for: d.id)
            return sum + (meta.minimumPayment ?? DebtPlanner.defaultMinimum(d.remaining))
        }
    }
    private var budget: Double { Double(budgetText) ?? totalMin }
    private var plan: DebtPayoffPlan { store.debtPlan(strategy: strategy, monthlyBudget: budget) }
    private var dueSoon: [Debt] { store.debtDueSoon(within: 7) }

    var body: some View {
        VStack(spacing: 12) {
            if !dueSoon.isEmpty { dueCard }
            if !activeBorrow.isEmpty { plannerCard }
        }
        .sheet(item: $metaDebt) { debt in DebtMetaSheet(debt: debt).environment(store) }
    }

    private var dueCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("⏰").font(.system(size: 17))
                Text("还款提醒").font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "\(dueSoon.count) 笔需留意", emoji: "🔔", index: 4)
            }
            ForEach(dueSoon) { d in
                let days = DebtEngine.daysUntilDue(d, now: now) ?? 0
                HStack(spacing: 8) {
                    Text(d.counterparty).font(.system(size: 13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                    Text(Money.symbol(d.remaining)).font(XMFont.amount(13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Spacer()
                    Text(days < 0 ? "已逾期 \(-days) 天" : (days == 0 ? "今天到期" : "\(days) 天后到期"))
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(days < 0 ? .white : XMColor.orange)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(days < 0 ? XMColor.red : XMColor.orange.opacity(0.14), in: Capsule())
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(Color.white.opacity(0.52), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var plannerCard: some View {
        let p = plan
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("🧮").font(.system(size: 18))
                Text("还款规划 2.0").font(XMFont.rounded(16.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "我欠 \(Money.symbol(DebtEngine.total(store.debts, direction: .borrow)))", emoji: "📥", index: 2)
            }
            GlassSegmented(options: [(DebtStrategy.snowball, "⛄️ 雪球法"), (DebtStrategy.avalanche, "🏔️ 雪崩法")], selection: $strategy)
            Text(strategy.subtitle).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            HStack(spacing: 8) {
                HubField(placeholder: "每月可还 \(String(format: "%.0f", totalMin))", text: $budgetText, keyboard: .decimalPad)
                Text("最低 \(Money.symbol(totalMin))").font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
            }
            HStack(spacing: 8) {
                planStat("预计还清", p.months > 0 ? "\(p.months) 个月" : "—", "⏳")
                planStat("预计利息", Money.symbol(p.totalInterest), "💸")
                planStat("总还款", Money.symbol(p.totalPaid), "🏁")
            }
            Text(p.summary)
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(p.feasible ? XMColor.textPrimary : XMColor.orange).lineSpacing(2)
            if !p.order.isEmpty {
                VStack(spacing: 8) {
                    ForEach(Array(p.order.enumerated()), id: \.element.id) { idx, item in
                        HStack(spacing: 9) {
                            Text("\(idx + 1)").font(XMFont.rounded(12, weight: .heavy)).foregroundStyle(.white)
                                .frame(width: 24, height: 24).background(idx == 0 ? XMColor.orange : XMColor.blue, in: Circle())
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.name).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                                Text("余额 \(Money.symbol(item.balance)) · 年化 \(String(format: "%.1f", item.aprPercent))% · 利息 \(Money.symbol(item.interestPaid))")
                                    .font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1).minimumScaleFactor(0.75)
                            }
                            Spacer(minLength: 4)
                            Text(item.payoffMonth > 0 ? "第 \(item.payoffMonth) 月" : "未还完")
                                .font(.system(size: 11, weight: .heavy)).foregroundStyle(item.payoffMonth > 0 ? XMColor.green : XMColor.orange)
                            Button {
                                metaDebt = activeBorrow.first(where: { $0.id == item.id })
                            } label: {
                                Image(systemName: "slider.horizontal.3").font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.blue)
                                    .frame(width: 28, height: 28).background(XMColor.blue.opacity(0.12), in: Circle())
                            }.buttonStyle(.plain)
                            .accessibilityLabel("设置\(item.name)的利率与最低还款")
                        }
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .background(Color.white.opacity(0.52), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
            Text("点右侧滑杆按钮可为每笔债务填年化利率与每月最低还款（留空按余额 5%，最低 ¥20 估算）；没填利率时按 0% 计算。")
                .font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func planStat(_ title: String, _ value: String, _ emoji: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(emoji) \(title)").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            Text(value).font(XMFont.amount(14.5, weight: .heavy)).foregroundStyle(XMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.65)
        }
        .padding(.horizontal, 9).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct DebtMetaSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let debt: Debt
    @State private var aprText = ""
    @State private var minText = ""
    @State private var hasDueDate = false
    @State private var dueDate = Date()
    @State private var loaded = false

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("规划设置 · \(debt.counterparty)").font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        Spacer()
                        GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                    }.padding(.top, 8)
                    Text("未还余额 \(Money.symbol(debt.remaining))").font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    HubField(placeholder: "年化利率 %（可留空 = 0）", text: $aprText, keyboard: .decimalPad)
                    HubField(placeholder: "每月最低还款（可留空自动估算）", text: $minText, keyboard: .decimalPad)
                    Toggle(isOn: $hasDueDate) {
                        Text("设置到期日").font(.system(size: 14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    }.tint(XMColor.blue)
                    if hasDueDate {
                        DatePicker("到期日", selection: $dueDate, displayedComponents: .date)
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                            .padding(12).glassCard(radius: 18)
                    }
                    GlassPrimaryButton("保存规划设置", systemImage: "checkmark.circle.fill") {
                        let apr = min(100, max(0, Double(aprText) ?? 0))
                        let minPay = Double(minText)
                        store.setDebtMeta(id: debt.id, aprPercent: apr, minimumPayment: minPay)
                        store.setDebtDueDate(id: debt.id, dueDateKey: hasDueDate ? DateKey.key(from: dueDate) : nil)
                        store.showToast("已保存「\(debt.counterparty)」的还款规划", style: .success)
                        dismiss()
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 30)
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let meta = store.debtMeta(for: debt.id)
            aprText = meta.aprPercent > 0 ? String(format: "%g", meta.aprPercent) : ""
            minText = meta.minimumPayment.map { String(format: "%g", $0) } ?? ""
            if let key = debt.dueDateKey, DateKey.isValidKey(key) {
                hasDueDate = true
                dueDate = DateKey.date(from: key)
            }
        }
    }
}
