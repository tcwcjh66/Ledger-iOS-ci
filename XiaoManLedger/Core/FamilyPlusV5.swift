import Foundation

// MARK: - v5.0 家庭共享 2.0：贡献榜 / 权限矩阵 / 结算进度 / 共同目标智能分摊

struct FamilyContribution: Identifiable, Equatable, Sendable {
    var memberId: String
    var name: String
    var emoji: String
    var roleTitle: String
    var fronted: Double
    var owed: Double
    var net: Double
    var id: String { memberId }
}

struct FamilyPermissionRow: Identifiable, Equatable, Sendable {
    var id: String { role.rawValue }
    var role: FamilyRole
    var canEdit: Bool
    var canManageMembers: Bool
    var canSettle: Bool
    var canViewReport: Bool
    var summary: String
}

struct FamilyPlusSnapshot: Equatable, Sendable {
    var memberCount: Int
    var pendingCount: Int
    var pendingAmount: Double
    var settledCount: Int
    var settledAmount: Double
    var settlementRate: Double
    var goalName: String
    var goalTarget: Double
    var goalProgress: Double
    var sharedBudget: Double
    var budgetPerMember: Double
    var contributions: [FamilyContribution]
    var balances: [FamilyBalance]
    var suggestions: [FamilySettlement]
    var permissions: [FamilyPermissionRow]
    var insights: [String]
}

enum FamilyPlusEngine {

    static func snapshot(state: FamilyLedgerState) -> FamilyPlusSnapshot {
        let members = state.members
        let settlements = state.settlements
        let pending = settlements.filter { !$0.settled }
        let settled = settlements.filter { $0.settled }
        let pendingAmount = Money.round2(pending.reduce(0) { $0 + $1.amount })
        let settledAmount = Money.round2(settled.reduce(0) { $0 + $1.amount })
        let totalCount = max(1, settlements.count)
        let rate = Double(settled.count) / Double(totalCount)

        let contributions: [FamilyContribution] = members.map { m in
            let fronted = Money.round2(settlements.filter { $0.toMemberId == m.id }.reduce(0) { $0 + $1.amount })
            let owed = Money.round2(settlements.filter { $0.fromMemberId == m.id }.reduce(0) { $0 + $1.amount })
            return FamilyContribution(memberId: m.id, name: m.name, emoji: m.emoji, roleTitle: m.role.title,
                                      fronted: fronted, owed: owed, net: Money.round2(fronted - owed))
        }
        .sorted { ($0.fronted, $0.name) > ($1.fronted, $1.name) }

        let balances = FamilyEngine.balances(state)
        let suggestions = FamilyEngine.suggestedTransfers(state)
        let goalProgress = state.sharedGoalTarget > 0 ? min(1, max(0, settledAmount / state.sharedGoalTarget)) : 0
        let perMember = members.isEmpty || state.sharedMonthlyBudget <= 0 ? 0 : Money.round2(state.sharedMonthlyBudget / Double(members.count))

        var insights: [String] = []
        if members.isEmpty {
            insights.append("还没有家庭成员，先添加成员再开启 AA 结算与共同目标。")
        } else {
            insights.append("共 \(members.count) 位成员，已结清 \(settled.count) 笔、待结算 \(pending.count) 笔，结算完成率 \(Int((rate * 100).rounded()))%。")
            if let top = contributions.first(where: { $0.fronted > 0 }) {
                insights.append("\(top.emoji) \(top.name) 累计垫付 \(Money.symbol(top.fronted))，是家庭的「买单王」。")
            }
            if state.sharedGoalTarget > 0 {
                insights.append("共同目标「\(state.sharedGoalName.isEmpty ? "未命名" : state.sharedGoalName)」进度 \(Int((goalProgress * 100).rounded()))%，已结清 \(Money.symbol(settledAmount)) / \(Money.symbol(state.sharedGoalTarget))。")
            } else {
                insights.append("还没有设置共同目标，可以设置「旅行基金」「家庭应急金」等，让结清金额自动累计进度。")
            }
            if state.sharedMonthlyBudget > 0 {
                insights.append("家庭月预算 \(Money.symbol(state.sharedMonthlyBudget))，按 \(members.count) 人平摊每人约 \(Money.symbol(perMember))。")
            }
        }

        let permissions: [FamilyPermissionRow] = FamilyRole.allCases.map { role in
            let canEdit = role.canEdit
            let canManage = role.canManageMembers
            let canSettle = role != .viewer
            return FamilyPermissionRow(role: role, canEdit: canEdit, canManageMembers: canManage, canSettle: canSettle,
                                       canViewReport: true,
                                       summary: role == .owner ? "全部权限 · 可管理成员与目标"
                                            : role == .adult ? "可记账、发起结算、查看报表"
                                            : role == .teen ? "可记自己的账、参与结算"
                                            : "只读查看家庭账本与报表")
        }

        return FamilyPlusSnapshot(memberCount: members.count, pendingCount: pending.count, pendingAmount: pendingAmount,
                                  settledCount: settled.count, settledAmount: settledAmount, settlementRate: rate,
                                  goalName: state.sharedGoalName, goalTarget: state.sharedGoalTarget, goalProgress: goalProgress,
                                  sharedBudget: state.sharedMonthlyBudget, budgetPerMember: perMember,
                                  contributions: contributions, balances: balances, suggestions: suggestions,
                                  permissions: permissions, insights: insights)
    }
}