import SwiftUI

// MARK: - v3.4 预算 2.0：50-30-20 自动分配 + 信封预算 + 上月结余滚动 + 调拨建议

struct BudgetV2View: View {
    @Environment(LedgerStore.self) private var store
    @AppStorage("xm.budget.income") private var incomeText = ""

    private var income: Double { Double(incomeText) ?? 0 }
    private var allocation: BudgetAllocation { EnvelopeBudgetEngine.allocate(income: income) }
    private var envelopes: [BudgetEnvelope] { store.envelopes() }
    private var hints: [String] { EnvelopeBudgetEngine.rebalanceHints(envelopes: envelopes) }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("预算 2.0")
                    summaryCard
                    allocationCard
                    envelopeSection
                    hintSection
                    howCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { store.rolloverEnvelopesIfNeeded(now: Date()) }
    }

    private var summaryCard: some View {
        let totalBudget = EnvelopeBudgetEngine.totalBudget(envelopes: envelopes)
        let totalAvail = EnvelopeBudgetEngine.totalAvailable(envelopes: envelopes)
        let overCount = envelopes.filter(\.isOver).count
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("本月信封总览").font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                Spacer()
                FunPill(text: "\(envelopes.count) 个信封", emoji: "💌", index: 0)
            }
            RollingNumberText(value: max(0, totalAvail), font: XMFont.amount(40, weight: .heavy), color: .white)
                .minimumScaleFactor(0.6).lineLimit(1)
            Text(overCount > 0 ? "还有 \(Money.symbol(totalAvail)) 可用 · \(overCount) 个信封超支了，看下面的调拨建议" : "预算合计 \(Money.symbol(totalBudget)) · 含上月滚存结余，全部都在掌控中")
                .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.94)).lineSpacing(2)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    private var allocationCard: some View {
        let a = allocation
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🧮").font(.system(size: 18))
                Text("50-30-20 自动分配").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "月收入", emoji: "💼", index: 2)
            }
            HubField(placeholder: "输入月收入（税后到手），比如 5000", text: $incomeText, keyboard: .decimalPad)
            if a.income > 0 {
                HStack(spacing: 8) {
                    allocBox("必要开支 · 50%", a.needs, XMColor.blue, "🏠")
                    allocBox("想要开支 · 30%", a.wants, XMColor.peach, "🍰")
                    allocBox("储蓄投资 · 20%", a.savings, XMColor.mint, "🌱")
                }
                let needsBudget = envelopes.filter { EnvelopeBudgetEngine.bucket(for: $0.name) == "need" }.reduce(0) { $0 + $1.budget }
                let wantsBudget = envelopes.filter { EnvelopeBudgetEngine.bucket(for: $0.name) == "want" }.reduce(0) { $0 + $1.budget }
                Text("当前分类预算：必要类 \(Money.symbol(needsBudget))、想要类 \(Money.symbol(wantsBudget))。" + (needsBudget > a.needs ? "必要开支已超出建议的 \(Money.symbol(needsBudget - a.needs))，可以优先压缩。" : "结构基本合理，记得每月先存下 \(Money.symbol(a.savings)) 再花。"))
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            } else {
                Text("输入月收入后，自动算出必要开支 / 想要开支 / 储蓄投资三份额度，再对照下面的分类信封做调整。")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func allocBox(_ title: String, _ value: Double, _ color: Color, _ emoji: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(emoji) \(title)").font(.system(size: 10.5, weight: .bold)).foregroundStyle(XMColor.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
            Text(Money.symbol(value)).font(XMFont.amount(15, weight: .heavy)).foregroundStyle(XMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 8).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var envelopeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "信封预算", trailingText: envelopes.isEmpty ? "去分类里设预算" : "上月结余自动滚存")
            if envelopes.isEmpty {
                EmptyStateView(icon: "💌", title: "还没有分类信封", message: "到「分类管理」给餐饮、交通、娱乐设个月预算，就会变成一个个信封；月底没花完的钱会自动滚进下个月。")
            } else {
                ForEach(envelopes) { e in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Text(e.icon).font(.system(size: 20))
                                .frame(width: 40, height: 40)
                                .background(Color(xmHex: e.colorHex).opacity(0.2), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.name).font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                Text("预算 \(Money.symbol(e.budget))" + (e.carryIn != 0 ? " · 滚存 \(Money.symbol(e.carryIn))" : "") + " · 已花 \(Money.symbol(e.spent))")
                                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1).minimumScaleFactor(0.75)
                            }
                            Spacer(minLength: 4)
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(Money.symbol(e.available)).font(XMFont.amount(15, weight: .heavy)).foregroundStyle(e.isOver ? XMColor.red : XMColor.green)
                                Text(e.isOver ? "超支 \(Money.symbol(e.overspend))" : "可用").font(.system(size: 10.5, weight: .bold)).foregroundStyle(e.isOver ? XMColor.red : XMColor.textTertiary)
                            }
                        }
                        TrackBar(progress: min(1, e.progress), tint: e.isOver ? XMColor.red : Color(xmHex: e.colorHex), height: 8)
                        if e.isOver {
                            Text("已花占预算 \(Int(e.progress * 100))%，建议从有结余的信封调一点过来，或者后面几天先停用这个信封。")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.orange)
                        }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
                }
                GlassSecondaryButton("重置滚存结余（本月重新开始）", systemImage: "arrow.counterclockwise") {
                    store.resetEnvelopeCarry()
                    Haptics.soft()
                    store.showToast("已清空滚存结余", style: .info)
                }
            }
        }
    }

    private var hintSection: some View {
        Group {
            if !hints.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "调拨建议", trailingText: "超支不用慌")
                    ForEach(Array(hints.enumerated()), id: \.offset) { pair in
                        HStack(alignment: .top, spacing: 10) {
                            Text("💡").font(.system(size: 17))
                            Text(pair.element).font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textPrimary).lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
                    }
                }
            }
        }
    }

    private var howCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("🐳").font(.system(size: 22))
            Text("信封预算的好处是「每笔钱都有名字」：餐饮信封见底时，你会先犹豫一下再下单。50-30-20 是通用参考比例，学生党可以按自己的固定支出微调，比如必要 60%、想要 20%、储蓄 20%。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }
}