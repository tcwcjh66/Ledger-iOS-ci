import SwiftUI

// MARK: - v6.0 规则引擎 4.0：可视化规则编辑器、冲突检测、优先级解释、沙盒试运行、历史重算与撤销、别名与涨价提醒

struct RulesStudioV6View: View {
    @Environment(LedgerStore.self) private var store
    @State private var showEditor = false
    @State private var newName = ""
    @State private var newField: RuleMatchField = .merchant
    @State private var newKeyword = ""
    @State private var newMin = ""
    @State private var newMax = ""
    @State private var newTag = ""
    @State private var actionCategoryId = ""
    @State private var actionAccountId = ""
    @State private var errorText: String?

    private var conflicts: [RuleConflictV6] { RulesStudioV6.conflicts(rules: store.automationRules) }
    private var explanations: [RuleExplanationV6] { RulesStudioV6.explain(rules: store.automationRules, data: store.data) }
    private var sandbox: RuleSandboxReport { store.ruleSandbox() }
    private var rises: [PriceWatchAlert] { RulesStudioV6.subscriptionRises(txs: store.data.transactions) }
    private var aliases: [MerchantAliasGroupV6] { RulesStudioV6.aliasSuggestions(txs: store.data.transactions) }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("规则引擎 4.0") {
                        GlassIconButton(systemImage: showEditor ? "xmark" : "plus", size: 38) {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { showEditor.toggle() }
                        }
                    }
                    overviewCard
                    if showEditor { editorCard }
                    if !conflicts.isEmpty { conflictCard }
                    rulesCard
                    sandboxCard
                    aliasCard
                    if !rises.isEmpty { riseCard }
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🧠", size: 48, gradientIndex: 4)
                VStack(alignment: .leading, spacing: 3) {
                    Text("条件 → 动作，全可视化")
                        .font(XMFont.rounded(15, weight: .bold))
                        .foregroundStyle(XMColor.textPrimary)
                    Text("优先级越靠前越先命中；支持冲突提示、试运行与历史批量重算。")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                V6MetricBox(title: "规则总数", value: "\(store.automationRules.count)", tint: XMColor.blue)
                V6MetricBox(title: "启用中", value: "\(store.automationRules.filter(\.enabled).count)", tint: XMColor.green)
                V6MetricBox(title: "冲突", value: "\(conflicts.count)", tint: conflicts.isEmpty ? XMColor.teal : XMColor.orange)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var editorCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            SectionHeader(title: "可视化规则编辑器", trailingText: "条件 → 动作")
            HubField(placeholder: "规则名称，例如：瑞幸咖啡算餐饮", text: $newName)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(RuleMatchField.allCases, id: \.self) { field in
                        V6ChipButton(title: fieldShortTitle(field), emoji: field.icon, isSelected: newField == field) {
                            newField = field
                            newKeyword = ""
                            errorText = nil
                        }
                    }
                }
            }
            if newField == .merchant {
                HubField(placeholder: "备注包含关键词，例如：瑞幸 / 星巴克", text: $newKeyword)
            } else if newField == .category {
                menuPicker(label: "当分类是", value: store.data.categoryName(newKeyword.isEmpty ? nil : newKeyword)) {
                    ForEach(store.data.categories) { c in
                        Button("\(c.icon) \(c.name)") { newKeyword = c.id }
                    }
                }
            } else if newField == .account {
                menuPicker(label: "当账户是", value: newKeyword.isEmpty ? "选择账户" : store.data.accountName(newKeyword)) {
                    ForEach(store.data.accounts) { a in
                        Button("\(a.icon) \(a.name)") { newKeyword = a.id }
                    }
                }
            }
            HStack(spacing: 8) {
                HubField(placeholder: "金额下限 0=不限", text: $newMin, keyboard: .decimalPad)
                HubField(placeholder: "金额上限 0=不限", text: $newMax, keyboard: .decimalPad)
            }
            Text("满足条件时执行：")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(XMColor.textSecondary)
            HStack(spacing: 8) {
                menuPicker(label: "改分类", value: actionCategoryId.isEmpty ? "不修改" : store.data.categoryName(actionCategoryId)) {
                    Button("不修改") { actionCategoryId = "" }
                    ForEach(store.expenseCategories) { c in
                        Button("\(c.icon) \(c.name)") { actionCategoryId = c.id }
                    }
                }
                menuPicker(label: "改账户", value: actionAccountId.isEmpty ? "不修改" : store.data.accountName(actionAccountId)) {
                    Button("不修改") { actionAccountId = "" }
                    ForEach(store.spendableAccounts) { a in
                        Button("\(a.icon) \(a.name)") { actionAccountId = a.id }
                    }
                }
            }
            HubField(placeholder: "追加 #标签（可不填），例如：咖啡", text: $newTag)
            if let errorText {
                Text(errorText)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(XMColor.orange)
            }
            GlassPrimaryButton("保存规则", systemImage: "plus.circle.fill") {
                saveRule()
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var conflictCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "冲突检测", trailingText: "\(conflicts.count) 处")
            ForEach(conflicts) { c in
                HStack(alignment: .top, spacing: 8) {
                    Text("⚠️").font(.system(size: 16))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(c.higherPriorityName) ↔ \(c.lowerPriorityName)")
                            .font(XMFont.rounded(13.5, weight: .bold))
                            .foregroundStyle(XMColor.textPrimary)
                        Text(c.message)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(XMColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(XMColor.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var rulesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "我的规则", trailingText: store.automationRules.isEmpty ? "点右上角 + 新建" : "\(store.automationRules.count) 条")
            if store.automationRules.isEmpty {
                V6InfoBanner(icon: "🪄", title: "还没有规则",
                             message: "点右上角 + 创建第一条规则，比如「备注包含 瑞幸 → 分类改为 餐饮 + #咖啡」。",
                             color: XMColor.blue)
            } else {
                ForEach(Array(store.automationRules.enumerated()), id: \.element.id) { idx, rule in
                    ruleRow(index: idx, rule: rule, explanation: explanations.first { $0.ruleId == rule.id })
                    if idx < store.automationRules.count - 1 {
                        Divider().opacity(0.3)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func ruleRow(index: Int, rule: AutomationRule, explanation: RuleExplanationV6?) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Text("#\(index + 1)")
                    .font(XMFont.amount(11.5, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(XMColor.heroGradient, in: Capsule())
                Text(rule.name)
                    .font(XMFont.rounded(14.5, weight: .bold))
                    .foregroundStyle(XMColor.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                V6Tag(text: rule.enabled ? "启用" : "停用", color: rule.enabled ? XMColor.green : XMColor.gray)
            }
            Text(explanation?.summary ?? RulesStudioV6.conditionText(rule))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                smallButton("上移", icon: "arrow.up", enabled: index > 0) {
                    store.moveAutomationRule(id: rule.id, direction: -1)
                }
                smallButton("下移", icon: "arrow.down", enabled: index < store.automationRules.count - 1) {
                    store.moveAutomationRule(id: rule.id, direction: 1)
                }
                smallButton(rule.enabled ? "停用" : "启用", icon: rule.enabled ? "pause.fill" : "play.fill", enabled: true) {
                    store.toggleAutomationRule(id: rule.id, enabled: !rule.enabled)
                }
                Spacer(minLength: 0)
                Button {
                    store.deleteAutomationRule(id: rule.id)
                    store.showToast("规则已删除", style: .info)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(XMColor.red)
                        .frame(width: 32, height: 30)
                        .background(XMColor.red.opacity(0.10), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 3)
    }

    private var sandboxCard: some View {
        let report = sandbox
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "沙盒试运行 · 历史重算", trailingText: "扫描 \(report.scanned) 笔")
            Text(report.summary)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(XMColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if report.affected > 0 {
                ForEach(report.items.filter(\.changed).prefix(5)) { item in
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(item.dateKey.suffix(5))")
                            .font(XMFont.amount(11, weight: .semibold))
                            .foregroundStyle(XMColor.textTertiary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(item.note.isEmpty ? "无备注" : item.note) · \(Money.symbol(item.amount))")
                                .font(XMFont.rounded(13, weight: .semibold))
                                .foregroundStyle(XMColor.textPrimary)
                                .lineLimit(1)
                            Text(item.explanation)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(XMColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.48), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            HStack(spacing: 8) {
                GlassPrimaryButton("应用到历史", systemImage: "wand.and.stars", isEnabled: report.affected > 0) {
                    _ = store.applyRuleSandboxToHistory()
                    Haptics.success()
                }
                if store.canUndoRuleApply {
                    GlassSecondaryButton("撤销", systemImage: "arrow.uturn.backward", tint: XMColor.orange) {
                        _ = store.undoRuleApply()
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var aliasCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "商户别名合并", trailingText: aliases.isEmpty ? "未发现疑似别名" : "\(aliases.count) 组建议")
            if aliases.isEmpty {
                Text("当同一家店以不同备注出现（如「瑞幸咖啡」「瑞幸」）时，这里会自动给出合并建议。")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(aliases) { group in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            V6Tag(text: group.canonical, color: XMColor.blue, emoji: "🏪")
                            Text("\(group.totalCount) 笔")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(XMColor.textTertiary)
                            Spacer()
                            Button("用它建规则") {
                                newKeyword = group.canonical
                                newField = .merchant
                                if newName.isEmpty { newName = "\(group.canonical) 自动分类" }
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { showEditor = true }
                            }
                            .font(XMFont.rounded(12, weight: .bold))
                            .foregroundStyle(XMColor.blue)
                            .buttonStyle(.plain)
                        }
                        Text(group.suggestion)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(XMColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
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

    private var riseCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "订阅涨价提醒", trailingText: "\(rises.count) 条")
            ForEach(rises) { alert in
                HStack(alignment: .top, spacing: 8) {
                    Text("📈").font(.system(size: 16))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(alert.message)
                            .font(.system(size: 12.8, weight: .semibold))
                            .foregroundStyle(XMColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("\(alert.previousDate) → \(alert.latestDate) · +\(String(format: "%.1f", alert.deltaPercent))%")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(XMColor.textTertiary)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(XMColor.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func menuPicker<Content: View>(label: String, value: String, @ViewBuilder content: () -> Content) -> some View {
        Menu {
            content()
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text(label)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(XMColor.textTertiary)
                HStack(spacing: 4) {
                    Text(value)
                        .font(XMFont.rounded(13, weight: .semibold))
                        .foregroundStyle(XMColor.textPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(XMColor.textSecondary)
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.56), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Color.white.opacity(0.72), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }

    private func smallButton(_ title: String, icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 10, weight: .bold))
                Text(title).font(XMFont.rounded(11.5, weight: .bold))
            }
            .foregroundStyle(enabled ? XMColor.textPrimary : XMColor.textTertiary.opacity(0.7))
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(Color.white.opacity(enabled ? 0.62 : 0.32), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func fieldShortTitle(_ field: RuleMatchField) -> String {
        switch field {
        case .merchant: return "备注包含"
        case .amountRange: return "金额范围"
        case .category: return "分类是"
        case .account: return "账户是"
        }
    }

    private func saveRule() {
        let minV = Double(newMin.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let maxV = Double(newMax.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let keyword = newField == .amountRange ? "" : newKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        let tag = newTag.trimmingCharacters(in: .whitespacesAndNewlines)
        let rule = AutomationRule(
            name: newName.trimmingCharacters(in: .whitespacesAndNewlines),
            enabled: true,
            field: newField,
            keyword: keyword,
            minAmount: max(0, minV),
            maxAmount: max(0, maxV),
            actionCategoryId: actionCategoryId.isEmpty ? nil : actionCategoryId,
            actionAccountId: actionAccountId.isEmpty ? nil : actionAccountId,
            actionTag: tag.isEmpty ? nil : tag
        )
        if let err = store.saveAutomationRule(rule) {
            errorText = err
            return
        }
        errorText = nil
        newName = ""
        newKeyword = ""
        newMin = ""
        newMax = ""
        newTag = ""
        actionCategoryId = ""
        actionAccountId = ""
        Haptics.success()
        store.showToast("规则已保存，下次记账自动生效 ✅", style: .success)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { showEditor = false }
    }
}