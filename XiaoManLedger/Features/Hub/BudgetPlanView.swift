import SwiftUI

// MARK: - v3.6 预算 3.0：年度 / 季度 / 家庭共同月预算 + 分类年度上限

struct BudgetPlanView: View {
    @Environment(LedgerStore.self) private var store
    @State private var tick = Date()
    @State private var year = 2026
    @State private var annualText = ""
    @State private var quarterTexts: [String] = ["", "", "", ""]
    @State private var commonText = ""
    @State private var catTexts: [String: String] = [:]
    @State private var didLoad = false

    private var plan: BudgetPlan { store.budgetPlan }
    private var yearProgress: BudgetPeriodProgress { BudgetPlanEngine.yearProgress(plan: plan, data: store.data, now: tick) }
    private var quarterProgress: BudgetPeriodProgress { BudgetPlanEngine.quarterProgress(plan: plan, data: store.data, now: tick) }
    private var monthProgress: BudgetPeriodProgress { BudgetPlanEngine.monthProgress(plan: plan, data: store.data, now: tick) }
    private var categoryProgress: [BudgetCategoryProgress] { BudgetPlanEngine.categoryProgress(plan: plan, data: store.data, now: tick) }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("预算 4.0")
                    heroCard
                    progressGrid
                    BudgetV38Card()
                    editorCard
                    categoryCard
                    Text("预算只保存在本机 BudgetPlan.json；月预算优先采用家庭共同月预算，其次沿用「月度总预算」。")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
                        .padding(.horizontal, 4)
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if !didLoad { load(); didLoad = true }
            tick = Date()
        }
    }

    private func load() {
        year = plan.year
        annualText = plan.annualTotal > 0 ? String(format: "%g", plan.annualTotal) : ""
        quarterTexts = (1...4).map { q in
            let key = "\(plan.year)-Q\(q)"
            return plan.quarterly[key].map { String(format: "%g", $0) } ?? ""
        }
        commonText = plan.commonMonthly > 0 ? String(format: "%g", plan.commonMonthly) : ""
        catTexts = plan.categoryAnnual.reduce(into: [String: String]()) { acc, pair in
            acc[pair.key] = String(format: "%g", pair.value)
        }
    }

    private var heroCard: some View {
        let p = yearProgress
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(plan.year) 年度预算进度").font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                Spacer()
                FunPill(text: "年度 · 季度 · 月", emoji: "🧮", index: 1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Money.symbol(p.spent)).font(XMFont.amount(32, weight: .heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                Text("/ \(p.budget > 0 ? Money.symbol(p.budget) : "未设预算")").font(XMFont.rounded(13, weight: .semibold)).foregroundStyle(.white.opacity(0.86)).lineLimit(1)
            }
            TrackBar(progress: p.ratio, tint: .white, height: 8)
            HStack {
                Text(p.budget > 0 ? (p.isOver ? "已超出 \(Money.symbol(p.spent - p.budget))" : "还剩 \(Money.symbol(p.remaining))") : "先设置一个年度总预算")
                    .font(.system(size: 12.5, weight: .bold)).foregroundStyle(.white)
                Spacer()
                Text("按当前节奏预计全年 \(Money.symbol(p.projected))").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(.white.opacity(0.88))
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 1))
    }

    private var progressGrid: some View {
        HStack(spacing: 10) {
            periodCard("📅", quarterProgress)
            periodCard("🏠", monthProgress)
        }
    }

    private func periodCard(_ emoji: String, _ p: BudgetPeriodProgress) -> some View {
        let tint: Color = p.isOver ? XMColor.red : XMColor.blue
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Text(emoji).font(.system(size: 15))
                Text(p.title).font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.75)
            }
            Text(p.spent > 0 ? Money.symbol(p.spent) : "¥0.00").font(XMFont.amount(19, weight: .heavy)).foregroundStyle(XMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.65)
            Text(p.budget > 0 ? "/ \(Money.symbol(p.budget))" : "未设预算").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary).lineLimit(1)
            TrackBar(progress: p.ratio, tint: tint, height: 6)
            Text(p.budget <= 0 ? "去下方设置" : (p.isOver ? "超出 \(Money.symbol(p.spent - p.budget))" : "剩 \(Money.symbol(p.remaining)) · \(p.ratio * 100 >= 0 ? String(format: "%.0f%%", p.ratio * 100) : "0%")"))
                .font(.system(size: 10.5, weight: .bold)).foregroundStyle(p.isOver ? XMColor.red : XMColor.textSecondary).lineLimit(1)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }

    private var editorCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("✏️ 编辑预算方案").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Button("按过去 12 个月推荐") {
                    let suggested = BudgetPlanEngine.suggestedAnnual(data: store.data, now: tick)
                    if suggested > 0 { annualText = String(format: "%g", suggested) } else { store.showToast("过去 12 个月还没有足够支出记录", style: .info) }
                }.font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.blue)
            }
            HStack(spacing: 8) {
                Button("－") { changeYear(-1) }.font(.system(size: 17, weight: .heavy)).foregroundStyle(XMColor.blue).frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.6), in: Circle())
                Text("\(year) 年").font(XMFont.rounded(16, weight: .heavy)).foregroundStyle(XMColor.textPrimary).frame(minWidth: 76)
                Button("＋") { changeYear(1) }.font(.system(size: 17, weight: .heavy)).foregroundStyle(XMColor.blue).frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.6), in: Circle())
                Spacer()
                Text("年度预算").font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
            }
            HubField(placeholder: "年度总预算（元）", text: $annualText, keyboard: .decimalPad)
            Text("季度预算（留空 = 年度预算 ÷ 4）").font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(0..<4, id: \.self) { i in
                    HStack(spacing: 5) {
                        Text("Q\(i + 1)").font(.system(size: 12, weight: .heavy)).foregroundStyle(XMColor.blue).frame(width: 24)
                        HubField(placeholder: "0", text: Binding(get: { quarterTexts[i] }, set: { quarterTexts[i] = $0 }), keyboard: .decimalPad)
                    }
                }
            }
            Text("家庭共同月预算（0 = 沿用月度总预算）").font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
            HubField(placeholder: "例如 5000", text: $commonText, keyboard: .decimalPad)
            GlassPrimaryButton("保存预算方案", systemImage: "checkmark", tint: XMColor.blue) { save() }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var categoryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("🏷️ 分类年度上限").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Menu {
                    ForEach(store.expenseCategories) { c in
                        Button("\(c.icon) \(c.name)") {
                            if catTexts[c.id] == nil { catTexts[c.id] = "1000" }
                        }
                    }
                } label: {
                    Text("＋ 添加分类")
                        .font(XMFont.rounded(12, weight: .bold)).foregroundStyle(XMColor.blue)
                        .padding(.horizontal, 10).padding(.vertical, 6).background(Color.white.opacity(0.65), in: Capsule())
                }
            }
            if catTexts.isEmpty {
                Text("给最容易超支的分类设置一个年度上限，比如「餐饮 ¥12,000 / 年」。保存后会显示已用比例。")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            } else {
                ForEach(Array(catTexts.keys.sorted().enumerated()), id: \.offset) { _, cid in
                    let cat = store.data.category(cid)
                    let prog = categoryProgress.first { $0.categoryId == cid }
                    VStack(spacing: 6) {
                        HStack(spacing: 8) {
                            Text(cat?.icon ?? "✨").font(.system(size: 18))
                            Text(cat?.name ?? "未分类").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Spacer()
                            if let prog, prog.budget > 0 {
                                Text("已用 \(Money.symbol(prog.spent)) / \(Money.symbol(prog.budget))")
                                    .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(prog.isOver ? XMColor.red : XMColor.textSecondary).lineLimit(1)
                            }
                            Button { catTexts.removeValue(forKey: cid) } label: {
                                Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(XMColor.textTertiary)
                            }.buttonStyle(.plain)
                        }
                        HStack(spacing: 6) {
                            Text("年度上限").font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                            HubField(placeholder: "0", text: Binding(get: { catTexts[cid] ?? "" }, set: { catTexts[cid] = $0 }), keyboard: .decimalPad)
                        }
                        if let prog, prog.budget > 0 {
                            TrackBar(progress: prog.ratio, tint: prog.isOver ? XMColor.red : XMColor.blue, height: 6)
                        }
                    }
                    .padding(10).background(Color.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func changeYear(_ delta: Int) {
        year = max(2000, min(2200, year + delta))
        quarterTexts = ["", "", "", ""]
    }

    private func save() {
        var q: [String: Double] = [:]
        for i in 0..<4 {
            let txt = quarterTexts[i].trimmingCharacters(in: .whitespaces)
            if let v = Double(txt), v > 0 { q["\(year)-Q\(i + 1)"] = Money.round2(v) }
        }
        var cat: [String: Double] = [:]
        for (cid, txt) in catTexts {
            if let v = Double(txt.trimmingCharacters(in: .whitespaces)), v > 0 { cat[cid] = Money.round2(v) }
        }
        let newPlan = BudgetPlan(year: year, annualTotal: Double(annualText.trimmingCharacters(in: .whitespaces)) ?? 0,
                                 quarterly: q, categoryAnnual: cat,
                                 commonMonthly: Double(commonText.trimmingCharacters(in: .whitespaces)) ?? 0, updatedAt: Date())
        if let err = store.saveBudgetPlan(newPlan) { store.showToast(err, style: .warning); return }
        tick = Date()
        didLoad = false
        load()
        didLoad = true
    }
}
