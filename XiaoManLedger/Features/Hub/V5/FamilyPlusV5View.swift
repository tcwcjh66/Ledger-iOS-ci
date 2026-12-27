import SwiftUI

// MARK: - v5.0 家庭共享 2.0：贡献榜 / 权限矩阵 / 共同目标 / 智能分摊结算

struct FamilyPlusV5View: View {
    @Environment(LedgerStore.self) private var store
    @State private var goalName = ""
    @State private var goalTargetText = ""
    @State private var budgetText = ""
    @State private var loaded = false

    private var snapshot: FamilyPlusSnapshot { FamilyPlusEngine.snapshot(state: store.familyState) }
    private var pending: [FamilySettlement] { store.familyState.settlements.filter { !$0.settled } }

    var body: some View {
        let s = snapshot
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("家庭共享 2.0")
                    heroCard(s)
                    insightsCard(s)
                    contributionsCard(s)
                    goalCard(s)
                    settlementCard(s)
                    permissionCard(s)
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            store.ensureFamilyOwner()
            guard !loaded else { return }
            loaded = true
            goalName = store.familyState.sharedGoalName
            goalTargetText = store.familyState.sharedGoalTarget > 0 ? String(format: "%.0f", store.familyState.sharedGoalTarget) : ""
            budgetText = store.familyState.sharedMonthlyBudget > 0 ? String(format: "%.0f", store.familyState.sharedMonthlyBudget) : ""
        }
    }

    private func heroCard(_ s: FamilyPlusSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                MascotOrb(emoji: "👨‍👩‍👧‍👦", size: 46, gradientIndex: 4)
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(s.memberCount) 位家庭成员").font(XMFont.rounded(18, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("已结清 \(s.settledCount) 笔 · 待结算 \(s.pendingCount) 笔").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
                Spacer()
                FunPill(text: "\(Int((s.settlementRate * 100).rounded()))% 完成", emoji: "✅", index: 1)
            }
            ProgressView(value: s.settlementRate).tint(XMColor.blue)
            HStack(spacing: 8) {
                statBox("待结算金额", Money.symbol(s.pendingAmount), s.pendingAmount > 0 ? XMColor.orange : XMColor.green)
                statBox("已结清金额", Money.symbol(s.settledAmount), XMColor.blue)
                statBox("人均月预算", s.budgetPerMember > 0 ? Money.symbol(s.budgetPerMember) : "未设置", XMColor.purple)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func insightsCard(_ s: FamilyPlusSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "家庭洞察", trailingText: "2.0 新引擎")
            ForEach(Array(s.insights.enumerated()), id: \.offset) { _, line in
                HStack(alignment: .top, spacing: 7) {
                    Text("•").font(.system(size: 13, weight: .heavy)).foregroundStyle(XMColor.blue)
                    Text(line).font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textPrimary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func contributionsCard(_ s: FamilyPlusSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "贡献榜", trailingText: "按累计垫付排序")
            ForEach(Array(s.contributions.enumerated()), id: \.element.id) { idx, c in
                HStack(spacing: 10) {
                    Text(idx == 0 ? "🥇" : (idx == 1 ? "🥈" : (idx == 2 ? "🥉" : "\(idx + 1)")))
                        .font(.system(size: 15, weight: .bold)).frame(width: 26)
                    Text(c.emoji).font(.system(size: 22))
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(c.name).font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Text(c.roleTitle).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                                .padding(.horizontal, 6).padding(.vertical, 2).background(Color.white.opacity(0.6), in: Capsule())
                        }
                        Text("垫付 \(Money.symbol(c.fronted)) · 应付 \(Money.symbol(c.owed))").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    }
                    Spacer()
                    Text(c.net >= 0 ? "+\(Money.symbol(c.net))" : "-\(Money.symbol(abs(c.net)))")
                        .font(XMFont.amount(13.5, weight: .bold)).foregroundStyle(c.net >= 0 ? XMColor.green : XMColor.red)
                }
                if idx < s.contributions.count - 1 { Divider().opacity(0.3) }
            }
            if s.contributions.isEmpty {
                Text("还没有成员，先回到家庭账本添加成员吧。").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func goalCard(_ s: FamilyPlusSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "共同目标 & 月预算", trailingText: s.goalTarget > 0 ? "\(Int((s.goalProgress * 100).rounded()))%" : "未设置")
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("目标名称").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    TextField("例如 家庭旅行基金", text: $goalName)
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                }
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text("目标金额").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    TextField("5000", text: $goalTargetText).keyboardType(.decimalPad)
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                }
                .padding(10).frame(width: 110, alignment: .leading)
                .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            if s.goalTarget > 0 {
                ProgressView(value: s.goalProgress).tint(XMColor.mint)
                Text("\(s.goalName.isEmpty ? "共同目标" : s.goalName)：已结清 \(Money.symbol(s.settledAmount)) / 目标 \(Money.symbol(s.goalTarget))")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            }
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("家庭月预算").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    TextField("例如 6000", text: $budgetText).keyboardType(.decimalPad)
                        .font(.system(size: 14, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                }
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Button {
                    store.setFamilySharedGoal(name: goalName.trimmingCharacters(in: .whitespaces), target: Double(goalTargetText) ?? 0)
                    store.setFamilySharedBudget(monthly: Double(budgetText) ?? 0)
                    store.showToast("共同目标与家庭预算已保存", style: .success)
                    Haptics.success()
                } label: {
                    Text("保存")
                        .font(XMFont.rounded(14, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 20).frame(height: 52)
                        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func settlementCard(_ s: FamilyPlusSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "智能分摊结算", trailingText: s.suggestions.isEmpty ? "无需结算" : "\(s.suggestions.count) 条建议")
            if s.suggestions.isEmpty {
                Text("当前成员之间已经两清，或者还没有需要分摊的账。").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(s.suggestions, id: \.id) { sug in
                    let from = FamilyEngine.member(store.familyState, id: sug.fromMemberId)
                    let to = FamilyEngine.member(store.familyState, id: sug.toMemberId)
                    HStack(spacing: 8) {
                        Text(from?.emoji ?? "🙂").font(.system(size: 18))
                        Text(from?.name ?? "成员").font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        Image(systemName: "arrow.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                        Text(to?.emoji ?? "🙂").font(.system(size: 18))
                        Text(to?.name ?? "成员").font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        Text(Money.symbol(sug.amount)).font(XMFont.amount(14, weight: .bold)).foregroundStyle(XMColor.blue)
                        Button {
                            _ = store.addFamilySettlement(from: sug.fromMemberId, to: sug.toMemberId, amount: sug.amount, note: "智能分摊结算")
                            store.showToast("已记录结算，待确认收款", style: .success)
                            Haptics.success()
                        } label: {
                            Text("记录")
                                .font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                                .padding(.horizontal, 11).padding(.vertical, 6)
                                .background(XMColor.heroGradient, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if !pending.isEmpty {
                Divider().opacity(0.4)
                Text("待确认收款").font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                ForEach(pending) { item in
                    let from = FamilyEngine.member(store.familyState, id: item.fromMemberId)
                    let to = FamilyEngine.member(store.familyState, id: item.toMemberId)
                    HStack(spacing: 8) {
                        Text("\(from?.emoji ?? "🙂") \(from?.name ?? "成员") → \(to?.emoji ?? "🙂") \(to?.name ?? "成员")")
                            .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        Spacer()
                        Text(Money.symbol(item.amount)).font(XMFont.amount(13, weight: .bold)).foregroundStyle(XMColor.orange)
                        Button {
                            store.markFamilySettlementSettled(id: item.id)
                            store.showToast("已标记结清", style: .success)
                            Haptics.success()
                        } label: {
                            Text("结清").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.blue)
                                .padding(.horizontal, 10).padding(.vertical, 5).background(Color.white.opacity(0.7), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func permissionCard(_ s: FamilyPlusSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "角色权限矩阵", trailingText: "\(s.permissions.count) 种角色")
            ForEach(s.permissions) { row in
                HStack(spacing: 8) {
                    Text("\(row.role.icon) \(row.role.title)").font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.textPrimary).frame(width: 92, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.summary).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
                        HStack(spacing: 5) {
                            permTag("记账", row.canEdit)
                            permTag("成员", row.canManageMembers)
                            permTag("结算", row.canSettle)
                            permTag("报表", row.canViewReport)
                        }
                    }
                    Spacer(minLength: 0)
                }
                if row.id != s.permissions.last?.id { Divider().opacity(0.3) }
            }
            NavigationLink(value: HubDestination.familyCenter) {
                Text("进入家庭账本 · 管理成员").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.blue)
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(Color.white.opacity(0.6), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func permTag(_ title: String, _ on: Bool) -> some View {
        Text((on ? "✓ " : "✕ ") + title)
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(on ? XMColor.green : XMColor.textTertiary)
            .padding(.horizontal, 5).padding(.vertical, 1.5)
            .background((on ? XMColor.green : XMColor.gray).opacity(0.12), in: Capsule())
    }

    private func statBox(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            Text(value).font(XMFont.amount(14, weight: .bold)).foregroundStyle(color).minimumScaleFactor(0.6).lineLimit(1)
        }
        .padding(9).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}