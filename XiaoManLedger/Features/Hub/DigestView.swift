import SwiftUI

// MARK: - 周报与对比：本周 7 天柱状、月度环比、异常消费提醒、分类预算建议

struct DigestView: View {
    @Environment(LedgerStore.self) private var store

    var body: some View {
        let now = Date()
        let week = DigestEngine.weekStats(now: now, txs: store.data.transactions)
        let ym = DateKey.currentYM(now: now)
        let cmp = DigestEngine.monthCompare(ym: ym, txs: store.data.transactions)
        let anomalies = DigestEngine.anomalies(ym: ym, data: store.data, now: now)
        let suggestions = DigestEngine.budgetSuggestions(data: store.data, now: now)
        let insight = DigestEngine.weekInsight(now: now, txs: store.data.transactions)
        let persona = PersonalityEngine.analyze(txs: store.data.transactions, categories: store.data.categories)
        let monthTxs = store.data.transactions.filter { DateKey.ym(fromDayKey: $0.date) == ym }
        let mood = moodSummary(for: ym)
        let surprise = FunContent.monthlySurprise(ym: ym)

        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("周报与对比")
                    weekCard(week, insight: insight)
                    personalityStrip(persona)
                    monthlyFunCard(surprise, topMood: mood.top, moodCounts: mood.counts, decorated: monthTxs.filter { store.decoration($0.id) != nil }.count, total: monthTxs.count)
                    compareCard(cmp)
                    if !anomalies.isEmpty { anomalyCard(anomalies) }
                    suggestionCard(suggestions)
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func moodSummary(for ym: String) -> (top: String?, counts: [String: Int]) {
        var counts: [String: Int] = [:]
        for tx in store.data.transactions where DateKey.ym(fromDayKey: tx.date) == ym {
            if let m = store.decoration(tx.id)?.mood, !m.isEmpty {
                counts[m, default: 0] += 1
            }
        }
        return (counts.max(by: { $0.value < $1.value })?.key, counts)
    }

    private func personalityStrip(_ p: SpendingPersona) -> some View {
        NavigationLink(value: AppRoute.personality) {
            HStack(spacing: 12) {
                Text(p.emoji).font(.system(size: 32))
                    .frame(width: 52, height: 52)
                    .background(XMColor.funGradients[p.gradientIndex % XMColor.funGradients.count].opacity(0.55), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("我的消费人格 · \(p.title)").font(XMFont.rounded(16, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                    Text(p.subtitle).font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.textTertiary)
            }
            .padding(13).frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 24, tint: XMColor.lilac.opacity(0.10), interactive: true)
        }
        .buttonStyle(PressableGlassStyle(radius: 24))
    }

    private func monthlyFunCard(_ surprise: String, topMood: String?, moodCounts: [String: Int], decorated: Int, total: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                MascotOrb(emoji: "🐳", size: 36, gradientIndex: 4)
                Text("本月趣味小结").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "已装饰 \(decorated)/\(max(total, decorated)) 笔", emoji: "🎨", index: 5)
            }
            HStack(alignment: .top, spacing: 8) {
                Text("🎁").font(.system(size: 18))
                VStack(alignment: .leading, spacing: 2) {
                    Text("月度小彩蛋").font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.blue)
                    Text(surprise).font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
                }
            }
            .padding(11).frame(maxWidth: .infinity, alignment: .leading)
            .background(XMColor.lemon.opacity(0.16), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            if let topMood, let emoji = topMood.first.map(String.init) {
                let cnt = moodCounts[topMood] ?? 0
                HStack(spacing: 6) {
                    Text("本月最常心情").font(.system(size: 12.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                    Text("\(emoji) \(DecorationCatalog.moodName(topMood)) × \(cnt)").font(XMFont.rounded(14, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                    Spacer()
                }
                .padding(.horizontal, 4)
            } else {
                Text("给账单贴上贴纸和心情，月底这里会出现你的「本月最常心情」。").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func weekCard(_ w: WeekStats, insight: Insight) -> some View {
        let maxDay = max(1, w.dailyExpense.max() ?? 1)
        let labels = ["一", "二", "三", "四", "五", "六", "日"]
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                MascotOrb(emoji: "📅", size: 40, gradientIndex: 1)
                VStack(alignment: .leading, spacing: 1) {
                    Text("本周小结").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("\(DateKey.dayLabel(w.startKey)) – \(DateKey.dayLabel(w.endKey))").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
                Spacer()
                FunPill(text: "\(w.count) 笔", emoji: "✏️", index: 2)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(Money.symbol(w.expense)).font(XMFont.amount(30, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                if w.prevWeekExpense > 0 {
                    let up = w.deltaRatio > 0
                    Text("\(up ? "↑" : "↓") \(Int((abs(w.deltaRatio) * 100).rounded()))% 较上周")
                        .font(XMFont.rounded(12.5, weight: .bold))
                        .foregroundStyle(up ? XMColor.orange : XMColor.green)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background((up ? XMColor.orange : XMColor.green).opacity(0.14), in: Capsule())
                }
            }
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(0..<7, id: \.self) { i in
                    VStack(spacing: 5) {
                        Text(w.dailyExpense[i] > 0 ? Money.compact(w.dailyExpense[i]) : " ")
                            .font(.system(size: 9.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary).lineLimit(1)
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(XMColor.funGradients[i % XMColor.funGradients.count])
                            .frame(height: max(8, CGFloat(w.dailyExpense[i] / maxDay) * 70))
                        Text(labels[i]).font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 2)
            HStack(alignment: .top, spacing: 6) {
                Text(insight.icon)
                Text(insight.text).font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            }
            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(XMColor.mint.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 26)
    }

    private func compareCard(_ c: MonthCompare) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("⚖️").font(.system(size: 18))
                Text("月度环比").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("\(DateKey.month(of: c.prevYM))月 → \(DateKey.month(of: c.ym))月").font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            }
            compareRow(title: "支出", cur: c.expense, prev: c.prevExpense, delta: c.expenseDelta, upIsGood: false, index: 2)
            Divider().overlay(XMColor.separator)
            compareRow(title: "收入", cur: c.income, prev: c.prevIncome, delta: c.incomeDelta, upIsGood: true, index: 1)
            Text("本月 \(c.count) 笔 · 上月 \(c.prevCount) 笔")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 26)
    }

    private func compareRow(title: String, cur: Double, prev: Double, delta: Double, upIsGood: Bool, index: Int) -> some View {
        let hasPrev = prev > 0
        let up = delta > 0
        let good = upIsGood ? up : !up
        return HStack(spacing: 10) {
            Text(title).font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary).frame(width: 38, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(Money.symbol(cur)).font(XMFont.amount(20, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                Text("上月 \(Money.symbol(prev))").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
            Spacer()
            if hasPrev {
                Text("\(up ? "▲" : "▼") \(Int((abs(delta) * 100).rounded()))%")
                    .font(XMFont.rounded(13, weight: .heavy))
                    .foregroundStyle(XMColor.textPrimary)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(XMColor.funGradients[(good ? 1 : 2) + (index % 2)].opacity(0.65), in: Capsule())
            } else {
                Text("上月无记录").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            }
        }
    }

    private func anomalyCard(_ list: [Insight]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🚨").font(.system(size: 18))
                Text("消费小警铃").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "\(list.count) 条提醒", emoji: "🔔", index: 4)
            }
            ForEach(Array(list.enumerated()), id: \.offset) { pair in
                let item = pair.element
                HStack(alignment: .top, spacing: 8) {
                    Text(item.icon)
                    Text(item.text).font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
                }
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(XMColor.peach.opacity(0.16), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 26)
    }

    private func suggestionCard(_ list: [BudgetSuggestion]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🎯").font(.system(size: 18))
                Text("分类预算建议").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("按过去 3 个月月均推算").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
            if list.isEmpty {
                Text("再记一两个月，就能根据你的消费习惯给出分类预算建议啦。")
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(Array(list.enumerated()), id: \.offset) { pair in
                    let idx = pair.offset
                    let s = pair.element
                    HStack(spacing: 12) {
                        Text(s.icon).font(.system(size: 20))
                            .frame(width: 40, height: 40)
                            .background(XMColor.funGradients[idx % XMColor.funGradients.count].opacity(0.55), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(s.name) · 建议 \(Money.symbol(s.suggested))/月")
                                .font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Text(s.reason).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
                        }
                        Spacer(minLength: 4)
                        let existing = store.category(s.categoryId)?.budget ?? 0
                        if abs(existing - s.suggested) > 0.5 {
                            CandyButton(title: "采用", emoji: "✨", index: idx) {
                                store.setCategoryBudget(categoryId: s.categoryId, amount: s.suggested)
                                store.showToast("已把「\(s.name)」月预算设为 \(Money.symbol(s.suggested))", style: .success)
                            }
                        } else {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(XMColor.green).font(.system(size: 20))
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 26)
    }
}
