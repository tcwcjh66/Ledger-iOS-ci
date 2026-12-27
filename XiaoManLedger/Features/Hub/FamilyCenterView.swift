import SwiftUI

// MARK: - v3.6 家庭账本 2.0：成员角色 / 共同目标 / 共同月预算 / AA 结算

struct FamilyCenterView: View {
    @Environment(LedgerStore.self) private var store
    @State private var showMemberEditor = false
    @State private var editingMember: FamilyMember?
    @State private var showSettlementEditor = false
    @State private var goalName = ""
    @State private var goalTargetText = ""
    @State private var budgetText = ""
    @State private var didLoadFields = false

    private var state: FamilyLedgerState { store.familyState }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("家庭账本 2.0") {
                        Button { editingMember = nil; showMemberEditor = true } label: {
                            Text("＋ 成员").font(XMFont.rounded(13, weight: .bold)).foregroundStyle(.white)
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .background(XMColor.heroGradient, in: Capsule())
                        }.buttonStyle(.plain)
                    }
                    heroCard
                    sharedPlanCard
                    FamilyBoardSection()
                    membersSection
                    suggestionsSection
                    settlementsSection
                    syncHint
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showMemberEditor) { FamilyMemberEditor(member: editingMember) }
        .sheet(isPresented: $showSettlementEditor) { FamilySettlementEditor() }
        .onAppear {
            store.ensureFamilyOwner()
            if !didLoadFields { loadFields(); didLoadFields = true }
        }
    }

    private func loadFields() {
        goalName = state.sharedGoalName
        goalTargetText = state.sharedGoalTarget > 0 ? String(format: "%g", state.sharedGoalTarget) : ""
        budgetText = state.sharedMonthlyBudget > 0 ? String(format: "%g", state.sharedMonthlyBudget) : ""
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("一起把日子过得明明白白").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(.white)
                Spacer()
                Text("\(state.members.count) 位成员").font(.system(size: 12, weight: .bold)).foregroundStyle(.white.opacity(0.9))
            }
            HStack(spacing: 8) {
                ForEach(state.members.prefix(6)) { m in
                    VStack(spacing: 3) {
                        Text(m.emoji).font(.system(size: 23)).frame(width: 42, height: 42)
                            .background(.white.opacity(0.22), in: Circle())
                        Text(m.name).font(.system(size: 10, weight: .bold)).foregroundStyle(.white).lineLimit(1)
                    }
                }
                if state.members.isEmpty { Text("还没有家庭成员").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.9)) }
            }
            Text(state.sharedGoalName.isEmpty ? "还没有共同目标：比如「全家旅行基金」" : "🎯 共同目标：\(state.sharedGoalName) · \(Money.symbol(state.sharedGoalTarget))")
                .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.94))
            Text(state.sharedMonthlyBudget > 0 ? "🏠 家庭共同月预算 \(Money.symbol(state.sharedMonthlyBudget))" : "🏠 还没有设置家庭共同月预算")
                .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.94))
            Text("成员角色只在本机与共享码信封里保存；管理员可以添加 / 移除成员，只读成员只适合围观的家人。云端只存加密后的成员与 AA 记录。")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.85)).lineSpacing(2)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 1))
    }

    private var sharedPlanCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🎯").font(.system(size: 18))
                Text("共同目标 & 家庭月预算").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            Text("共同目标名称").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
            HubField(placeholder: "例如 全家旅行基金", text: $goalName)
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("目标金额").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                    HubField(placeholder: "10000", text: $goalTargetText, keyboard: .decimalPad)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("家庭共同月预算").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                    HubField(placeholder: "5000", text: $budgetText, keyboard: .decimalPad)
                }
            }
            GlassPrimaryButton("保存共同计划", systemImage: "checkmark", tint: XMColor.blue) {
                let target = Double(goalTargetText.trimmingCharacters(in: .whitespaces)) ?? 0
                let monthly = Double(budgetText.trimmingCharacters(in: .whitespaces)) ?? 0
                if !target.isFinite || target < 0 || !monthly.isFinite || monthly < 0 {
                    store.showToast("目标金额和月预算不能为负数", style: .warning); return
                }
                store.setFamilySharedGoal(name: goalName, target: target)
                store.setFamilySharedBudget(monthly: monthly)
            }
            Text("保存后月预算会同步到预算 3.0 页面，覆盖普通月度总预算；设为 0 表示沿用个人月预算。")
                .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var membersSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "家庭成员", trailingText: "最多 12 人")
            if state.members.isEmpty {
                EmptyStateView(icon: "👨‍👩‍👧", title: "先添加家庭成员", message: "添加家人后可以记录 AA 垫付并自动算出最少转账方案。", actionTitle: "添加成员") {
                    editingMember = nil; showMemberEditor = true
                }
            } else {
                let balances = store.familyBalances
                ForEach(state.members) { m in
                    let bal = balances.first { $0.memberId == m.id }?.balance ?? 0
                    HStack(spacing: 10) {
                        Text(m.emoji).font(.system(size: 22)).frame(width: 42, height: 42)
                            .background(Color.white.opacity(0.62), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(m.name).font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                Text("\(m.role.icon) \(m.role.title)").font(.system(size: 10.5, weight: .bold)).foregroundStyle(XMColor.blue)
                                    .padding(.horizontal, 7).padding(.vertical, 3).background(XMColor.blue.opacity(0.1), in: Capsule())
                            }
                            Text(balanceText(bal)).font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(bal > 0.005 ? XMColor.green : (bal < -0.005 ? XMColor.orange : XMColor.textTertiary))
                        }
                        Spacer()
                        Menu {
                            Button { editingMember = m; showMemberEditor = true } label: { Label("编辑成员", systemImage: "pencil") }
                            if m.role != .owner {
                                Button(role: .destructive) {
                                    if let err = store.removeFamilyMember(id: m.id) { store.showToast(err, style: .warning) }
                                } label: { Label("移除成员", systemImage: "trash") }
                            }
                        } label: {
                            Image(systemName: "ellipsis").font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.textTertiary).frame(width: 28, height: 34)
                        }
                    }
                    .padding(12).glassCard(radius: 22)
                }
            }
        }
    }

    private func balanceText(_ v: Double) -> String {
        if abs(v) < 0.005 { return "AA 已两清" }
        return v > 0 ? "应收 \(Money.symbol(v))" : "应付 \(Money.symbol(-v))"
    }

    private var suggestionsSection: some View {
        let suggestions = store.familySuggestions
        return VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "AA 结算建议", trailingText: suggestions.isEmpty ? "无需转账" : "最少 \(suggestions.count) 次转账")
            if suggestions.isEmpty {
                Text("当前没有未结清的 AA 往来。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
            } else {
                VStack(spacing: 8) {
                    ForEach(suggestions) { s in
                        let from = FamilyEngine.member(state, id: s.fromMemberId)
                        let to = FamilyEngine.member(state, id: s.toMemberId)
                        HStack(spacing: 10) {
                            Text("💸").font(.system(size: 20))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(from?.emoji ?? "") \(from?.name ?? "?")  →  \(to?.emoji ?? "") \(to?.name ?? "?")")
                                    .font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                Text("建议转账 \(Money.symbol(s.amount))，转完在下方新增 AA 记录并标记已结清")
                                    .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(1)
                            }
                            Spacer()
                            Text(Money.symbol(s.amount)).font(XMFont.amount(15, weight: .heavy)).foregroundStyle(XMColor.orange)
                        }
                        .padding(12).glassCard(radius: 22)
                    }
                }
            }
        }
    }

    private var settlementsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionHeader(title: "AA 记录", trailingText: "\(state.settlements.filter { !$0.settled }.count) 笔未结清")
                Button { showSettlementEditor = true } label: {
                    Text("＋ 记一笔")
                        .font(XMFont.rounded(12.5, weight: .bold)).foregroundStyle(XMColor.blue)
                        .padding(.horizontal, 10).padding(.vertical, 6).background(Color.white.opacity(0.65), in: Capsule())
                }.buttonStyle(.plain)
            }
            if state.settlements.isEmpty {
                Text("还没有 AA 记录。谁先垫付了餐费 / 房租 / 旅行费用，就在这里记一笔。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
            } else {
                ForEach(state.settlements) { s in
                    settlementRow(s)
                }
            }
        }
    }

    private func settlementRow(_ s: FamilySettlement) -> some View {
        let from = FamilyEngine.member(state, id: s.fromMemberId)
        let to = FamilyEngine.member(state, id: s.toMemberId)
        return HStack(spacing: 10) {
            Text(s.settled ? "✅" : "⏳").font(.system(size: 20)).frame(width: 38, height: 38)
                .background(Color.white.opacity(0.62), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("\(from?.name ?? "?") 应付 \(to?.name ?? "?") \(Money.symbol(s.amount))")
                    .font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(s.settled ? XMColor.textTertiary : XMColor.textPrimary).strikethrough(s.settled, color: XMColor.textTertiary)
                Text("\(DateKey.dayLabel(s.date))" + (s.note.isEmpty ? "" : " · \(s.note)"))
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
            }
            Spacer()
            if !s.settled {
                Button("已结清") { store.markFamilySettlementSettled(id: s.id) }
                    .font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.green)
                    .padding(.horizontal, 9).padding(.vertical, 6).background(XMColor.green.opacity(0.12), in: Capsule())
            }
            Menu {
                Button(role: .destructive) { store.deleteFamilySettlement(id: s.id) } label: { Label("删除记录", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.textTertiary).frame(width: 24, height: 32)
            }
        }
        .padding(12).glassCard(radius: 22).opacity(s.settled ? 0.68 : 1)
    }

    private var syncHint: some View {
        NavigationLink(value: AppRoute.syncCenter) {
            HStack(spacing: 10) {
                Text("☁️").font(.system(size: 20))
                VStack(alignment: .leading, spacing: 2) {
                    Text("和另一台 iPhone 同步家庭账本").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("成员、共同目标和 AA 记录会随加密共享码信封一起同步")
                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary)
            }
            .padding(12).glassCard(radius: 22, interactive: true)
        }.buttonStyle(.plain)
    }
}

struct FamilyMemberEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(LedgerStore.self) private var store
    let member: FamilyMember?

    @State private var name = ""
    @State private var role: FamilyRole = .adult
    @State private var emoji = "🙂"
    @State private var errorText: String?
    private let emojis = ["🙂", "😄", "😎", "🥰", "🧑", "👩", "👨", "🧒", "👧", "👦", "🐱", "🐶", "🐼", "🦊"]
    private let colors = ["#5AB8FF", "#7FE3C2", "#FFB27D", "#FFD86E", "#B79CFF", "#FF8FAB"]

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground()
                ScrollView {
                    VStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("昵称").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            HubField(placeholder: "例如 妈妈 / 小明", text: $name)
                            Text("角色").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            GlassSegmented(options: FamilyRole.allCases.map { ($0, $0.title) }, selection: $role)
                            Text("角色说明：管理员可管理成员；家庭成员可记账；青少年适合孩子；只读成员仅查看。")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
                        VStack(alignment: .leading, spacing: 8) {
                            Text("头像").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 7), spacing: 8) {
                                ForEach(emojis, id: \.self) { e in
                                    Button { emoji = e } label: {
                                        Text(e).font(.system(size: 23)).frame(width: 38, height: 38)
                                            .background(emoji == e ? XMColor.blue.opacity(0.18) : Color.white.opacity(0.55), in: Circle())
                                            .overlay(Circle().strokeBorder(emoji == e ? XMColor.blue : Color.clear, lineWidth: 1.5))
                                    }.buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
                        if let errorText {
                            Text(errorText).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        GlassPrimaryButton(member == nil ? "添加成员" : "保存修改", systemImage: "checkmark", tint: XMColor.blue) { save() }
                    }
                    .padding(20)
                }.scrollIndicators(.hidden)
            }
            .navigationTitle(member == nil ? "添加家庭成员" : "编辑家庭成员")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
        }
        .onAppear {
            guard let m = member else { return }
            name = m.name; role = m.role; emoji = m.emoji
        }
    }

    private func save() {
        let idx = max(0, store.familyState.members.count % colors.count)
        let err: String?
        if let m = member {
            err = store.updateFamilyMember(id: m.id, name: name, role: role, emoji: emoji)
        } else {
            err = store.addFamilyMember(name: name, role: role, emoji: emoji, colorHex: colors[idx])
        }
        if let err { errorText = err; return }
        dismiss()
    }
}

struct FamilySettlementEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(LedgerStore.self) private var store
    @State private var fromId = ""
    @State private var toId = ""
    @State private var amountText = ""
    @State private var note = ""
    @State private var date = Date()
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ZStack {
                AuroraBackground()
                ScrollView {
                    VStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("谁应付钱").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            memberMenu(selection: $fromId, placeholder: "选择付款成员")
                            Text("谁垫付了（收款方）").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            memberMenu(selection: $toId, placeholder: "选择收款成员")
                            Text("金额").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            HubField(placeholder: "0.00", text: $amountText, keyboard: .decimalPad)
                            Text("日期").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            DatePicker("", selection: $date, displayedComponents: .date).labelsHidden()
                            Text("备注").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                            HubField(placeholder: "例如 周六火锅 / 房租", text: $note)
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
                        if let errorText {
                            Text(errorText).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        GlassPrimaryButton("保存 AA 记录", systemImage: "checkmark", tint: XMColor.blue) { save() }
                    }
                    .padding(20)
                }.scrollIndicators(.hidden)
            }
            .navigationTitle("记一笔 AA")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
        }
        .onAppear {
            store.ensureFamilyOwner()
            if fromId.isEmpty, let first = store.familyState.members.first { fromId = first.id }
            if toId.isEmpty { toId = store.familyState.members.dropFirst().first?.id ?? "" }
        }
    }

    private func memberMenu(selection: Binding<String>, placeholder: String) -> some View {
        Menu {
            ForEach(store.familyState.members) { m in
                Button("\(m.emoji) \(m.name)") { selection.wrappedValue = m.id }
            }
        } label: {
            HStack {
                Text(store.familyState.members.first { $0.id == selection.wrappedValue }.map { "\($0.emoji) \($0.name)" } ?? placeholder)
                    .font(.system(size: 14.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.textTertiary)
            }
            .padding(.horizontal, 13).padding(.vertical, 11)
            .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private func save() {
        let amount = Double(amountText.trimmingCharacters(in: .whitespaces)) ?? 0
        if let err = store.addFamilySettlement(from: fromId, to: toId, amount: amount, note: note, dateKey: DateKey.key(from: date)) {
            errorText = err; return
        }
        dismiss()
    }
}
