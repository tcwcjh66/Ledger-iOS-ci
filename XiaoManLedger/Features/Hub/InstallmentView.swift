import SwiftUI

// MARK: - 分期与订阅：固定月支出总览 / 订阅清单 / 分期计划（还一期自动记账）

struct InstallmentView: View {
    @Environment(LedgerStore.self) private var store
    @State private var showAdd = false
    @State private var guideItem: SubscriptionItem?
    @State private var priceAlerts: [String: String] = [:]
    @State private var detected: [DetectedSubscription] = []
    private let priceKey = "xm.sub.lastAmounts"

    private var subs: [SubscriptionItem] {
        SubscriptionEngine.subscriptions(from: store.recurring, categories: store.categories, accounts: store.accounts)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("分期与订阅") {
                        GlassIconButton(systemImage: "plus", size: 38, tint: XMColor.blue) { showAdd = true }
                    }
                    summaryCard
                    subscriptionInsightCard
                    SubscriptionPlusSection()
                    subscriptionSection
                    detectedSection
                    installmentSection
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showAdd) { AddInstallmentSheet().environment(store) }
        .sheet(item: $guideItem) { SubscriptionGuideSheet(item: $0) }
        .onAppear { trackPriceChanges(); refreshDetected() }
    }

    private func refreshDetected() {
        detected = SubscriptionDetector.detect(txs: store.data.transactions, categories: store.categories, existing: store.recurring, now: Date())
    }

    private var monthlyIncome: Double {
        let ym = DateKey.currentYM()
        return store.data.transactions.filter { $0.type == .income && $0.ym == ym }.reduce(0) { $0 + $1.amount }
    }

    private func addDetected(_ item: DetectedSubscription) {
        let catId = store.expenseCategories.contains { $0.id == item.categoryId } ? item.categoryId : (store.expenseCategories.first(where: { $0.id == "other" })?.id ?? store.expenseCategories.first?.id ?? "")
        let accId = store.spendableAccounts.contains { $0.id == item.accountId } ? item.accountId : (store.spendableAccounts.first?.id ?? "")
        if let err = store.saveRecurring(id: nil, type: .expense, amount: item.amount, categoryId: catId, accountId: accId, day: item.day, note: item.title, enabled: true) {
            store.showToast(err, style: .warning)
        } else {
            Haptics.success()
            refreshDetected()
        }
    }

    private var detectedSection: some View {
        Group {
            if !detected.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader(title: "订阅体检 · 自动发现", trailingText: "\(detected.filter { !$0.alreadyTracked }.count) 条待确认")
                    ForEach(detected) { item in
                        HStack(spacing: 12) {
                            Text("🔎").font(.system(size: 19))
                                .frame(width: 40, height: 40)
                                .background(XMColor.mint.opacity(0.24), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                                Text("约每 \(item.day) 日 · 近 \(item.occurrences) 次 · 置信度 \(Int(item.confidence * 100))% · 月均 \(Money.symbol(item.amount))")
                                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1).minimumScaleFactor(0.75)
                            }
                            Spacer(minLength: 4)
                            if item.alreadyTracked {
                                Text("已跟踪").font(.system(size: 11, weight: .heavy)).foregroundStyle(XMColor.green)
                                    .padding(.horizontal, 9).padding(.vertical, 5).background(XMColor.green.opacity(0.14), in: Capsule())
                            } else {
                                Button { addDetected(item) } label: {
                                    Text("加入周期").font(.system(size: 11.5, weight: .heavy)).foregroundStyle(.white)
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .background(XMColor.blue, in: Capsule())
                                }.buttonStyle(.plain)
                            }
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
                    }
                    Text("小鲸鱼从历史流水里找出了这些「金额相近、每月一次、连续 ≥3 次」的扣款；确认后点「加入周期」，下次扣款前就会自动记进账单。")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
                }
            }
        }
    }

    private func trackPriceChanges() {
        let old = UserDefaults.standard.dictionary(forKey: priceKey) as? [String: Double] ?? [:]
        var alerts: [String: String] = [:]
        var current: [String: Double] = [:]
        for item in subs {
            current[item.id] = item.amount
            if let prev = old[item.id], abs(prev - item.amount) > 0.001 {
                let up = item.amount > prev
                alerts[item.id] = "\(up ? "涨价" : "降价")：\(Money.symbol(prev)) → \(Money.symbol(item.amount))（\(up ? "+" : "−")\(Money.symbol(abs(item.amount - prev)))）"
            }
        }
        priceAlerts = alerts
        UserDefaults.standard.set(current, forKey: priceKey)
    }

    private var subscriptionInsightCard: some View {
        let yearly = SubscriptionEngine.subscriptionAnnualTotal(subs)
        let daily = SubscriptionEngine.subscriptionDailyAverage(subs)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🔔").font(.system(size: 18))
                Text("订阅管家").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "年度 \(Money.symbol(yearly))", emoji: "📅", index: 3)
            }
            HStack(spacing: 10) {
                insightPill("年度订阅成本", Money.symbol(yearly), "📅")
                insightPill("日均成本", Money.symbol(daily), "☕️")
                insightPill("下次扣款最近", nextChargeText, "⏰")
            }
            let score = SubscriptionDetector.healthScore(items: subs, monthlyIncome: monthlyIncome)
            HStack(spacing: 8) {
                Text("💚").font(.system(size: 16))
                VStack(alignment: .leading, spacing: 3) {
                    Text("订阅健康分 \(score) · \(SubscriptionDetector.healthLabel(score: score))")
                        .font(.system(size: 12.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    TrackBar(progress: Double(score) / 100.0, tint: score >= 85 ? XMColor.green : (score >= 65 ? XMColor.blue : XMColor.orange), height: 6)
                    if monthlyIncome <= 0 {
                        Text("本月还没记收入，录入一笔收入后健康分会按「订阅占月收入」计算。").font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                    }
                }
            }
            if subs.isEmpty {
                Text("在「周期记账」里添加会员、话费、房租等固定支出后，这里会汇总年度成本并给出取消 / 降级建议。")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            } else if priceAlerts.isEmpty {
                Text("暂未发现价格变动。之后如果周期记账里的金额调高了，这里会自动出现「涨价提醒」。")
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            } else {
                ForEach(subs.filter { priceAlerts[$0.id] != nil }) { item in
                    HStack(spacing: 6) {
                        Text(item.icon).font(.system(size: 15))
                        Text("\(item.name) · \(priceAlerts[item.id] ?? "")").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.orange).lineLimit(1).minimumScaleFactor(0.75)
                    }
                }
            }
            Text("点订阅右侧「指南」可以查看取消自动续费 / 降级的本地步骤建议。")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var nextChargeText: String {
        guard let soon = subs.min(by: { SubscriptionEngine.daysUntilCharge(day: $0.day, now: Date()) < SubscriptionEngine.daysUntilCharge(day: $1.day, now: Date()) }) else { return "—" }
        let d = SubscriptionEngine.daysUntilCharge(day: soon.day, now: Date())
        return d == 0 ? "今天" : "\(d) 天后"
    }

    private func insightPill(_ title: String, _ value: String, _ emoji: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(emoji) \(title)").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary).lineLimit(1).minimumScaleFactor(0.75)
            Text(value).font(XMFont.amount(14, weight: .heavy)).foregroundStyle(XMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.65)
        }
        .padding(.horizontal, 9).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var summaryCard: some View {
        let subTotal = SubscriptionEngine.subscriptionMonthlyTotal(subs)
        let instTotal = SubscriptionEngine.installmentMonthlyTotal(store.installments)
        let total = SubscriptionEngine.fixedMonthlyTotal(subscriptions: subs, plans: store.installments)
        let remaining = SubscriptionEngine.installmentRemainingTotal(store.installments)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🧾", size: 46, gradientIndex: 5)
                VStack(alignment: .leading, spacing: 1) {
                    Text("每月固定支出").font(XMFont.rounded(13, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                    Text(Money.symbol(total)).font(XMFont.amount(32, weight: .heavy)).foregroundStyle(.white)
                    Text("订阅 \(Money.symbol(subTotal)) + 分期 \(Money.symbol(instTotal))")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.9))
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                pill("订阅 / 月", Money.symbol(subTotal), "🔔")
                pill("分期 / 月", Money.symbol(instTotal), "💳")
                pill("分期未还", Money.symbol(remaining), "📉")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.assetGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.20), radius: 16, y: 8)
    }

    private func pill(_ title: String, _ value: String, _ emoji: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(emoji) \(title)").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.88))
            Text(value).font(XMFont.amount(13.5, weight: .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.65)
        }
        .padding(.horizontal, 8).padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var subscriptionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "订阅与固定支出", trailingText: "来自周期记账 · \(subs.count) 项")
            if subs.isEmpty {
                EmptyStateView(icon: "🔔", title: "还没有订阅", message: "在「周期记账」里添加话费、会员、房租等支出规则，这里会自动汇总成订阅清单并提前提醒。")
            } else {
                VStack(spacing: 0) {
                    ForEach(subs) { item in
                        HStack(spacing: 12) {
                            Text(item.icon).font(.system(size: 20))
                                .frame(width: 40, height: 40)
                                .background(XMColor.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(XMFont.rounded(15.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                                Text("每月 \(item.day) 日 · \(item.accountName) · 还有 \(SubscriptionEngine.daysUntilCharge(day: item.day, now: Date())) 天").font(.system(size: 12)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            VStack(alignment: .trailing, spacing: 3) {
                                Text(Money.symbol(item.amount)).font(XMFont.amount(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                if priceAlerts[item.id] != nil {
                                    Text("价格有变").font(.system(size: 9.5, weight: .heavy)).foregroundStyle(XMColor.orange)
                                        .padding(.horizontal, 6).padding(.vertical, 2).background(XMColor.orange.opacity(0.14), in: Capsule())
                                }
                            }
                            Button {
                                guideItem = item
                                Haptics.tap()
                            } label: {
                                Text("指南").font(.system(size: 11, weight: .heavy)).foregroundStyle(XMColor.blue)
                                    .padding(.horizontal, 8).padding(.vertical, 6)
                                    .background(XMColor.blue.opacity(0.12), in: Capsule())
                            }.buttonStyle(.plain)
                            .accessibilityLabel("查看\(item.name)取消订阅指南")
                        }
                        .padding(.vertical, 10)
                        if item.id != subs.last?.id { Divider().overlay(XMColor.separator) }
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 4)
                .glassCard(radius: 24)
            }
        }
    }

    private var installmentSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "分期计划", trailingText: "\(store.installments.filter { !$0.isFinished }.count) 笔进行中")
            if store.installments.isEmpty {
                EmptyStateView(icon: "💳", title: "还没有分期", message: "把花呗、信用卡分期加进来，每还一期点一下「还一期」自动记一笔支出。", actionTitle: "添加分期") { showAdd = true }
            } else {
                VStack(spacing: 10) {
                    ForEach(store.installments) { plan in installmentCard(plan) }
                }
            }
        }
    }

    private func installmentCard(_ p: InstallmentPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(p.icon).font(.system(size: 22))
                    .frame(width: 44, height: 44)
                    .background(XMColor.lilac.opacity(0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(p.name).font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        if p.isFinished { FunPill(text: "已还清", emoji: "🎉", index: 1) }
                    }
                    Text("总额 \(Money.symbol(p.total)) · \(p.months) 期 · 每期 \(Money.symbol(p.monthly))")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    Text("\(min(p.paidMonths, p.months))/\(p.months) 期").font(XMFont.amount(14, weight: .bold)).foregroundStyle(XMColor.blue)
                    Text("余 \(Money.symbol(p.remainingAmount))").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                }
            }
            TrackBar(progress: p.progress, tint: p.isFinished ? XMColor.green : XMColor.blue, height: 7)
            HStack {
                Text(p.isFinished ? "全部还完，太棒啦 🎉" : "预计 \(p.endYM) 还完 · 下次 \(DateKey.month(of: p.endYM)) 前")
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                Spacer()
                if !p.isFinished {
                    CandyButton(title: "还一期", emoji: "💸", index: 1) {
                        if let err = store.payInstallment(id: p.id) { store.showToast(err, style: .warning) }
                    }
                }
                Button {
                    store.deleteInstallment(id: p.id)
                } label: {
                    Image(systemName: "trash").font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.textTertiary).frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }
}

struct AddInstallmentSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var totalText = ""
    @State private var months = 12
    @State private var startYM = DateKey.currentYM()
    @State private var accountId = ""
    @State private var categoryId = "shopping"

    private var previewMonthly: Double {
        let t = Double(totalText) ?? 0
        return months > 0 ? Money.round2(t / Double(months)) : 0
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("记一笔分期").font(XMFont.rounded(22, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                    }.padding(.top, 8)
                    HubField(placeholder: "名称，比如「新手机 12 期」", text: $name)
                    HubField(placeholder: "本金总额（元）", text: $totalText, keyboard: .decimalPad)
                    HStack {
                        Text("期数").font(.system(size: 14, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        Picker("期数", selection: $months) {
                            ForEach([3, 6, 9, 12, 18, 24, 36], id: \.self) { m in Text("\(m) 期").tag(m) }
                        }.pickerStyle(.menu).tint(XMColor.blue)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    if previewMonthly > 0 {
                        Text("每期约 \(Money.symbol(previewMonthly)) · 从 \(startYM) 开始")
                            .font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.blue)
                    }
                    Text("扣款账户").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(store.spendableAccounts) { a in
                                chip(title: "\(a.icon) \(a.name)", selected: accountId == a.id) { accountId = a.id }
                            }
                        }
                    }
                    Text("分类").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(store.expenseCategories) { c in
                                chip(title: "\(c.icon) \(c.name)", selected: categoryId == c.id) { categoryId = c.id }
                            }
                        }
                    }
                    GlassPrimaryButton("保存分期", systemImage: "checkmark.circle.fill",
                                       isEnabled: !name.trimmingCharacters(in: .whitespaces).isEmpty && (Double(totalText) ?? 0) > 0 && !accountId.isEmpty) {
                        if let err = store.addInstallment(name: name, total: Double(totalText) ?? 0, months: months, startYM: startYM, accountId: accountId, categoryId: categoryId) {
                            store.showToast(err, style: .warning)
                        } else { dismiss() }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 30)
            }
        }
        .onAppear {
            if accountId.isEmpty { accountId = store.settings.lastAccountId ?? store.spendableAccounts.first?.id ?? "" }
        }
    }

    private func chip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(XMFont.rounded(13, weight: .bold))
                .foregroundStyle(selected ? .white : XMColor.textSecondary)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(selected ? AnyShapeStyle(XMColor.heroGradient) : AnyShapeStyle(Color.white.opacity(0.55)), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}


// MARK: - 订阅取消 / 降级指南

struct SubscriptionGuideSheet: View {
    @Environment(\.dismiss) private var dismiss
    let item: SubscriptionItem

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("\(item.icon) \(item.name)").font(XMFont.rounded(21, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                    }
                    HStack(spacing: 8) {
                        FunPill(text: "每月 \(Money.symbol(item.amount))", emoji: "💸", index: 2)
                        FunPill(text: "每年 \(Money.symbol(Money.round2(item.amount * 12)))", emoji: "📅", index: 3)
                        FunPill(text: "每月 \(item.day) 日扣款", emoji: "⏰", index: 0)
                    }
                    ForEach(Array(SubscriptionEngine.cancelGuide(for: item).enumerated()), id: \.offset) { pair in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(pair.offset + 1)").font(.system(size: 12, weight: .heavy)).foregroundStyle(.white)
                                .frame(width: 24, height: 24).background(XMColor.blue, in: Circle())
                            Text(pair.element).font(.system(size: 13.5, weight: .medium)).foregroundStyle(XMColor.textPrimary).lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(radius: 18)
                    }
                    Text("以上为本地整理的通用步骤，具体入口以各 App / 平台当前版本为准；Ledger 不会替你操作任何第三方账号。")
                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                }
                .padding(20).padding(.top, 8).padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
        }
    }
}
