import SwiftUI
import UIKit

// MARK: - v6.0 财务教练 5.0：目标拆解 / 习惯打卡 / 自动周报月报 / 场景化问答

struct CoachV6View: View {
    @Environment(LedgerStore.self) private var store
    @State private var goalName = "心愿基金"
    @State private var goalTarget = "5000"
    @State private var goalSaved = "1200"
    @State private var useDeadline = true
    @State private var deadline = Date().addingTimeInterval(86_400 * 90)
    @State private var reportKind = 0
    @State private var question = ""
    @State private var answer = "点下面的问题，或直接问我「这个月还能花多少」「哪类超支最多」。"
    @AppStorage("xm.coach.checkins.v6") private var checkinRaw = ""

    private var now: Date { Date() }
    private var weekly: CoachReportV6 { FinanceCoachV6.weeklyReport(data: store.data, now: now) }
    private var monthly: CoachReportV6 { FinanceCoachV6.monthlyReport(data: store.data, now: now) }
    private var report: CoachReportV6 { reportKind == 0 ? weekly : monthly }
    private var plan: GoalPlanV6 {
        FinanceCoachV6.goalPlan(target: Double(goalTarget) ?? 0, saved: Double(goalSaved) ?? 0,
                                deadlineKey: useDeadline ? DateKey.key(from: deadline) : nil, now: now)
    }
    private var checkins: Set<String> {
        Set(checkinRaw.split(separator: ",").map { String($0) })
    }
    private var habits: [CoachHabitV6] {
        FinanceCoachV6.habits(data: store.data, now: now, checkins: checkins)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("财务教练 5.0")
                    heroCard
                    goalCard
                    reportCard
                    habitCard
                    qaCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var heroCard: some View {
        HStack(spacing: 12) {
            MascotOrb(emoji: "🧑‍🏫", size: 48, gradientIndex: 4)
            VStack(alignment: .leading, spacing: 3) {
                Text("本周教练评分 \(weekly.score) 分")
                    .font(XMFont.rounded(16, weight: .bold))
                    .foregroundStyle(XMColor.textPrimary)
                Text(weekly.tips.first ?? "记几笔账，教练就能读懂你的消费节奏。")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            V6Tag(text: "离线可解释", color: XMColor.teal, emoji: "🔒")
        }
        .padding(14)
        .glassCard(radius: 24)
    }

    private var goalCard: some View {
        let p = plan
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "目标拆解", trailingText: p.isAchieved ? "已达成 🎉" : "每月存多少能达成")
            HStack(spacing: 8) {
                HubField(placeholder: "目标名称", text: $goalName)
                HubField(placeholder: "目标金额", text: $goalTarget, keyboard: .decimalPad)
            }
            HStack(spacing: 8) {
                HubField(placeholder: "已存金额", text: $goalSaved, keyboard: .decimalPad)
                HStack(spacing: 6) {
                    Text("截止日期")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(XMColor.textSecondary)
                    Toggle("", isOn: $useDeadline).labelsHidden().tint(XMColor.blue)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            if useDeadline {
                DatePicker("截止日期", selection: $deadline, displayedComponents: .date)
                    .font(XMFont.rounded(13.5, weight: .semibold))
                    .foregroundStyle(XMColor.textPrimary)
                    .tint(XMColor.blue)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            V6ProgressRow(title: "\(goalName.isEmpty ? "目标" : goalName)进度",
                          leading: "已存 \(Money.symbol(p.saved)) / \(Money.symbol(p.target))",
                          trailing: "\(Int((p.progress * 100).rounded()))%", progress: p.progress,
                          tint: p.isOverdue ? XMColor.red : XMColor.blue)
            HStack(spacing: 8) {
                V6MetricBox(title: "每月需存", value: Money.symbol(p.monthlyNeeded), tint: XMColor.blue, caption: p.monthsLeft > 0 ? "约 \(p.monthsLeft) 个月" : "")
                V6MetricBox(title: "每周需存", value: Money.symbol(p.weeklyNeeded), tint: XMColor.teal)
                V6MetricBox(title: "每天需存", value: Money.symbol(p.dailyNeeded), tint: XMColor.purple)
            }
            V6InfoBanner(icon: p.isAchieved ? "🎉" : (p.isOverdue ? "⏰" : "🎯"), title: "教练拆解",
                         message: p.message, color: p.isAchieved ? XMColor.green : (p.isOverdue ? XMColor.orange : XMColor.blue))
            GlassSecondaryButton("保存为存钱目标", systemImage: "flag.checkered", tint: XMColor.blue) {
                let name = goalName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, (Double(goalTarget) ?? 0) > 0 else {
                    store.showToast("先填目标名称和金额", style: .warning)
                    return
                }
                if let err = store.saveGoal(id: nil, name: name, target: Double(goalTarget) ?? 0, icon: "🎯", colorHex: "#4FB8FF", deadline: useDeadline ? deadline : nil) {
                    store.showToast(err, style: .warning)
                } else {
                    store.showToast("已保存到存钱目标", style: .success)
                    Haptics.success()
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var reportCard: some View {
        let r = report
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "自动报告", trailingText: r.startKey == r.endKey ? r.startKey : "\(r.startKey.suffix(5)) ~ \(r.endKey.suffix(5))")
            HStack(spacing: 8) {
                V6ChipButton(title: "本周周报", emoji: "🗓️", isSelected: reportKind == 0) { reportKind = 0 }
                V6ChipButton(title: "本月月报", emoji: "📊", isSelected: reportKind == 1) { reportKind = 1 }
                Spacer()
                V6Tag(text: "\(r.score) 分", color: r.score >= 80 ? XMColor.green : (r.score >= 60 ? XMColor.blue : XMColor.orange), emoji: "⭐️")
            }
            HStack(spacing: 8) {
                V6MetricBox(title: "收入", value: Money.symbol(r.income), tint: XMColor.green)
                V6MetricBox(title: "支出", value: Money.symbol(r.expense), tint: XMColor.orange)
                V6MetricBox(title: "结余", value: Money.symbol(r.net), tint: r.net >= 0 ? XMColor.blue : XMColor.red)
            }
            HStack(spacing: 8) {
                V6MetricBox(title: "记账笔数", value: "\(r.txCount) 笔", tint: XMColor.blue)
                V6MetricBox(title: "最大支出", value: r.topCategoryName, tint: XMColor.purple, caption: Money.symbol(r.topCategoryAmount))
                V6MetricBox(title: "结余率", value: "\(Int((max(0, r.savingsRate) * 100).rounded()))%", tint: XMColor.teal)
            }
            if !r.tips.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(Array(r.tips.enumerated()), id: \.offset) { _, tip in
                        Text("• \(tip)")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(XMColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Button {
                UIPasteboard.general.string = r.shareText
                Haptics.success()
                store.showToast("报告文案已复制，可直接分享", style: .success)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.up")
                    Text("复制\(reportKind == 0 ? "周报" : "月报")分享文案")
                }
                .font(XMFont.rounded(14, weight: .bold))
                .foregroundStyle(XMColor.blue)
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(Color.white.opacity(0.58), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.75), lineWidth: 0.8))
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var habitCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "习惯打卡", trailingText: "\(habits.filter(\.done).count) / \(habits.count) 已点亮")
            ForEach(habits) { habit in
                HStack(spacing: 10) {
                    Text(habit.emoji).font(.system(size: 20))
                        .frame(width: 38, height: 38)
                        .background((habit.done ? XMColor.green : XMColor.blue).opacity(0.13), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(habit.title)
                                .font(XMFont.rounded(14, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                            if habit.streak > 0 { V6Tag(text: "连续 \(habit.streak)", color: XMColor.orange, emoji: "🔥") }
                        }
                        Text(habit.detail)
                            .font(.system(size: 11.8, weight: .medium))
                            .foregroundStyle(XMColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    if habit.manual {
                        Button {
                            let key = FinanceCoachV6.reviewCheckinKey(now: now)
                            var set = checkins
                            if set.contains(key) { set.remove(key) } else { set.insert(key) }
                            checkinRaw = set.sorted().joined(separator: ",")
                            Haptics.tap()
                        } label: {
                            Text(habit.done ? "已打卡" : "打卡")
                                .font(XMFont.rounded(12, weight: .bold))
                                .foregroundStyle(habit.done ? .white : XMColor.blue)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(habit.done ? XMColor.green : Color.white.opacity(0.65), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Image(systemName: habit.done ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(habit.done ? XMColor.green : XMColor.textTertiary.opacity(0.5))
                    }
                }
                if habit.id != habits.last?.id { Divider().opacity(0.3) }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var qaCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "场景化问答", trailingText: "本地计算 · 不联网")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(FinanceCoachV6.quickQuestions(), id: \.self) { q in
                        V6ChipButton(title: q, emoji: "💬") { ask(q) }
                    }
                }
            }
            HStack(alignment: .top, spacing: 9) {
                Text("🧑‍🏫").font(.system(size: 22))
                Text(answer)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(XMColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.62), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            HStack(spacing: 8) {
                HubField(placeholder: "问教练：这个月还能花多少？", text: $question)
                Button {
                    ask(question)
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(XMColor.heroGradient, in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func ask(_ raw: String) {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        question = ""
        answer = FinanceCoachV6.answer(q, data: store.data, now: now)
        Haptics.soft()
    }
}

// MARK: - v6.0 家庭共享 3.0：成员角色 / 共同预算与目标 / AA 算法 / 共享账单码 / 家庭月报 / 邀请码

struct FamilyV6View: View {
    @Environment(LedgerStore.self) private var store
    @State private var newMemberName = ""
    @State private var newMemberRole: FamilyRole = .adult
    @State private var budgetText = ""
    @State private var goalNameText = ""
    @State private var goalTargetText = ""
    @State private var formsLoaded = false
    // AA 计算器
    @State private var aaTitle = "周末聚餐"
    @State private var aaTotal = "300"
    @State private var aaMembers: [AAMemberV6] = [
        AAMemberV6(name: "我", paid: 300, weight: 1),
        AAMemberV6(name: "室友 A", paid: 0, weight: 1),
        AAMemberV6(name: "室友 B", paid: 0, weight: 1)
    ]
    // 共享账单码
    @State private var billTitle = "合租水电"
    @State private var billTotal = "240"
    @State private var billPayer = "我"
    @State private var billParticipants = "我、室友 A、室友 B"
    @State private var billCode = ""
    @State private var decodedBill: SharedBillV6?
    @State private var decodeInput = ""
    @State private var decodeError: String?
    @State private var inviteCode = ""

    private var state: FamilyLedgerState { store.familyState }
    private var monthly: FamilyMonthlyReportV6 { FamilyV6Engine.monthlyReport(state: state, data: store.data, now: Date()) }
    private var aaTransfers: [AATransferV6] {
        FamilyV6Engine.settle(total: Double(aaTotal) ?? 0, members: aaMembers)
    }

    var body: some View {
        let report = monthly
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("家庭共享 3.0")
                    overviewCard
                    memberCard
                    budgetGoalCard
                    aaCard
                    billCodeCard
                    reportCard(report)
                    inviteCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            store.ensureFamilyOwner()
            guard !formsLoaded else { return }
            formsLoaded = true
            budgetText = TxDraft.text(from: store.familyState.sharedMonthlyBudget)
            goalNameText = store.familyState.sharedGoalName
            goalTargetText = TxDraft.text(from: store.familyState.sharedGoalTarget)
        }
    }

    private var overviewCard: some View {
        let plus = FamilyPlusEngine.snapshot(state: state)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "👨‍👩‍👧‍👦", size: 48, gradientIndex: 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text("家庭共享 \(state.members.count) 位成员")
                        .font(XMFont.rounded(15, weight: .bold))
                        .foregroundStyle(XMColor.textPrimary)
                    Text(plus.insights.first ?? "添加成员，开启共同预算、AA 与家庭月报。")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                V6MetricBox(title: "家庭月预算", value: Money.symbol(state.sharedMonthlyBudget), tint: XMColor.blue)
                V6MetricBox(title: "本月已花", value: Money.symbol(monthly.used), tint: XMColor.orange)
                V6MetricBox(title: "待结算", value: Money.symbol(plus.pendingAmount), tint: plus.pendingAmount > 0 ? XMColor.red : XMColor.green, caption: "\(plus.pendingCount) 笔")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var memberCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "成员与角色权限", trailingText: "\(state.members.count) 人")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(FamilyV6Engine.permissions()) { p in
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(p.role.icon) \(p.role.title)")
                                .font(XMFont.rounded(12.5, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                            Text(p.summary)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(XMColor.textSecondary)
                                .frame(width: 150, alignment: .leading)
                                .fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: 4) {
                                if p.canAddTx { V6Tag(text: "记账", color: XMColor.green) }
                                if p.canEditBudget { V6Tag(text: "预算", color: XMColor.blue) }
                                if p.canManageMembers { V6Tag(text: "成员", color: XMColor.purple) }
                                if p.canApprove { V6Tag(text: "审批", color: XMColor.orange) }
                            }
                        }
                        .padding(10)
                        .frame(width: 174, alignment: .leading)
                        .background(Color.white.opacity(0.48), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
            }
            if !state.members.isEmpty {
                ForEach(state.members) { m in
                    HStack(spacing: 9) {
                        Text(m.emoji).font(.system(size: 19))
                            .frame(width: 36, height: 36)
                            .background(Color(xmHex: m.colorHex).opacity(0.16), in: Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text(m.name)
                                .font(XMFont.rounded(14, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                            Text("\(m.role.icon) \(m.role.title)")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(XMColor.textSecondary)
                        }
                        Spacer()
                        if m.role != .owner {
                            Button {
                                if let err = store.removeFamilyMember(id: m.id) { store.showToast(err, style: .warning) }
                            } label: {
                                Image(systemName: "minus.circle")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(XMColor.red.opacity(0.85))
                            }
                            .buttonStyle(.plain)
                        } else {
                            V6Tag(text: "管理员", color: XMColor.orange, emoji: "👑")
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            HStack(spacing: 7) {
                HubField(placeholder: "新成员昵称", text: $newMemberName)
                Button {
                    let name = newMemberName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty else {
                        store.showToast("先填成员昵称", style: .warning)
                        return
                    }
                    if let err = store.addFamilyMember(name: name, role: newMemberRole, emoji: "🙂", colorHex: "#5AB8FF") {
                        store.showToast(err, style: .warning)
                    } else {
                        newMemberName = ""
                        Haptics.success()
                    }
                } label: {
                    Image(systemName: "person.badge.plus")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 42, height: 42)
                        .background(XMColor.heroGradient, in: Circle())
                }
                .buttonStyle(.plain)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(FamilyRole.allCases, id: \.self) { r in
                        V6ChipButton(title: r.title, emoji: r.icon, isSelected: newMemberRole == r) { newMemberRole = r }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var budgetGoalCard: some View {
        let plus = FamilyPlusEngine.snapshot(state: state)
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "共同预算与共同目标", trailingText: "按角色管理")
            HStack(spacing: 8) {
                HubField(placeholder: "家庭月预算", text: $budgetText, keyboard: .decimalPad)
                Button("保存") {
                    let v = Double(budgetText) ?? 0
                    store.setFamilySharedBudget(monthly: max(0, v))
                    Haptics.success()
                }
                .font(XMFont.rounded(13.5, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(XMColor.blue, in: Capsule())
                .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                HubField(placeholder: "目标名，如旅行基金", text: $goalNameText)
                HubField(placeholder: "目标金额", text: $goalTargetText, keyboard: .decimalPad)
            }
            Button("保存共同目标") {
                let target = Double(goalTargetText) ?? 0
                let name = goalNameText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, target > 0 else {
                    store.showToast("填写目标名称与目标金额", style: .warning)
                    return
                }
                store.setFamilySharedGoal(name: name, target: target)
                Haptics.success()
            }
            .font(XMFont.rounded(13.5, weight: .bold))
            .foregroundStyle(XMColor.blue)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(Color.white.opacity(0.58), in: Capsule())
            .buttonStyle(.plain)

            if state.sharedGoalTarget > 0 {
                V6ProgressRow(title: "🎯 \(state.sharedGoalName.isEmpty ? "共同目标" : state.sharedGoalName)",
                              leading: "已累计 \(Money.symbol(plus.settledAmount)) / \(Money.symbol(state.sharedGoalTarget))",
                              trailing: "\(Int((plus.goalProgress * 100).rounded()))%",
                              progress: plus.goalProgress, tint: XMColor.blue)
            }
            if state.sharedMonthlyBudget > 0 && !state.members.isEmpty {
                let shares = FamilyV6Engine.splitBudget(total: state.sharedMonthlyBudget, members: state.members)
                VStack(alignment: .leading, spacing: 4) {
                    Text("预算分摊建议（默认均摊）")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(XMColor.textSecondary)
                    ForEach(shares) { share in
                        HStack {
                            Text(share.name).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                            Spacer()
                            Text("\(Money.symbol(share.amount)) · \(Int((share.ratio * 100).rounded()))%")
                                .font(XMFont.amount(12, weight: .semibold))
                                .foregroundStyle(XMColor.textSecondary)
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var aaCard: some View {
        let transfers = aaTransfers
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "AA 分账算法 · 最少转账", trailingText: "支持权重 / 垫付")
            HStack(spacing: 8) {
                HubField(placeholder: "账单名", text: $aaTitle)
                HubField(placeholder: "总金额", text: $aaTotal, keyboard: .decimalPad)
            }
            ForEach(Array(aaMembers.enumerated()), id: \.element.id) { idx, m in
                HStack(spacing: 7) {
                    TextField("昵称", text: Binding(
                        get: { aaMembers[idx].name },
                        set: { aaMembers[idx].name = $0 }
                    ))
                    .font(XMFont.rounded(13, weight: .semibold))
                    .foregroundStyle(XMColor.textPrimary)
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .frame(width: 88)
                    .background(Color.white.opacity(0.56), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    TextField("垫付", text: Binding(
                        get: { TxDraft.text(from: aaMembers[idx].paid) },
                        set: { aaMembers[idx].paid = max(0, Double($0) ?? 0) }
                    ))
                    .keyboardType(.decimalPad)
                    .font(XMFont.amount(13, weight: .semibold))
                    .foregroundStyle(XMColor.textPrimary)
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(Color.white.opacity(0.56), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Stepper("权重 \(String(format: "%.1f", aaMembers[idx].weight)) 倍", value: Binding(
                        get: { aaMembers[idx].weight },
                        set: { aaMembers[idx].weight = min(10, max(0.5, $0)) }
                    ), in: 0.5...10, step: 0.5)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(XMColor.textSecondary)
                    if aaMembers.count > 2 {
                        Button {
                            aaMembers.remove(at: idx)
                        } label: {
                            Image(systemName: "minus.circle.fill").foregroundStyle(XMColor.red.opacity(0.8))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Button {
                aaMembers.append(AAMemberV6(name: "成员 \(aaMembers.count + 1)", paid: 0, weight: 1))
            } label: {
                Label("添加参与人", systemImage: "plus.circle")
                    .font(XMFont.rounded(13, weight: .bold))
                    .foregroundStyle(XMColor.blue)
            }
            .buttonStyle(.plain)

            if transfers.isEmpty {
                Text("当前垫付与应承担金额已平账，不需要转账。")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(transfers) { t in
                    HStack(spacing: 8) {
                        Text(t.fromName).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        Image(systemName: "arrow.right").font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.blue)
                        Text(t.toName).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        Text(Money.symbol(t.amount))
                            .font(XMFont.amount(14, weight: .heavy))
                            .foregroundStyle(XMColor.blue)
                    }
                    .padding(10)
                    .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                Text("共 \(transfers.count) 笔转账即可结清，按权重分摊总金额 \(Money.symbol(Double(aaTotal) ?? 0))。")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(XMColor.textTertiary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var billCodeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "共享账单码", trailingText: "离线复制 / 粘贴")
            HStack(spacing: 8) {
                HubField(placeholder: "账单名称", text: $billTitle)
                HubField(placeholder: "总金额", text: $billTotal, keyboard: .decimalPad)
            }
            HStack(spacing: 8) {
                HubField(placeholder: "垫付人", text: $billPayer)
                HubField(placeholder: "参与人（顿号/逗号分隔）", text: $billParticipants)
            }
            GlassSecondaryButton("生成共享账单码", systemImage: "qrcode", tint: XMColor.blue) {
                let names = billParticipants
                    .replacingOccurrences(of: "，", with: "、")
                    .replacingOccurrences(of: ",", with: "、")
                    .split(separator: "、")
                    .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
                let bill = SharedBillV6(title: billTitle.trimmingCharacters(in: .whitespacesAndNewlines),
                                        total: Double(billTotal) ?? 0,
                                        dateKey: DateKey.todayKey(),
                                        payerName: billPayer.trimmingCharacters(in: .whitespacesAndNewlines),
                                        participants: names)
                guard !bill.title.isEmpty, bill.total > 0, !bill.payerName.isEmpty, !bill.participants.isEmpty else {
                    store.showToast("请把账单名称、金额、垫付人和参与人填完整", style: .warning)
                    return
                }
                billCode = FamilyV6Engine.encodeBill(bill)
                decodedBill = bill
                Haptics.success()
            }
            if !billCode.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        V6Tag(text: "已生成", color: XMColor.green, emoji: "✅")
                        Spacer()
                        Button("复制账单码") {
                            UIPasteboard.general.string = billCode
                            store.showToast("共享账单码已复制", style: .success)
                        }
                        .font(XMFont.rounded(12.5, weight: .bold))
                        .foregroundStyle(XMColor.blue)
                        .buttonStyle(.plain)
                    }
                    Text(billCode)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(XMColor.textSecondary)
                        .lineLimit(4)
                        .textSelection(.enabled)
                        .padding(9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.52), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
            Divider().opacity(0.3)
            Text("解析别人发来的账单码")
                .font(XMFont.rounded(13.5, weight: .bold))
                .foregroundStyle(XMColor.textPrimary)
            HStack(spacing: 8) {
                HubField(placeholder: "粘贴 LDG6-BILL-… 账单码", text: $decodeInput)
                Button("解析") {
                    if let bill = FamilyV6Engine.decodeBill(decodeInput) {
                        decodedBill = bill
                        decodeError = nil
                        Haptics.success()
                    } else {
                        decodedBill = nil
                        decodeError = "账单码无效或已损坏，请确认复制完整。"
                    }
                }
                .font(XMFont.rounded(13.5, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(XMColor.blue, in: Capsule())
                .buttonStyle(.plain)
            }
            if let err = decodeError {
                Text(err).font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.orange)
            }
            if let bill = decodedBill {
                V6InfoBanner(icon: "🧾", title: "\(bill.title) · \(Money.symbol(bill.total))",
                             message: bill.summary + (bill.note.isEmpty ? "" : " · \(bill.note)"),
                             color: XMColor.teal)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func reportCard(_ r: FamilyMonthlyReportV6) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "家庭月报", trailingText: r.ym)
            HStack(spacing: 8) {
                V6MetricBox(title: "家庭预算", value: Money.symbol(r.sharedBudget), tint: XMColor.blue)
                V6MetricBox(title: "本月支出", value: Money.symbol(r.used), tint: XMColor.orange)
                V6MetricBox(title: "预算剩余", value: Money.symbol(r.remaining), tint: r.remaining >= 0 ? XMColor.green : XMColor.red)
            }
            if !r.lines.isEmpty {
                ForEach(r.lines) { line in
                    HStack(spacing: 8) {
                        Text(line.emoji).font(.system(size: 16))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(line.name) · \(line.roleTitle)")
                                .font(XMFont.rounded(13, weight: .semibold))
                                .foregroundStyle(XMColor.textPrimary)
                            Text("垫付 \(Money.symbol(line.fronted)) · 应付 \(Money.symbol(line.owed))")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(XMColor.textSecondary)
                        }
                        Spacer()
                        Text(Money.symbol(line.net))
                            .font(XMFont.amount(12.5, weight: .bold))
                            .foregroundStyle(line.net >= 0 ? XMColor.green : XMColor.red)
                    }
                }
            }
            Text(r.summary)
                .font(.system(size: 12.3, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                UIPasteboard.general.string = r.summary
                store.showToast("家庭月报已复制", style: .success)
            } label: {
                Label("复制家庭月报", systemImage: "doc.on.doc")
                    .font(XMFont.rounded(13.5, weight: .bold))
                    .foregroundStyle(XMColor.blue)
                    .frame(maxWidth: .infinity, minHeight: 40)
                    .background(Color.white.opacity(0.58), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var inviteCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "家庭邀请码", trailingText: "分享给家人")
            Text("邀请码只包含家庭名称、成员昵称与共同预算 / 目标，不包含任何账单明细。")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            GlassSecondaryButton("生成家庭邀请码", systemImage: "person.2.wave.2", tint: XMColor.purple) {
                let owner = store.data.settings.nickname == "Ledger 用户" ? "我" : store.data.settings.nickname
                if let code = FamilyV6Engine.encodeInvite(state: store.familyState, ownerName: owner) {
                    inviteCode = code
                    Haptics.success()
                }
            }
            if !inviteCode.isEmpty {
                Text(inviteCode)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(XMColor.textSecondary)
                    .lineLimit(3)
                    .textSelection(.enabled)
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.52), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Button("复制邀请码") {
                    UIPasteboard.general.string = inviteCode
                    store.showToast("家庭邀请码已复制", style: .success)
                }
                .font(XMFont.rounded(12.5, weight: .bold))
                .foregroundStyle(XMColor.purple)
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }
}