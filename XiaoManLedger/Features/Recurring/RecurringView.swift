import SwiftUI

struct RecurringView: View {
    @Environment(LedgerStore.self) private var store
    @State private var editing: RecurringRule?
    @State private var showNew = false

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    SubHeader("周期记账") {
                        Button {
                            showNew = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                                .frame(width: 38, height: 38)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .glassCard(radius: 19, interactive: true)
                        .accessibilityLabel("添加周期规则")
                    }

                    tipCard

                    if store.recurring.isEmpty {
                        EmptyStateView(icon: "🔁", title: "还没有周期记账",
                                       message: "把每月固定的生活费、话费、视频会员交给 Ledger，到日子自动帮你记上，不用再惦记",
                                       actionTitle: "添加一条周期规则") { showNew = true }
                    } else {
                        GlassCard(radius: 26, padding: 14) {
                            VStack(spacing: 0) {
                                ForEach(Array(store.recurring.enumerated()), id: \.element.id) { index, rule in
                                    ruleRow(rule)
                                    if index < store.recurring.count - 1 {
                                        Divider().overlay(XMColor.separator)
                                    }
                                }
                            }
                        }
                    }

                    Text("规则开启后，会自动补齐从生效月份到今天应生成但还没有的账单；同一规则同一天不会重复记。")
                        .font(.system(size: 12))
                        .foregroundStyle(XMColor.textTertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 60)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showNew) {
            RecurringEditorSheet(editing: nil)
        }
        .sheet(item: $editing) { rule in
            RecurringEditorSheet(editing: rule)
        }
    }

    private var tipCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("🔁").font(.system(size: 18))
            Text("每月固定发生的钱（生活费、话费、会员费…）设成周期规则，Ledger 会在当天自动记一笔，统计和预算实时更新。")
                .font(.system(size: 13.5))
                .foregroundStyle(XMColor.textSecondary)
                .lineSpacing(2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 22)
    }

    private func ruleRow(_ rule: RecurringRule) -> some View {
        let cat = store.category(rule.categoryId)
        return HStack(spacing: 12) {
            CategoryIconBadge(icon: cat?.icon ?? "🔁", colorHex: cat?.colorHex ?? "#0A7CFF", size: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(rule.note.isEmpty ? (cat?.name ?? "周期记账") : rule.note)
                    .font(XMFont.rounded(16, weight: .semibold))
                    .foregroundStyle(XMColor.textPrimary)
                Text("每月 \(rule.day) 日 · \(cat?.name ?? "未分类") · \(store.data.accountName(rule.accountId))")
                    .font(.system(size: 12.5))
                    .foregroundStyle(XMColor.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 5) {
                Text((rule.type == .income ? "+" : "−") + Money.symbol(rule.amount))
                    .font(XMFont.amount(15.5, weight: .bold))
                    .foregroundStyle(rule.type == .income ? XMColor.green : XMColor.textPrimary)
                Toggle("", isOn: Binding(
                    get: { rule.enabled },
                    set: { store.toggleRecurring(id: rule.id, enabled: $0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .tint(XMColor.blue)
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture { editing = rule }
        .contextMenu {
            Button {
                editing = rule
            } label: { Label("编辑", systemImage: "pencil") }
            Button(role: .destructive) {
                store.deleteRecurring(id: rule.id)
            } label: { Label("删除规则", systemImage: "trash") }
        }
    }
}

// MARK: - 周期规则编辑

struct RecurringEditorSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let editing: RecurringRule?

    @State private var type: TxType = .expense
    @State private var amountText = ""
    @State private var categoryId = ""
    @State private var accountId = ""
    @State private var day = 1
    @State private var note = ""
    @State private var enabled = true
    @State private var loaded = false

    private var categories: [LedgerCategory] {
        store.categories.filter { $0.type == (type == .income ? .income : .expense) }
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(editing == nil ? "添加周期规则" : "编辑周期规则")
                            .font(XMFont.rounded(20, weight: .heavy))
                            .foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                    }

                    GlassSegmented(options: [(TxType.expense, "支出"), (TxType.income, "收入")], selection: $type)
                        .onChange(of: type) { _, newValue in
                            let kind: CategoryKind = newValue == .income ? .income : .expense
                            if store.category(categoryId)?.type != kind {
                                categoryId = store.categories.first(where: { $0.type == kind })?.id ?? ""
                            }
                        }

                    block("金额") {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("¥")
                                .font(XMFont.rounded(20, weight: .bold))
                                .foregroundStyle(XMColor.blue)
                            TextField("0.00", text: $amountText)
                                .keyboardType(.decimalPad)
                                .font(XMFont.amount(32, weight: .heavy))
                                .foregroundStyle(XMColor.textPrimary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .glassCard(radius: 20)
                    }

                    block("分类") {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(categories) { cat in
                                    let selected = categoryId == cat.id
                                    Button {
                                        categoryId = cat.id
                                    } label: {
                                        HStack(spacing: 5) {
                                            Text(cat.icon)
                                            Text(cat.name).font(XMFont.rounded(13, weight: .semibold))
                                        }
                                        .foregroundStyle(selected ? Color.white : XMColor.textPrimary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background {
                                            if selected { Capsule().fill(XMColor.blue) }
                                        }
                                        .glassCard(radius: 18)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .scrollIndicators(.hidden)
                    }

                    block("账户") {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(store.spendableAccounts) { acc in
                                    let selected = accountId == acc.id
                                    Button {
                                        accountId = acc.id
                                    } label: {
                                        HStack(spacing: 5) {
                                            Text(acc.icon)
                                            Text(acc.name).font(XMFont.rounded(13, weight: .semibold))
                                        }
                                        .foregroundStyle(selected ? Color.white : XMColor.textPrimary)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background {
                                            if selected { Capsule().fill(XMColor.blue) }
                                        }
                                        .glassCard(radius: 18)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .scrollIndicators(.hidden)
                    }

                    block("每月几号") {
                        Stepper(value: $day, in: 1...31) {
                            Text("每月 \(day) 日")
                                .font(XMFont.rounded(16, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassCard(radius: 18)
                    }

                    block("备注") {
                        TextField("如：本月生活费、视频会员", text: $note)
                            .font(.system(size: 15))
                            .foregroundStyle(XMColor.textPrimary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .glassCard(radius: 16)
                    }

                    Toggle(isOn: $enabled) {
                        Text("启用这条规则")
                            .font(XMFont.rounded(15, weight: .semibold))
                            .foregroundStyle(XMColor.textPrimary)
                    }
                    .tint(XMColor.blue)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .glassCard(radius: 18)

                    GlassPrimaryButton(editing == nil ? "保存规则" : "保存修改", systemImage: "checkmark", isEnabled: (Double(amountText) ?? 0) > 0) {
                        save()
                    }

                    if editing != nil {
                        Button {
                            store.deleteRecurring(id: editing?.id ?? "")
                            dismiss()
                        } label: {
                            Text("删除这条规则")
                                .font(XMFont.rounded(15, weight: .semibold))
                                .foregroundStyle(XMColor.red)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(FallbackGlassButtonStyle(tint: XMColor.red))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear(perform: loadIfNeeded)
    }

    private func block<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(XMFont.rounded(13, weight: .semibold))
                .foregroundStyle(XMColor.textSecondary)
            content()
        }
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        if let r = editing {
            type = r.type; amountText = TxDraft.text(from: r.amount); categoryId = r.categoryId
            accountId = r.accountId; day = r.day; note = r.note; enabled = r.enabled
        } else {
            categoryId = store.categories.first(where: { $0.type == .expense })?.id ?? ""
            accountId = store.settings.lastAccountId ?? store.spendableAccounts.first?.id ?? ""
            day = min(28, Calendar.current.component(.day, from: Date()))
        }
    }

    private func save() {
        let error = store.saveRecurring(
            id: editing?.id, type: type, amount: Double(amountText) ?? 0, categoryId: categoryId,
            accountId: accountId, day: day, note: note.trimmingCharacters(in: .whitespacesAndNewlines), enabled: enabled
        )
        if let error {
            store.showToast(error, style: .warning)
        } else {
            dismiss()
        }
    }
}