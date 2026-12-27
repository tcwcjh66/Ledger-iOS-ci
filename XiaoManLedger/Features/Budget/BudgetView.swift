import SwiftUI

struct BudgetView: View {
    struct EditorTarget: Identifiable {
        let id = UUID()
        let categoryId: String?     // nil = 总预算
        let title: String
    }

    @Environment(LedgerStore.self) private var store
    @State private var ym: String = DateKey.currentYM()
    @State private var editorTarget: EditorTarget?
    @State private var editorAmount = ""

    private var stats: MonthStats { store.monthStats(ym) }
    private var budget: Double { store.settings.totalBudget }

    private var budgetedCategories: [(cat: LedgerCategory, spent: Double)] {
        store.expenseCategories.compactMap { cat in
            guard cat.budget > 0 else { return nil }
            return (cat, stats.byCategory[cat.id] ?? 0)
        }
    }

    private var unbudgetedCategories: [LedgerCategory] {
        store.expenseCategories.filter { $0.budget <= 0 }
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    SubHeader("预算") {
                        Button {
                            openEditor(categoryId: nil, title: "月度总预算", initial: budget == 0 ? "" : TxDraft.text(from: budget))
                        } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                                .frame(width: 38, height: 38)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .glassCard(radius: 19, interactive: true)
                        .accessibilityLabel("编辑总预算")
                        .accessibilityIdentifier("budget.editTotal")
                    }

                    MonthSwitcher(ym: $ym)
                    heroCard
                    categorySection
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 60)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .alert(editorTarget?.title ?? "", isPresented: Binding(
            get: { editorTarget != nil },
            set: { if !$0 { editorTarget = nil } }
        )) {
            TextField("金额（元）", text: $editorAmount)
                .keyboardType(.decimalPad)
            Button("取消", role: .cancel) { editorTarget = nil }
            Button("保存") { applyEditor() }
        } message: {
            Text(editorTarget?.categoryId == nil ? "设置每月支出总预算，输入 0 表示不设预算" : "设置该分类的月预算，输入 0 表示移除")
        }
    }

    private func openEditor(categoryId: String?, title: String, initial: String) {
        editorAmount = initial
        editorTarget = EditorTarget(categoryId: categoryId, title: title)
    }

    private func applyEditor() {
        guard let target = editorTarget else { return }
        let value = max(0, Double(editorAmount) ?? 0)
        if let catId = target.categoryId {
            store.setCategoryBudget(categoryId: catId, amount: value)
        } else {
            store.setTotalBudget(value)
        }
        editorTarget = nil
    }

    // MARK: Hero

    private var heroCard: some View {
        let st = stats
        let remaining = budget - st.expense
        let pct = budget > 0 ? st.expense / budget : 0
        let daysLeft = DateKey.daysLeft(in: ym)
        let barTint: Color = pct > 1 ? Color(hex: 0xFFD86B) : (pct > 0.8 ? Color(hex: 0xFFE08A) : Color.white)

        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("\(DateKey.monthTitle(ym)) · 总预算")
                    .font(XMFont.rounded(14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
                Button("调整") {
                    openEditor(categoryId: nil, title: "月度总预算", initial: budget == 0 ? "" : TxDraft.text(from: budget))
                }
                .font(XMFont.rounded(13, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(Capsule().fill(.white.opacity(0.18)))
                .overlay(Capsule().strokeBorder(.white.opacity(0.38), lineWidth: 0.8))
                .buttonStyle(.plain)
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Money.symbol(st.expense))
                    .font(XMFont.amount(40, weight: .heavy))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(budget > 0 ? "/ \(Money.symbol(budget))" : "未设预算")
                    .font(XMFont.rounded(15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
            }
            .padding(.top, 10)

            if budget > 0 {
                ProgressBar(progress: pct, tint: barTint, height: 10)
                    .padding(.top, 16)
                HStack {
                    Text(remaining >= 0 ? "还剩 \(Money.symbol(remaining))" : "超支 \(Money.symbol(-remaining))")
                    Spacer()
                    Text("已用 \(Int(min(999, (pct * 100).rounded())))%")
                }
                .font(XMFont.rounded(13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.94))
                .padding(.top, 10)

                Text(remaining >= 0
                     ? (daysLeft > 0 ? "接下来 \(daysLeft) 天（含今天）日均可用 \(Money.symbol(remaining / Double(daysLeft)))" : "预算执行得不错，继续保持")
                     : "本月已超预算，后面几天稍微收着点花")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.88))
                    .padding(.top, 4)
            } else {
                Text("还没有设置总预算，点「调整」给这个月定个目标吧")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.88))
                    .padding(.top, 8)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heroBlue(radius: 30)
    }

    // MARK: 分类预算

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "分类预算", trailingText: budgetedCategories.isEmpty ? nil : "\(budgetedCategories.count) 项")
            if budgetedCategories.isEmpty {
                EmptyStateView(icon: "🎯", title: "还没有分类预算",
                               message: "给餐饮、购物这些容易超支的分类单独设个上限，Ledger 会在账单里提醒你进度")
            } else {
                GlassCard(radius: 26, padding: 16) {
                    VStack(spacing: 16) {
                        ForEach(Array(budgetedCategories.enumerated()), id: \.element.cat.id) { index, item in
                            budgetRow(item.cat, spent: item.spent)
                            if index < budgetedCategories.count - 1 {
                                Divider().overlay(XMColor.separator)
                            }
                        }
                    }
                }
            }

            if !unbudgetedCategories.isEmpty {
                Menu {
                    ForEach(unbudgetedCategories) { cat in
                        Button("\(cat.icon) \(cat.name)") {
                            openEditor(categoryId: cat.id, title: "「\(cat.name)」月预算", initial: "")
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus.circle.fill")
                        Text("为分类添加预算")
                    }
                    .font(XMFont.rounded(15, weight: .semibold))
                    .foregroundStyle(XMColor.blue)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .glassCard(radius: 23, interactive: true)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
    }

    private func budgetRow(_ cat: LedgerCategory, spent: Double) -> some View {
        let pct = cat.budget > 0 ? spent / cat.budget : 0
        let over = spent > cat.budget
        let color = Color(xmHex: cat.colorHex)
        return Button {
            openEditor(categoryId: cat.id, title: "「\(cat.name)」月预算", initial: TxDraft.text(from: cat.budget))
        } label: {
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    CategoryIconBadge(icon: cat.icon, colorHex: cat.colorHex, size: 36)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(cat.name)
                            .font(XMFont.rounded(15, weight: .semibold))
                            .foregroundStyle(XMColor.textPrimary)
                        Text(over ? "超支 \(Money.symbol(spent - cat.budget))" : "还剩 \(Money.symbol(cat.budget - spent))")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(over ? XMColor.red : XMColor.textSecondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(Money.symbol(spent)) / \(Money.symbol(cat.budget))")
                            .font(XMFont.amount(14, weight: .bold))
                            .foregroundStyle(over ? XMColor.red : XMColor.textPrimary)
                        Text("\(Int(min(999, (pct * 100).rounded())))%")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(XMColor.textTertiary)
                    }
                }
                TrackBar(progress: pct, tint: over ? XMColor.red : color, height: 6)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                store.removeCategoryBudget(categoryId: cat.id)
            } label: {
                Label("移除这项预算", systemImage: "trash")
            }
        }
    }
}