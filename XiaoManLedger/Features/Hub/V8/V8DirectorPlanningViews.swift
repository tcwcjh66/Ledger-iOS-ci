import SwiftUI
import UIKit

// MARK: - 3. 真本地 AI 财务总监

struct V8DirectorView: View {
    @Environment(LedgerStore.self) private var store
    @State private var question = ""
    @State private var answer: DirectorAnswerV8? = nil
    @State private var isAsking = false
    @State private var availability: DirectorAvailabilityV8 = AIFinanceDirectorV8.availability()

    private let prompts = ["看看我这个月的财务情况", "本月预算还剩多少？", "本月最大分类是什么？", "我的储蓄率健康吗？", "最近有哪些大额支出？", "帮我做长期规划"]

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("AI 财务总监")
                    heroCard
                    quickPrompts
                    askCard
                    if let answer { answerCard(answer) }
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { availability = AIFinanceDirectorV8.availability() }
        .task {
            if answer == nil { await ask("看看我这个月的财务情况") }
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🤖", size: 48, gradientIndex: 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text("端侧 AI 财务总监")
                        .font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(.white)
                    Text(availability.title)
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            Text("所有问题都在本机计算；回答下方附带原始账单证据，可点回核对。不会把账本上传到任何服务器。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).heroBlue(radius: 28)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("v8.director.hero")
    }

    private var quickPrompts: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(prompts, id: \.self) { p in
                    Button {
                        Task { await ask(p) }
                    } label: {
                        Text(p).font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.blue)
                            .padding(.horizontal, 12).frame(height: 40)
                            .background(Color.white.opacity(0.58), in: Capsule())
                            .overlay(Capsule().strokeBorder(XMColor.blue.opacity(0.2), lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("v8.director.prompt.\(p)")
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private var askCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            V8SectionTitle(text: "问财务总监", icon: "💬")
            HStack(spacing: 8) {
                TextField("例如：这个月餐饮花了多少？", text: $question)
                    .font(.system(size: 13.5, weight: .medium))
                    .padding(.horizontal, 12).frame(height: 46)
                    .background(Color.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .onSubmit { Task { await ask(question) } }
                    .accessibilityIdentifier("v8.director.question")
                V75ChipButton(title: isAsking ? "思考中" : "提问", systemImage: "sparkles", accessibilityID: "v8.director.ask") {
                    Task { await ask(question) }
                }
                .disabled(isAsking)
            }
            if isAsking {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在读取本机账本并整理证据…").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.director.askCard")
    }

    private func answerCard(_ item: DirectorAnswerV8) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                V8Pill(text: item.engine == .appleOnDevice ? "Apple 端侧模型" : "本地规则引擎",
                       tint: item.engine == .appleOnDevice ? XMColor.purple : XMColor.blue)
                Spacer(minLength: 0)
                Text("置信度 \(Int((item.confidence * 100).rounded()))%")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            }
            Text(item.answer).font(.system(size: 14, weight: .medium)).foregroundStyle(XMColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true).lineSpacing(3)
                .accessibilityIdentifier("v8.director.answer")
            if !item.evidence.isEmpty {
                Divider().opacity(0.45)
                Text("引用账单（\(item.evidence.count) 条）")
                    .font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                ForEach(item.evidence) { e in
                    HStack(alignment: .top, spacing: 8) {
                        Text("•").foregroundStyle(XMColor.blue).font(.system(size: 14, weight: .heavy))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(e.date) · \(e.kind) \(Money.symbol(e.amount)) · \(e.categoryName)")
                                .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                            Text(e.note.isEmpty ? "无备注" : e.note)
                                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 2)
                }
            }
            if !item.followUps.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(item.followUps, id: \.self) { follow in
                            V75ChipButton(title: follow, tint: XMColor.purple) {
                                Task { await ask(follow) }
                            }
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                V75ChipButton(title: "复制回答", systemImage: "doc.on.doc", accessibilityID: "v8.director.copy") {
                    UIPasteboard.general.string = AIFinanceDirectorV8.shareText(item)
                    store.showToast("财务总监回答已复制", style: .success)
                }
                V75ChipButton(title: "重新生成", systemImage: "arrow.clockwise", tint: XMColor.orange, accessibilityID: "v8.director.retry") {
                    Task { await ask(item.question) }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
        .accessibilityIdentifier("v8.director.answerCard")
    }

    private func ask(_ raw: String) async {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalQ = q.isEmpty ? "看看我这个月的财务情况" : q
        let snapshot = store.data
        isAsking = true
        question = ""
        let result = await AIFinanceDirectorV8.ask(question: finalQ, data: snapshot, now: Date())
        answer = result
        isAsking = false
    }
}

// MARK: - 5. 长期财务规划与仿真引擎

struct V8PlanningView: View {
    @Environment(LedgerStore.self) private var store
    @State private var input = PlanningInputV8()
    @State private var scenarioIndex = 0
    @State private var months = 60
    @State private var mcResult: MonteCarloResultV8? = nil
    @State private var isRunningMC = false
    @State private var didLoad = false

    private let scenarios = ScenarioV8.presets

    private var scenario: ScenarioV8 { scenarios[min(scenarioIndex, scenarios.count - 1)] }
    private var simulation: PlanningSimulationV8 {
        SimulationEngineV8.simulate(input: input, scenario: scenario, months: months, startYear: 2027)
    }
    private var debtItems: [DebtItemV8] {
        store.data.accounts.compactMap { acc in
            let b = LedgerMath.accountBalance(acc, in: store.data.transactions)
            guard b < -0.01 else { return nil }
            let balance = -b
            return DebtItemV8(id: acc.id, name: acc.name, balance: balance, annualRate: 0.12,
                              minimumPayment: max(50, Money.round2(balance * 0.05)))
        }
    }
    private var insurance: InsuranceGapV8 { InsuranceGapEngineV8.analyze(input: input) }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("长期财务规划")
                    heroCard
                    inputCard
                    scenarioCard
                    projectionCard
                    fireCard
                    debtCard
                    insuranceCard
                    monteCarloCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if !didLoad {
                didLoad = true
                input = PlanningInputV8.from(data: store.data)
                runMonteCarlo()
            }
        }
    }

    private var heroCard: some View {
        let sim = simulation
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🧭", size: 46, gradientIndex: 4)
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(months) 个月后净资产 \(Money.compact(sim.finalNetWorth))")
                        .font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(.white)
                    Text("情景：\(scenario.name) · 月结余 \(Money.symbol(input.monthlySurplus))")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.88))
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                heroCell("期末资产", Money.compact(sim.finalAssets))
                heroCell("期末负债", Money.compact(sim.finalDebt))
                heroCell("储蓄率", "\(Int((sim.savingsRate * 100).rounded()))%")
            }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).heroBlue(radius: 28)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("v8.planning.hero")
    }

    private func heroCell(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(XMFont.rounded(16, weight: .heavy)).foregroundStyle(.white)
            Text(title).font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white.opacity(0.82))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8).padding(.vertical, 7)
        .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                V8SectionTitle(text: "规划起点", icon: "📌")
                Spacer(minLength: 0)
                V75ChipButton(title: "从账本重算", systemImage: "arrow.clockwise", accessibilityID: "v8.planning.reload") {
                    input = PlanningInputV8.from(data: store.data)
                    runMonteCarlo()
                }
            }
            V8KeyValueRow(label: "流动资产 / 负债", value: "\(Money.symbol(input.liquidAssets)) / \(Money.symbol(input.liabilities))")
            V8KeyValueRow(label: "近 6 月月均收入 / 支出", value: "\(Money.symbol(input.monthlyIncome)) / \(Money.symbol(input.monthlyExpense))")
            HStack(spacing: 10) {
                Stepper("当前年龄 \(input.currentAge)", value: $input.currentAge, in: 18...75)
                    .font(.system(size: 12.5, weight: .semibold))
                Stepper("退休 \(input.retirementAge)", value: $input.retirementAge, in: 45...85)
                    .font(.system(size: 12.5, weight: .semibold))
            }
            HStack(spacing: 8) {
                Stepper("月收入", value: $input.monthlyIncome, in: 0...200_000, step: 500)
                    .font(.system(size: 12, weight: .semibold))
                Stepper("月支出", value: $input.monthlyExpense, in: 0...200_000, step: 500)
                    .font(.system(size: 12, weight: .semibold))
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.planning.input")
    }

    private var scenarioCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            V8SectionTitle(text: "情景模拟", icon: "🎬")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(scenarios.enumerated()), id: \.offset) { idx, s in
                        Button {
                            scenarioIndex = idx
                            runMonteCarlo()
                        } label: {
                            HStack(spacing: 5) {
                                Text(s.icon).font(.system(size: 12))
                                Text(s.name).font(.system(size: 12, weight: .bold))
                            }
                            .foregroundStyle(scenarioIndex == idx ? .white : XMColor.blue)
                            .padding(.horizontal, 12).frame(height: 40)
                            .background(scenarioIndex == idx ? XMColor.blue : Color.white.opacity(0.56), in: Capsule())
                            .overlay(Capsule().strokeBorder(XMColor.blue.opacity(0.2), lineWidth: 0.8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("v8.planning.scenario.\(s.id)")
                    }
                }
            }
            HStack(spacing: 8) {
                ForEach([12, 24, 36, 60], id: \.self) { m in
                    Button {
                        months = m
                        runMonteCarlo()
                    } label: {
                        Text("\(m) 个月").font(.system(size: 12, weight: .bold))
                            .foregroundStyle(months == m ? XMColor.blue : XMColor.textSecondary)
                            .padding(.horizontal, 11).frame(height: 36)
                            .background(months == m ? Color.white.opacity(0.85) : Color.white.opacity(0.4), in: Capsule())
                    }.buttonStyle(.plain)
                    .accessibilityIdentifier("v8.planning.months.\(m)")
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.planning.scenarios")
    }

    private var projectionCard: some View {
        let sim = simulation
        return VStack(alignment: .leading, spacing: 10) {
            V8SectionTitle(text: "逐年推演", icon: "📈")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(sim.projections) { p in
                        VStack(alignment: .leading, spacing: 5) {
                            Text("\(p.year)").font(XMFont.rounded(13, weight: .heavy)).foregroundStyle(XMColor.blue)
                            Text("净资产").font(.system(size: 10, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                            Text(Money.compact(p.netWorth)).font(XMFont.rounded(16, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                            Text("资产 \(Money.compact(p.assets))").font(.system(size: 10, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                            Text("负债 \(Money.compact(p.debt))").font(.system(size: 10, weight: .medium)).foregroundStyle(XMColor.orange)
                        }
                        .padding(11).frame(width: 122, alignment: .leading)
                        .background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            V8KeyValueRow(label: "累计收入 / 支出", value: "\(Money.compact(sim.totalIncome)) / \(Money.compact(sim.totalExpense))")
            V8KeyValueRow(label: "期末净资产", value: Money.symbol(sim.finalNetWorth),
                          tint: sim.finalNetWorth >= 0 ? XMColor.green : XMColor.orange)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.planning.projection")
    }

    private var fireCard: some View {
        let sim = simulation
        let ageAtFire = sim.fireMonth.map { input.currentAge + $0 / 12 }
        return VStack(alignment: .leading, spacing: 8) {
            V8SectionTitle(text: "FIRE 进度", icon: "🔥")
            V8KeyValueRow(label: "FIRE 目标（年支出 × 25）", value: Money.symbol(input.fireNumber))
            if let year = sim.fireYear, let age = ageAtFire {
                V8KeyValueRow(label: "预计达成", value: "\(year) 年 · \(age) 岁", tint: XMColor.green)
                Text("按「\(scenario.name)」情景，约 \(sim.fireMonth ?? 0) 个月后达到财务独立目标。")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                V8KeyValueRow(label: "预计达成", value: "\(months) 个月内未达标", tint: XMColor.orange)
                Text("可尝试选择「加薪 20%」情景，或降低最大支出分类，看看 FIRE 目标能否提前。")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.planning.fire")
    }

    private var debtCard: some View {
        let budget = max(input.monthlyDebtPayment, debtItems.reduce(0) { $0 + $1.minimumPayment }, 100)
        let avalanche = DebtOptimizerV8.plan(debts: debtItems, monthlyBudget: budget, strategy: .avalanche)
        let snowball = DebtOptimizerV8.plan(debts: debtItems, monthlyBudget: budget, strategy: .snowball)
        return VStack(alignment: .leading, spacing: 9) {
            V8SectionTitle(text: "债务优化（雪崩 vs 雪球）", icon: "❄️")
            if debtItems.isEmpty {
                Text("当前没有负余额账户。若之后使用信用卡分期或消费贷，可在这里比较两种还款策略。")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                V8KeyValueRow(label: "月还款预算", value: Money.symbol(budget))
                V8KeyValueRow(label: avalanche.strategyName, value: "\(avalanche.totalMonths) 月 · 利息 \(Money.symbol(avalanche.totalInterest))",
                              tint: XMColor.green)
                V8KeyValueRow(label: snowball.strategyName, value: "\(snowball.totalMonths) 月 · 利息 \(Money.symbol(snowball.totalInterest))",
                              tint: XMColor.blue)
                let saved = Money.round2(abs(avalanche.totalInterest - snowball.totalInterest))
                Text("两策略利息差 ¥\(Money.plain(saved))；先按高利率排序还款通常更省利息。")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.planning.debt")
    }

    private var insuranceCard: some View {
        let gap = insurance
        return VStack(alignment: .leading, spacing: 8) {
            V8SectionTitle(text: "保障与应急金缺口", icon: "🛡️")
            V8KeyValueRow(label: "建议寿险 / 重疾保额", value: Money.symbol(gap.recommendedLifeCover))
            V8KeyValueRow(label: "6 个月应急金目标", value: Money.symbol(gap.recommendedEmergencyFund))
            V8KeyValueRow(label: "应急金缺口", value: Money.symbol(gap.emergencyFundGap),
                          tint: gap.emergencyFundGap > 0 ? XMColor.orange : XMColor.green)
            Text(gap.note).font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.planning.insurance")
    }

    private var monteCarloCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                V8SectionTitle(text: "Monte Carlo 压力测试", icon: "🎲")
                Spacer(minLength: 0)
                V75ChipButton(title: isRunningMC ? "计算中" : "重跑 300 路径", systemImage: "dice", tint: XMColor.purple,
                              accessibilityID: "v8.planning.mc") {
                    runMonteCarlo()
                }.disabled(isRunningMC)
            }
            if let mc = mcResult {
                V8KeyValueRow(label: "达标概率", value: "\(Int((mc.successProbability * 100).rounded()))%",
                              tint: mc.successProbability >= 0.7 ? XMColor.green : XMColor.orange)
                V8KeyValueRow(label: "目标净资产", value: Money.symbol(mc.target))
                V8KeyValueRow(label: "中位数 P50", value: Money.symbol(mc.p50))
                V8KeyValueRow(label: "悲观 P10 / 乐观 P90", value: "\(Money.compact(mc.p10)) / \(Money.compact(mc.p90))")
                Text("以年化波动率 12% 模拟 \(mc.paths) 条路径、\(mc.months) 个月；概率仅作规划参考，不构成投资建议。")
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("点击右上角运行随机仿真，查看达标概率与 P10/P50/P90 区间。")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.planning.mcCard")
    }

    private func runMonteCarlo() {
        isRunningMC = true
        mcResult = MonteCarloV8.simulate(input: input, scenario: scenario, months: months, paths: 300)
        isRunningMC = false
    }
}