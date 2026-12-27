import SwiftUI

// MARK: - v3.7 订阅 2.0：价格历史 / 年度账单日历 / 下次扣款倒计时 / 家庭分摊

struct SubscriptionPlusSection: View {
    @Environment(LedgerStore.self) private var store
    @State private var people = 2
    @State private var selectedSubID = ""

    private var now: Date { Date() }
    private var subs: [SubscriptionItem] {
        SubscriptionEngine.subscriptions(from: store.recurring, categories: store.categories, accounts: store.accounts)
    }
    private var histories: [SubscriptionHistory] {
        Array(SubscriptionIntelligence.histories(txs: store.data.transactions, now: now).prefix(4))
    }
    private var year: Int { DateKey.calendar.component(.year, from: now) }
    private var bill: SubscriptionAnnualBill {
        SubscriptionIntelligence.annualBill(year: year, subscriptions: subs, txs: store.data.transactions, now: now)
    }

    var body: some View {
        VStack(spacing: 14) {
            annualBillCard
            historyCard
            countdownCard
            splitCard
        }
    }

    // MARK: 年度账单

    private var annualBillCard: some View {
        let b = bill
        let maxTotal = max(1, b.months.map(\.total).max() ?? 1)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("📅").font(.system(size: 18))
                Text("\(String(year)) 年度订阅账单").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "合计 \(Money.symbol(b.total))", emoji: "🧾", index: 3)
            }
            HStack(spacing: 8) {
                miniStat("已发生", Money.symbol(b.paidTotal), "✅")
                miniStat("待扣款", Money.symbol(b.projectedTotal), "⏳")
                miniStat("月均", Money.symbol(b.averageMonthly), "📊")
            }
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(b.months) { m in
                    VStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(m.total > 0 ? AnyShapeStyle(XMColor.blue.opacity(m.paid > 0 && m.projected == 0 ? 0.85 : 0.38)) : AnyShapeStyle(Color.white.opacity(0.35)))
                            .frame(height: max(4, CGFloat(m.total / maxTotal) * 46))
                        Text("\(m.month)")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(XMColor.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 4)
            Text(subs.isEmpty ? "在「周期记账」里添加会员、房租等固定支出，就能看到全年账单预测。" : "深色 = 已实际扣款，浅色 = 按当前订阅金额预测；当前年度峰值月：\(b.peakMonth.map { "\($0) 月" } ?? "—")。")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func miniStat(_ title: String, _ value: String, _ emoji: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(emoji) \(title)").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            Text(value).font(XMFont.amount(13.5, weight: .heavy)).foregroundStyle(XMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.65)
        }
        .padding(.horizontal, 9).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: 价格历史

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "订阅价格历史", trailingText: histories.isEmpty ? "暂无波动记录" : "跟踪 \(histories.count) 项")
            if histories.isEmpty {
                Text("同一个商户连续记两笔以上，就能生成价格时间线；涨价 ≥5% 会高亮提示。")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            } else {
                VStack(spacing: 10) {
                    ForEach(histories) { h in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(h.title).font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                                if h.isPriceUp {
                                    Text("涨价").font(.system(size: 9.5, weight: .heavy)).foregroundStyle(XMColor.orange)
                                        .padding(.horizontal, 6).padding(.vertical, 2).background(XMColor.orange.opacity(0.14), in: Capsule())
                                }
                                Spacer()
                                Text(h.summary).font(.system(size: 11.5, weight: .bold)).foregroundStyle(h.isPriceUp ? XMColor.orange : XMColor.textSecondary).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            HStack(alignment: .bottom, spacing: 4) {
                                ForEach(Array(h.points.suffix(12).enumerated()), id: \.offset) { _, p in
                                    let maxA = max(1, h.highest)
                                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                                        .fill(p.amount >= maxA ? XMColor.orange.opacity(0.85) : XMColor.blue.opacity(0.55))
                                        .frame(width: 14, height: max(6, CGFloat(p.amount / maxA) * 32))
                                }
                                Spacer()
                                Text("\(h.points.count) 笔 · 均价 \(Money.symbol(h.average))").font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                            }
                        }
                        .padding(11).background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    // MARK: 下次扣款

    private var countdownCard: some View {
        let sorted = subs.sorted { SubscriptionIntelligence.daysUntilNextCharge(day: $0.day, now: now) < SubscriptionIntelligence.daysUntilNextCharge(day: $1.day, now: now) }
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "下次扣款倒计时", trailingText: "最多 6 项")
            if sorted.isEmpty {
                Text("还没有周期扣款项目。").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(Array(sorted.prefix(6))) { item in
                    let days = SubscriptionIntelligence.daysUntilNextCharge(day: item.day, now: now)
                    let dateKey = SubscriptionIntelligence.nextChargeDate(day: item.day, now: now)
                    HStack(spacing: 10) {
                        Text(item.icon).font(.system(size: 18)).frame(width: 36, height: 36)
                            .background(XMColor.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name).font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                            Text("\(dateKey) · \(item.accountName)").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                        }
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(Money.symbol(item.amount)).font(XMFont.amount(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Text(days == 0 ? "今天扣款" : "\(days) 天后").font(.system(size: 10.5, weight: .heavy))
                                .foregroundStyle(days <= 2 ? XMColor.orange : XMColor.blue)
                        }
                    }
                    .padding(9).background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    // MARK: 家庭分摊

    private var splitCard: some View {
        let selected = subs.first(where: { $0.id == selectedSubID }) ?? subs.first
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("👨‍👩‍👧").font(.system(size: 18))
                Text("订阅家庭分摊").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "\(people) 人", emoji: "🧮", index: 2)
            }
            if let item = selected {
                HStack(spacing: 8) {
                    Menu {
                        ForEach(subs) { s in
                            Button { selectedSubID = s.id } label: { Text("\(s.icon) \(s.name) · \(Money.symbol(s.amount))") }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text("\(item.icon) \(item.name)").font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                            Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                        }
                        .padding(.horizontal, 11).padding(.vertical, 8)
                        .background(Color.white.opacity(0.6), in: Capsule())
                    }
                    Spacer()
                    Button { people = max(1, people - 1) } label: {
                        Image(systemName: "minus").font(.system(size: 12, weight: .heavy)).foregroundStyle(XMColor.blue)
                            .frame(width: 30, height: 30).background(XMColor.blue.opacity(0.12), in: Circle())
                    }.buttonStyle(.plain)
                    Text("\(people)").font(XMFont.amount(15, weight: .heavy)).foregroundStyle(XMColor.textPrimary).frame(width: 22)
                    Button { people = min(12, people + 1) } label: {
                        Image(systemName: "plus").font(.system(size: 12, weight: .heavy)).foregroundStyle(XMColor.blue)
                            .frame(width: 30, height: 30).background(XMColor.blue.opacity(0.12), in: Circle())
                    }.buttonStyle(.plain)
                }
                let r = SubscriptionIntelligence.split(item, people: people)
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("每人每月").font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                        Text(Money.symbol(r.perPerson)).font(XMFont.amount(24, weight: .heavy)).foregroundStyle(XMColor.green)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("全家合计").font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                        Text(Money.symbol(r.total)).font(XMFont.amount(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    }
                }
                .padding(11).background(XMColor.green.opacity(0.09), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                Text("添加周期记账后，可按 1–12 人计算每人每月应付，家庭 AA 更方便。")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }
}
