import SwiftUI

// MARK: - v3.6 自动规则 2.0：可视化规则编辑 + 退款自动配对 + 订阅涨价提醒

struct RulesCenterView: View {
    @Environment(LedgerStore.self) private var store
    @State private var showEditor = false
    @State private var editing: AutomationRule?
    @State private var tick = Date()

    private var refunds: [RefundMatch] { store.refundMatches() }
    private var priceAlerts: [PriceWatchAlert] { store.priceWatchAlerts() }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("自动规则 3.0") {
                        Button { editing = nil; showEditor = true } label: {
                            Text("＋ 新规则").font(XMFont.rounded(13, weight: .bold)).foregroundStyle(.white)
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .background(XMColor.heroGradient, in: Capsule())
                        }.buttonStyle(.plain)
                    }
                    introCard
                    rulesSection
                    RuleSandboxV38Card()
                    if !refunds.isEmpty { refundSection }
                    if !priceAlerts.isEmpty { priceSection }
                    if refunds.isEmpty && priceAlerts.isEmpty {
                        HStack(spacing: 10) {
                            Text("🛡️").font(.system(size: 24))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("暂时没有待处理的退款 / 涨价").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                Text("记一笔退款收入，或同一商户连续两笔涨价 ≥5%，这里会自动提醒你。")
                                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
                            }
                            Spacer()
                        }
                        .padding(14).glassCard(radius: 24)
                    }
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showEditor) { AutomationRuleEditor(rule: editing) }
        .onAppear { tick = Date() }
    }

    private var introCard: some View {
        let enabled = store.automationRules.filter(\.enabled).count
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("🧠").font(.system(size: 22))
                Text("规则会在保存支出 / 导入账单时自动执行").font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(.white)
                Spacer()
            }
            Text("共 \(store.automationRules.count) 条规则 · \(enabled) 条启用")
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
            Text("例：备注包含「瑞幸」→ 分类改成「咖啡」+ 追加 #咖啡；金额 0–30 元 → 账户改成「零钱」。多条规则按列表顺序叠加，同一动作取第一条。")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.9)).lineSpacing(2)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 1))
    }

    private var rulesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "我的规则", trailingText: store.automationRules.isEmpty ? "还没有规则" : "保存支出时自动生效")
            if store.automationRules.isEmpty {
                EmptyStateView(icon: "🧩", title: "把重复操作交给规则",
                               message: "建一条「商户包含 瑞幸 → 分类 咖啡 + #咖啡」的规则，下次记账就不用再手动改分类。",
                               actionTitle: "新建第一条规则") { editing = nil; showEditor = true }
            } else {
                ForEach(store.automationRules) { rule in
                    ruleRow(rule)
                }
            }
        }
    }

    private func ruleRow(_ rule: AutomationRule) -> some View {
        let cat = rule.actionCategoryId.flatMap { store.data.category($0) }
        let acc = rule.actionAccountId.flatMap { id in store.accounts.first { $0.id == id } }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(rule.field.icon).font(.system(size: 19)).frame(width: 38, height: 38)
                    .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(rule.name).font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                    Text(matchDescription(rule)).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
                }
                Spacer()
                Toggle("", isOn: Binding(get: { rule.enabled }, set: { store.toggleAutomationRule(id: rule.id, enabled: $0) }))
                    .labelsHidden().tint(XMColor.blue)
            }
            HStack(spacing: 6) {
                if let cat { chip("🏷️ \(cat.name)", color: XMColor.blue) }
                if let acc { chip("💳 \(acc.name)", color: XMColor.mint) }
                if let tag = rule.actionTag { chip("#\(tag)", color: XMColor.lilac) }
                Spacer()
                Button("↑") { store.moveAutomationRule(id: rule.id, direction: -1) }
                    .font(.system(size: 12, weight: .heavy)).foregroundStyle(XMColor.blue)
                Button("↓") { store.moveAutomationRule(id: rule.id, direction: 1) }
                    .font(.system(size: 12, weight: .heavy)).foregroundStyle(XMColor.blue)
                Button("编辑") { editing = rule; showEditor = true }
                    .font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.blue)
                Button("删除") { store.deleteAutomationRule(id: rule.id) }
                    .font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.red)
            }
        }
        .padding(12).glassCard(radius: 22).opacity(rule.enabled ? 1 : 0.62)
    }

    private func matchDescription(_ r: AutomationRule) -> String {
        var parts: [String] = []
        switch r.field {
        case .merchant: parts.append("备注含「\(r.keyword)」")
        case .category: parts.append("分类 = \(store.data.category(r.keyword)?.name ?? r.keyword)")
        case .account: parts.append("账户 = \(store.accounts.first { $0.id == r.keyword }?.name ?? r.keyword)")
        case .amountRange: break
        }
        if r.minAmount > 0 || r.maxAmount > 0 {
            let lo = r.minAmount > 0 ? Money.symbol(r.minAmount) : "不限"
            let hi = r.maxAmount > 0 ? Money.symbol(r.maxAmount) : "不限"
            parts.append("金额 \(lo) – \(hi)")
        }
        return parts.isEmpty ? "匹配所有支出" : parts.joined(separator: "，且")
    }

    private func chip(_ text: String, color: Color) -> some View {
        Text(text).font(.system(size: 10.5, weight: .bold)).foregroundStyle(color)
            .padding(.horizontal, 8).padding(.vertical, 4).background(color.opacity(0.12), in: Capsule())
    }

    private var refundSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "疑似退款配对", trailingText: "\(refunds.count) 笔待确认")
            ForEach(refunds) { m in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Text("↩️").font(.system(size: 20)).frame(width: 38, height: 38)
                            .background(XMColor.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(Money.symbol(m.expense.amount)) · \(m.expense.note.isEmpty ? "支出" : m.expense.note)")
                                .font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                            Text("对应退款：\(m.refund.date)「\(m.refund.note)」")
                                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                        }
                        Spacer()
                    }
                    HStack {
                        Text(m.reason + " · 置信度 \(Int(m.confidence * 100))%")
                            .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                        Spacer()
                        GlassSecondaryButton("标记已退款", systemImage: "checkmark.circle", tint: XMColor.green) {
                            _ = store.applyRefundMatch(expenseId: m.expense.id, refundId: m.refund.id)
                        }
                    }
                }
                .padding(12).glassCard(radius: 22)
            }
        }
    }

    private var priceSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "订阅 / 定期扣款涨价", trailingText: "\(priceAlerts.count) 条提醒")
            ForEach(priceAlerts) { a in
                HStack(spacing: 10) {
                    Text("📈").font(.system(size: 21)).frame(width: 40, height: 40)
                        .background(XMColor.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.merchantKey).font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        Text("\(Money.symbol(a.previous)) → \(Money.symbol(a.latest))（+\(String(format: "%.1f", a.deltaPercent))%）")
                            .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.orange)
                        Text("\(a.previousDate) → \(a.latestDate) · 去订阅页看看要不要取消或换套餐")
                            .font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                    }
                    Spacer()
                    NavigationLink(value: HubDestination.installments) {
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary).frame(width: 24, height: 30)
                    }.buttonStyle(.plain)
                }
                .padding(12).glassCard(radius: 22)
            }
        }
    }
}

struct AutomationRuleEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(LedgerStore.self) private var store
    let rule: AutomationRule?

    @State private var name = ""
    @State private var field: RuleMatchField = .merchant
    @State private var keyword = ""
    @State private var minText = ""
    @State private var maxText = ""
    @State private var actionCategoryId: String?
    @State private var actionAccountId: String?
    @State private var actionTag = ""
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground()
                ScrollView {
                    VStack(spacing: 12) {
                        card {
                            Text("规则名称").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            HubField(placeholder: "例如 瑞幸咖啡自动归类", text: $name)
                            Text("匹配方式").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            GlassSegmented(options: RuleMatchField.allCases.map { ($0, $0.title) }, selection: $field)
                        }
                        card {
                            if field != .amountRange {
                                Text(field == .merchant ? "备注关键词" : (field == .category ? "选择分类" : "选择账户"))
                                    .font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                                if field == .merchant {
                                    HubField(placeholder: "例如 瑞幸 / 星巴克", text: $keyword)
                                } else if field == .category {
                                    Menu {
                                        ForEach(store.expenseCategories) { c in
                                            Button("\(c.icon) \(c.name)") { keyword = c.id }
                                        }
                                    } label: {
                                        menuRow(title: keyword.isEmpty ? "选择分类" : (store.data.category(keyword)?.name ?? keyword))
                                    }
                                } else {
                                    Menu {
                                        ForEach(store.spendableAccounts) { a in
                                            Button(a.name) { keyword = a.id }
                                        }
                                    } label: {
                                        menuRow(title: keyword.isEmpty ? "选择账户" : (store.accounts.first { $0.id == keyword }?.name ?? keyword))
                                    }
                                }
                            }
                            Text("金额范围（可选，0 表示不限）").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            HStack(spacing: 8) {
                                HubField(placeholder: "最低金额", text: $minText, keyboard: .decimalPad)
                                HubField(placeholder: "最高金额", text: $maxText, keyboard: .decimalPad)
                            }
                        }
                        card {
                            Text("满足时自动做这些事（至少选一项）").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            Menu {
                                Button("不改分类") { actionCategoryId = nil }
                                ForEach(store.expenseCategories) { c in Button("\(c.icon) \(c.name)") { actionCategoryId = c.id } }
                            } label: {
                                menuRow(title: actionCategoryId.flatMap { store.data.category($0) }?.name ?? "不改分类")
                            }
                            Menu {
                                Button("不改账户") { actionAccountId = nil }
                                ForEach(store.spendableAccounts) { a in Button(a.name) { actionAccountId = a.id } }
                            } label: {
                                menuRow(title: actionAccountId.flatMap { id in store.accounts.first { $0.id == id } }?.name ?? "不改账户")
                            }
                            Text("追加标签（可选，会自动加 #）").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            HubField(placeholder: "例如 咖啡", text: $actionTag)
                        }
                        if let errorText {
                            Text(errorText).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        GlassPrimaryButton(rule == nil ? "保存规则" : "保存修改", systemImage: "checkmark", tint: XMColor.blue) { save() }
                    }
                    .padding(20)
                }.scrollIndicators(.hidden)
            }
            .navigationTitle(rule == nil ? "新建自动规则" : "编辑自动规则")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
        }
        .onAppear { load() }
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }

    private func menuRow(title: String) -> some View {
        HStack {
            Text(title).font(.system(size: 14.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
            Spacer()
            Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.textTertiary)
        }
        .padding(.horizontal, 13).padding(.vertical, 11)
        .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func load() {
        guard let r = rule else { return }
        name = r.name; field = r.field; keyword = r.keyword
        minText = r.minAmount > 0 ? String(format: "%g", r.minAmount) : ""
        maxText = r.maxAmount > 0 ? String(format: "%g", r.maxAmount) : ""
        actionCategoryId = r.actionCategoryId; actionAccountId = r.actionAccountId; actionTag = r.actionTag ?? ""
    }

    private func save() {
        let r = AutomationRule(id: rule?.id ?? "", name: name, enabled: rule?.enabled ?? true, field: field, keyword: keyword,
                               minAmount: Double(minText.trimmingCharacters(in: .whitespaces)) ?? 0,
                               maxAmount: Double(maxText.trimmingCharacters(in: .whitespaces)) ?? 0,
                               actionCategoryId: actionCategoryId, actionAccountId: actionAccountId,
                               actionTag: actionTag.isEmpty ? nil : actionTag, createdAt: rule?.createdAt ?? Date())
        if let err = store.saveAutomationRule(r) { errorText = err; return }
        dismiss()
    }
}
