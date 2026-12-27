import SwiftUI

struct GoalsView: View {
    struct MoveTarget: Identifiable {
        let id = UUID()
        let goalId: String
        let direction: GoalMoveSheet.Direction
    }

    @Environment(LedgerStore.self) private var store
    @State private var showNew = false
    @State private var editingGoal: Goal?
    @State private var moveTarget: MoveTarget?

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    SubHeader("存钱目标") {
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
                        .accessibilityLabel("新建存钱目标")
                    }

                    summaryCard

                    if store.goals.isEmpty {
                        EmptyStateView(icon: "🐷", title: "还没有存钱目标",
                                       message: "想买新耳机、想去看海？定个目标，每次存一点，达成时 Ledger 会给你庆祝。",
                                       actionTitle: "新建第一个目标") { showNew = true }
                    } else {
                        ForEach(store.goals) { goal in
                            goalCard(goal)
                        }
                    }

                    Text("存进去的钱会放进「存钱罐」账户，不算支出、不会凭空消失\n在「资产」里可以看到存钱罐余额")
                        .font(.system(size: 12))
                        .foregroundStyle(XMColor.textTertiary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                        .padding(.top, 6)
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 60)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showNew) {
            GoalEditorSheet(goal: nil)
        }
        .sheet(item: $editingGoal) { goal in
            GoalEditorSheet(goal: goal)
        }
        .sheet(item: $moveTarget) { target in
            GoalMoveSheet(goalId: target.goalId, direction: target.direction)
        }
    }

    private var summaryCard: some View {
        let s = store.goalsSummary()
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                metric("已存", Money.symbol(s.saved))
                Divider().frame(height: 32).overlay(Color.white.opacity(0.3))
                metric("目标总额", Money.symbol(s.target))
                Divider().frame(height: 32).overlay(Color.white.opacity(0.3))
                metric("已达成", "\(s.doneCount)/\(s.count) 个")
            }
            ProgressBar(progress: s.progress, tint: .white, height: 8)
                .padding(.top, 16)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heroBlue(radius: 28)
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.78))
            Text(value)
                .font(XMFont.amount(19, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
    }

    private func goalCard(_ goal: Goal) -> some View {
        let saved = store.goalSaved(goal.id)
        let ratio = goal.target > 0 ? min(1, saved / goal.target) : 0
        let remain = max(0, goal.target - saved)
        let done = saved >= goal.target
        let accent = Color(xmHex: goal.colorHex)
        return VStack(spacing: 12) {
            HStack(spacing: 14) {
                ZStack {
                    ProgressRing(progress: ratio, lineWidth: 6, tint: accent)
                    Text(goal.icon)
                        .font(.system(size: 24))
                        .frame(width: 48, height: 48)
                        .background(accent.opacity(0.14), in: Circle())
                }
                .frame(width: 66, height: 66)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(goal.name)
                            .font(XMFont.rounded(17, weight: .bold))
                            .foregroundStyle(XMColor.textPrimary)
                            .lineLimit(1)
                        if done { Text("🎉").font(.system(size: 15)) }
                    }
                    Text("目标 \(Money.symbol(goal.target)) · 已存 \(Money.symbol(saved))")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .lineLimit(1)
                    Text(statusLine(goal: goal, saved: saved, remain: remain, done: done))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(done ? XMColor.green : (isOverdue(goal) ? XMColor.red : XMColor.textTertiary))
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(Int((ratio * 100).rounded()))%")
                        .font(XMFont.amount(22, weight: .heavy))
                        .foregroundStyle(done ? XMColor.green : XMColor.textPrimary)
                    Text(done ? "已达成" : "还差 \(Money.symbol(remain))")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(XMColor.textSecondary)
                        .lineLimit(1)
                }
            }

            HStack(spacing: 8) {
                Button {
                    moveTarget = MoveTarget(goalId: goal.id, direction: .in)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus").font(.system(size: 12, weight: .bold))
                        Text("存一笔").font(XMFont.rounded(14, weight: .bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(LinearGradient(colors: [accent.opacity(0.9), accent], startPoint: .top, endPoint: .bottom), in: Capsule())
                    .shadow(color: accent.opacity(0.3), radius: 8, x: 0, y: 4)
                }
                .buttonStyle(.plain)

                Button {
                    moveTarget = MoveTarget(goalId: goal.id, direction: .out)
                } label: {
                    Text("取回")
                        .font(XMFont.rounded(14, weight: .bold))
                        .foregroundStyle(saved > 0 ? XMColor.textPrimary : XMColor.textTertiary)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .glassCard(radius: 20)
                }
                .buttonStyle(.plain)
                .disabled(saved <= 0)

                Button {
                    editingGoal = goal
                } label: {
                    Text("编辑")
                        .font(XMFont.rounded(14, weight: .bold))
                        .foregroundStyle(XMColor.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .glassCard(radius: 20)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 26)
    }

    private func isOverdue(_ goal: Goal) -> Bool {
        guard let d = goal.deadline else { return false }
        return d < DateKey.todayKey() && store.goalSaved(goal.id) < goal.target
    }

    private func statusLine(goal: Goal, saved: Double, remain: Double, done: Bool) -> String {
        if done { return "太棒了，目标已达成！" }
        guard let deadline = goal.deadline else { return "还没有截止日期" }
        let days = daysUntil(deadline)
        if days < 0 { return "已超过计划日期 \(-days) 天" }
        if days == 0 { return "计划今天前完成，还差 \(Money.symbol(remain))" }
        let perDay = remain / Double(days)
        return "计划 \(DateKey.dayLabel(deadline)) 前 · 每天存 \(Money.symbol(perDay))"
    }

    private func daysUntil(_ dayKey: String) -> Int {
        let cal = DateKey.calendar
        let from = cal.startOfDay(for: Date())
        let to = cal.startOfDay(for: DateKey.date(from: dayKey))
        return cal.dateComponents([.day], from: from, to: to).day ?? 0
    }
}

// MARK: - 新建 / 编辑目标

struct GoalEditorSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let goal: Goal?

    @State private var name = ""
    @State private var targetText = ""
    @State private var icon = "🎧"
    @State private var colorHex = "#5856D6"
    @State private var hasDeadline = false
    @State private var deadline = DateKey.addDays(30, to: Date())
    @State private var showDeleteConfirm = false
    @State private var loaded = false

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(goal == nil ? "新建存钱目标" : "编辑目标")
                            .font(XMFont.rounded(20, weight: .heavy))
                            .foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                    }

                    HStack(spacing: 12) {
                        Text(icon)
                            .font(.system(size: 26))
                            .frame(width: 54, height: 54)
                            .background(Color(xmHex: colorHex).opacity(0.18), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                        TextField("想存钱买什么？如：新耳机", text: $name)
                            .font(XMFont.rounded(17, weight: .semibold))
                            .foregroundStyle(XMColor.textPrimary)
                    }
                    .padding(14)
                    .glassCard(radius: 22)

                    block("目标金额") {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("¥").font(XMFont.rounded(20, weight: .bold)).foregroundStyle(XMColor.blue)
                            TextField("0.00", text: $targetText)
                                .keyboardType(.decimalPad)
                                .font(XMFont.amount(32, weight: .heavy))
                                .foregroundStyle(XMColor.textPrimary)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .glassCard(radius: 20)
                    }

                    block("选个图标") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 8), spacing: 8) {
                            ForEach(Defaults.goalIcons, id: \.self) { emoji in
                                Button {
                                    icon = emoji
                                } label: {
                                    Text(emoji)
                                        .font(.system(size: 20))
                                        .frame(width: 38, height: 38)
                                        .background(Color(xmHex: colorHex).opacity(icon == emoji ? 0.24 : 0.07),
                                                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        .overlay {
                                            if icon == emoji {
                                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .strokeBorder(Color(xmHex: colorHex), lineWidth: 1.6)
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    block("主题色") {
                        ScrollView(.horizontal) {
                            HStack(spacing: 10) {
                                ForEach(Defaults.palette, id: \.self) { hex in
                                    Button {
                                        colorHex = hex
                                    } label: {
                                        Circle()
                                            .fill(Color(xmHex: hex))
                                            .frame(width: 30, height: 30)
                                            .overlay {
                                                if colorHex == hex {
                                                    Circle().strokeBorder(Color.white, lineWidth: 2.5).padding(3)
                                                }
                                            }
                                            .overlay {
                                                if colorHex == hex {
                                                    Circle().strokeBorder(Color(xmHex: hex), lineWidth: 2)
                                                }
                                            }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .scrollIndicators(.hidden)
                    }

                    block("截止日期") {
                        VStack(spacing: 10) {
                            Toggle(isOn: $hasDeadline) {
                                Text("设定一个计划完成日期")
                                    .font(XMFont.rounded(15, weight: .semibold))
                                    .foregroundStyle(XMColor.textPrimary)
                            }
                            .tint(Color(xmHex: colorHex))
                            if hasDeadline {
                                HStack {
                                    Text("目标日期")
                                        .font(XMFont.rounded(14, weight: .semibold))
                                        .foregroundStyle(XMColor.textSecondary)
                                    Spacer()
                                    DatePicker("", selection: $deadline, in: Date()..., displayedComponents: .date)
                                        .labelsHidden()
                                        .environment(\.locale, Locale(identifier: "zh_CN"))
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .glassCard(radius: 18)
                    }

                    GlassPrimaryButton(goal == nil ? "开始存钱" : "保存修改", systemImage: "checkmark",
                                       isEnabled: !name.trimmingCharacters(in: .whitespaces).isEmpty && (Double(targetText) ?? 0) > 0) {
                        save()
                    }

                    if goal != nil {
                        Button {
                            showDeleteConfirm = true
                        } label: {
                            Text("删除这个目标")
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
        .confirmationDialog(deleteTitle, isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除目标", role: .destructive) { deleteGoal() }
            Button("取消", role: .cancel) {}
        } message: {
            Text(deleteMessage)
        }
    }

    private var savedAmount: Double { goal.map { store.goalSaved($0.id) } ?? 0 }

    private var refundAccountName: String {
        let acc = store.spendableAccounts.first(where: { !$0.isCredit }) ?? store.spendableAccounts.first
        return acc?.name ?? "资金账户"
    }

    private var deleteTitle: String { "删除「\(goal?.name ?? name)」？" }

    private var deleteMessage: String {
        if savedAmount > 0 {
            return "已存的 \(Money.symbol(savedAmount)) 会自动退回「\(refundAccountName)」，不会丢失；流水记录会保留。"
        }
        return "删除后不可恢复，目标里的钱为 0，不会影响账户余额。"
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
        guard let g = goal else { return }
        name = g.name
        targetText = TxDraft.text(from: g.target)
        icon = g.icon
        colorHex = g.colorHex
        if let d = g.deadline {
            hasDeadline = true
            deadline = max(Date(), DateKey.date(from: d))
        }
    }

    private func save() {
        let error = store.saveGoal(
            id: goal?.id, name: name, target: Double(targetText) ?? 0, icon: icon,
            colorHex: colorHex, deadline: hasDeadline ? deadline : nil
        )
        if let error {
            store.showToast(error, style: .warning)
        } else {
            dismiss()
        }
    }

    private func deleteGoal() {
        guard let id = goal?.id else { return }
        store.deleteGoal(id: id)
        dismiss()
    }
}

// MARK: - 存入 / 取回

struct GoalMoveSheet: View {
    enum Direction { case `in`, out }

    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let goalId: String
    let direction: Direction

    @State private var amountText = ""
    @State private var accountId = ""
    @State private var initialized = false
    @State private var celebrating = false

    private var goal: Goal? { store.goal(goalId) }
    private var amount: Double { Double(amountText) ?? 0 }
    private var saved: Double { store.goalSaved(goalId) }
    private var accent: Color { Color(xmHex: goal?.colorHex ?? "#0A7CFF") }

    var body: some View {
        ZStack {
            AuroraBackground()
            if celebrating {
                celebration
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Text("\(direction == .in ? "存一笔" : "取回") · \(goal?.name ?? "目标")")
                                .font(XMFont.rounded(20, weight: .heavy))
                                .foregroundStyle(XMColor.textPrimary)
                                .lineLimit(1)
                            Spacer()
                            GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                        }

                        // 目标进度概览
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("已存 \(Money.symbol(saved))")
                                Spacer()
                                Text("目标 \(Money.symbol(goal?.target ?? 0))")
                            }
                            .font(XMFont.rounded(13, weight: .semibold))
                            .foregroundStyle(XMColor.textSecondary)
                            TrackBar(progress: (goal?.target ?? 0) > 0 ? saved / (goal?.target ?? 1) : 0, tint: accent, height: 7)
                        }
                        .padding(14)
                        .glassCard(radius: 20)

                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("¥").font(XMFont.rounded(22, weight: .bold)).foregroundStyle(accent)
                            TextField("0.00", text: $amountText)
                                .keyboardType(.decimalPad)
                                .font(XMFont.amount(40, weight: .heavy))
                                .foregroundStyle(XMColor.textPrimary)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                        .glassCard(radius: 24)

                        if direction == .out {
                            Button {
                                amountText = TxDraft.text(from: saved)
                            } label: {
                                Text("全部取回 \(Money.symbol(saved))")
                                    .font(XMFont.rounded(13, weight: .bold))
                                    .foregroundStyle(accent)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .glassCard(radius: 16, interactive: true)
                            }
                            .buttonStyle(.plain)
                        }

                        VStack(alignment: .leading, spacing: 8) {
                            Text(direction == .in ? "从哪个账户扣款" : "取回到哪个账户")
                                .font(XMFont.rounded(13, weight: .semibold))
                                .foregroundStyle(XMColor.textSecondary)
                            ScrollView(.horizontal) {
                                HStack(spacing: 8) {
                                    ForEach(store.spendableAccounts) { acc in
                                        let selected = accountId == acc.id
                                        Button {
                                            accountId = acc.id
                                        } label: {
                                            let core = HStack(spacing: 6) {
                                                Text(acc.icon).font(.system(size: 14))
                                                VStack(alignment: .leading, spacing: 0) {
                                                    Text(acc.name)
                                                        .font(XMFont.rounded(13, weight: .semibold))
                                                        .foregroundStyle(selected ? Color.white : XMColor.textPrimary)
                                                    Text(Money.symbol(store.balance(acc)))
                                                        .font(XMFont.amount(10.5, weight: .medium))
                                                        .foregroundStyle(selected ? Color.white.opacity(0.85) : XMColor.textTertiary)
                                                }
                                            }
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            if selected {
                                                core.background(Capsule().fill(accent))
                                                    .overlay { Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.8) }
                                            } else {
                                                core.glassCard(radius: 20)
                                            }
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                            .scrollIndicators(.hidden)
                        }

                        GlassPrimaryButton(direction == .in ? "确认存入" : "确认取回",
                                           systemImage: direction == .in ? "arrow.down.circle.fill" : "arrow.up.circle.fill",
                                           tint: accent,
                                           isEnabled: amount > 0 && !accountId.isEmpty) {
                            confirm()
                        }

                        Text(direction == .in
                             ? "存钱只是把钱从资金账户转到「存钱罐」，不算支出，净资产不变。"
                             : "取回的钱会回到你选的账户，目标已存金额相应减少。")
                            .font(.system(size: 12))
                            .foregroundStyle(XMColor.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            }
        }
        .onAppear(perform: initialise)
    }

    private var celebration: some View {
        VStack(spacing: 14) {
            Text("🎉").font(.system(size: 72))
            Text("目标达成！")
                .font(XMFont.rounded(30, weight: .heavy))
                .foregroundStyle(XMColor.textPrimary)
            Text("「\(goal?.name ?? "")」存够 \(Money.symbol(goal?.target ?? 0)) 啦\n小得盈满，继续加油")
                .font(.system(size: 15))
                .foregroundStyle(XMColor.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
        }
        .padding(34)
        .frame(maxWidth: 300)
        .glassCard(radius: 34)
        .transition(.scale(scale: 0.7).combined(with: .opacity))
    }

    private func initialise() {
        guard !initialized else { return }
        initialized = true
        if let last = store.settings.lastAccountId, store.spendableAccounts.contains(where: { $0.id == last }) {
            accountId = last
        } else {
            accountId = store.spendableAccounts.first?.id ?? ""
        }
    }

    private func confirm() {
        switch direction {
        case .in:
            switch store.saveToGoal(goalId: goalId, amount: amount, fromAccountId: accountId) {
            case .ok(let completed):
                if completed { celebrate() } else { dismiss() }
            case .insufficient(let message), .failure(let message):
                store.showToast(message, style: .warning)
            }
        case .out:
            switch store.withdrawFromGoal(goalId: goalId, amount: amount, toAccountId: accountId) {
            case .ok:
                dismiss()
            case .insufficient(let message), .failure(let message):
                store.showToast(message, style: .warning)
            }
        }
    }

    private func celebrate() {
        withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { celebrating = true }
        Task {
            try? await Task.sleep(nanoseconds: 1_400_000_000)
            dismiss()
        }
    }
}