import SwiftUI

// MARK: - v5.0 本地 AI 管家 4.0：聊天式财务管家 + 预算建议 + 下月预测 + 省钱模拟 + 习惯学习

private struct ButlerChatMessage: Identifiable, Equatable {
    let id = UUID()
    let isUser: Bool
    let text: String
}

struct AIFinanceButlerV5View: View {
    @Environment(LedgerStore.self) private var store
    @State private var input = ""
    @State private var messages: [ButlerChatMessage] = [
        ButlerChatMessage(isUser: false, text: "你好，我是小账 AI 管家 4.0 🤖\n我完全离线运行，可以帮你做预算规划、预测下月花销、模拟省钱、发现消费习惯。直接点下面的问题，或者自己问我吧。")
    ]
    @State private var learned: Set<String> = []

    private var advice: ButlerBudgetAdvice { AIFinanceButlerV5.budgetAdvice(data: store.data) }
    private var forecast: ButlerForecast { AIFinanceButlerV5.forecast(data: store.data) }
    private var habits: [ButlerHabitSuggestion] { AIFinanceButlerV5.habitSuggestions(data: store.data) }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 14) {
                        HubHeader("AI 管家 4.0")
                        statusCard
                        chatCard(proxy: proxy)
                        quickPromptCard
                        budgetCard
                        forecastCard
                        habitCard
                    }
                    .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
                }
                .scrollIndicators(.hidden)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var statusCard: some View {
        HStack(spacing: 12) {
            MascotOrb(emoji: "🤖", size: 48, gradientIndex: 0)
            VStack(alignment: .leading, spacing: 3) {
                Text("离线智能 · 数据不出手机").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Text("已分析 \(store.data.transactions.count) 笔账单，越记越懂你").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
            Spacer()
            FunPill(text: "本地", emoji: "🔒", index: 1)
        }
        .padding(14).glassCard(radius: 24)
    }

    private func chatCard(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(messages) { msg in
                HStack {
                    if msg.isUser { Spacer(minLength: 40) }
                    Text(msg.text)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(msg.isUser ? .white : XMColor.textPrimary)
                        .padding(.horizontal, 13).padding(.vertical, 10)
                        .background {
                            if msg.isUser {
                                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(XMColor.heroGradient)
                            } else {
                                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.72))
                            }
                        }
                        .textSelection(.enabled)
                    if !msg.isUser { Spacer(minLength: 30) }
                }
                .id(msg.id)
            }
            Color.clear.frame(height: 1).id("butler-bottom")
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var quickPromptCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "试着问我", trailingText: "点一下直接问")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(AIFinanceButlerV5.quickPrompts.enumerated()), id: \.offset) { idx, prompt in
                        Button {
                            send(prompt)
                        } label: {
                            Text(prompt)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(XMColor.textPrimary)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Color.white.opacity(0.7), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            HStack(spacing: 8) {
                HubField(placeholder: "问问小账：下月能存多少？", text: $input, keyboard: .default)
                GlassIconButton(systemImage: "arrow.up", size: 42, tint: .white) {
                    send(input)
                }
                .background(XMColor.heroGradient, in: Circle())
            }
        }
        .padding(14).glassCard(radius: 24)
    }

    private var budgetCard: some View {
        let a = advice
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "下月预算建议", trailingText: "50 / 30 / 20 法则")
            HStack(spacing: 8) {
                metricBox("建议总预算", Money.symbol(a.suggestedTotal), XMColor.blue)
                metricBox("必要 50%", Money.symbol(a.needsLimit), XMColor.teal)
                metricBox("想要 30%", Money.symbol(a.wantsLimit), XMColor.orange)
            }
            Text(a.reason).font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            if !a.categories.isEmpty {
                ForEach(a.categories.prefix(4)) { c in
                    HStack(spacing: 8) {
                        Text(c.icon).font(.system(size: 16))
                        Text(c.name).font(XMFont.rounded(13.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        Text("\(Money.symbol(c.averageMonthly)) → \(Money.symbol(c.suggested))")
                            .font(XMFont.amount(12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    }
                }
            }
            GlassPrimaryButton("一键应用到下月预算", systemImage: "wand.and.stars", isEnabled: a.suggestedTotal > 0) {
                store.setTotalBudget(a.suggestedTotal)
                for c in a.categories { store.setCategoryBudget(categoryId: c.categoryId, amount: c.suggested) }
                store.showToast("已应用总预算与分类预算 ✅", style: .success)
                Haptics.success()
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var forecastCard: some View {
        let f = forecast
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "下月花销预测", trailingText: f.riskLabel)
            HStack(spacing: 8) {
                metricBox("预计支出", Money.symbol(f.nextMonthExpense), XMColor.blue)
                metricBox("按本月节奏", Money.symbol(f.currentRunRate), XMColor.purple)
                metricBox("预计结余", Money.symbol(f.expectedNet), f.expectedNet >= 0 ? XMColor.green : XMColor.red)
            }
            if store.data.settings.totalBudget > 0 {
                ProgressView(value: min(1, max(0, f.budgetRisk)))
                    .tint(f.budgetRisk > 1 ? XMColor.red : (f.budgetRisk > 0.9 ? XMColor.orange : XMColor.blue))
                Text("预算占用 \(Int((f.budgetRisk * 100).rounded()))% · \(f.advice)")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(f.advice).font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var habitCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "消费习惯学习", trailingText: habits.isEmpty ? "继续记账解锁" : "\(habits.count) 条待学习")
            if habits.isEmpty {
                Text("当同一类备注出现 2 次以上，我会生成自动分类建议，点一下就能让以后记账自动归类。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(habits) { h in
                    HStack(spacing: 10) {
                        Text(h.categoryIcon).font(.system(size: 18))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("「\(h.keyword)」 → \(h.categoryName)").font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Text("出现 \(h.count) 次 · 置信 \(Int((h.confidence * 100).rounded()))% · 例：\(h.sampleNote)")
                                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                        }
                        Spacer()
                        Button {
                            if learned.contains(h.id) { return }
                            store.learnMerchantRule(note: h.keyword, categoryId: h.categoryId)
                            learned.insert(h.id)
                            store.showToast("已学习：\(h.keyword) → \(h.categoryName)", style: .success)
                            Haptics.success()
                        } label: {
                            Text(learned.contains(h.id) ? "已学习" : "学习")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundStyle(learned.contains(h.id) ? XMColor.textSecondary : .white)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(learned.contains(h.id) ? AnyShapeStyle(Color.white.opacity(0.6)) : AnyShapeStyle(XMColor.heroGradient), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func metricBox(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            Text(value).font(XMFont.amount(14, weight: .bold)).foregroundStyle(color).minimumScaleFactor(0.6).lineLimit(1)
        }
        .padding(9).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func send(_ raw: String) {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        messages.append(ButlerChatMessage(isUser: true, text: q))
        let reply = AIFinanceButlerV5.answer(question: q, data: store.data)
        messages.append(ButlerChatMessage(isUser: false, text: reply))
        input = ""
        Haptics.tap()
    }
}