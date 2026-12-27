import Foundation

// MARK: - v6.0 家庭共享 3.0：角色权限、分摊算法、AA 结算、共享账单码、家庭月报与家庭邀请码（纯 Foundation）

struct FamilyPermissionV6: Identifiable, Equatable, Sendable {
    var id: String { role.rawValue }
    var role: FamilyRole
    var canView: Bool
    var canAddTx: Bool
    var canEditBudget: Bool
    var canManageMembers: Bool
    var canExport: Bool
    var canApprove: Bool
    var summary: String
}

struct AAMemberV6: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var paid: Double
    var weight: Double = 1

    init(id: String = UUID().uuidString, name: String, paid: Double = 0, weight: Double = 1) {
        self.id = id
        self.name = name
        self.paid = paid
        self.weight = max(0.01, weight)
    }
}

struct AATransferV6: Identifiable, Equatable, Sendable {
    var id: String
    var fromName: String
    var toName: String
    var amount: Double
    var note: String
}

struct FamilyBudgetShareV6: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var amount: Double
    var ratio: Double
}

struct SharedBillV6: Codable, Equatable, Sendable {
    var id: String
    var title: String
    var total: Double
    var dateKey: String
    var payerName: String
    var participants: [String]
    var note: String
    var version: Int = 1

    init(id: String = UUID().uuidString, title: String, total: Double, dateKey: String,
         payerName: String, participants: [String], note: String = "", version: Int = 1) {
        self.id = id
        self.title = title
        self.total = total
        self.dateKey = dateKey
        self.payerName = payerName
        self.participants = participants
        self.note = note
        self.version = version
    }

    var perPerson: Double {
        guard !participants.isEmpty else { return 0 }
        return Money.round2(total / Double(participants.count))
    }

    var summary: String {
        let names = participants.joined(separator: "、")
        return "\(title) · \(Money.symbol(total)) · \(payerName) 垫付 · \(participants.count) 人平摊（每人 \(Money.symbol(perPerson))：\(names)）"
    }
}

struct FamilyInviteV6: Codable, Equatable, Sendable {
    var version: Int = 1
    var familyName: String
    var ownerName: String
    var memberNames: [String]
    var sharedGoalName: String
    var sharedGoalTarget: Double
    var sharedMonthlyBudget: Double
    var createdAt: Date
}

struct FamilyContributionLineV6: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var emoji: String
    var roleTitle: String
    var fronted: Double
    var owed: Double
    var net: Double
}

struct FamilyMonthlyReportV6: Equatable, Sendable {
    var ym: String
    var memberCount: Int
    var sharedBudget: Double
    var used: Double
    var remaining: Double
    var usedRatio: Double
    var goalName: String
    var goalTarget: Double
    var goalProgress: Double
    var pendingSettlementAmount: Double
    var pendingSettlementCount: Int
    var topContributorName: String
    var lines: [FamilyContributionLineV6]
    var summary: String
}

enum FamilyV6Engine {

    static let billPrefix = "LDG6-BILL-"
    static let invitePrefix = "LDG6-FAM-"

    // MARK: 权限

    static func permissions() -> [FamilyPermissionV6] {
        FamilyRole.allCases.map { role in
            let add = role.canEdit
            let manage = role.canManageMembers
            let budget = role == .owner || role == .adult
            let export = role != .viewer
            let approve = role == .owner
            let summary: String
            switch role {
            case .owner: summary = "全部权限：成员管理、预算设置、审批与导出"
            case .adult: summary = "可记账、设共同预算、导出月报；不能管理成员"
            case .teen: summary = "可记账与查看，预算和成员管理由管理员负责"
            case .viewer: summary = "只读查看，不能修改任何数据"
            }
            return FamilyPermissionV6(role: role, canView: true, canAddTx: add, canEditBudget: budget,
                                      canManageMembers: manage, canExport: export, canApprove: approve,
                                      summary: summary)
        }
    }

    static func canApprove(role: FamilyRole) -> Bool { role == .owner }
    static func canEditBudget(role: FamilyRole) -> Bool { role == .owner || role == .adult }

    // MARK: 预算分摊 & AA 算法

    static func splitBudget(total: Double, members: [FamilyMember], weights: [String: Double] = [:]) -> [FamilyBudgetShareV6] {
        let amount = Money.round2(max(0, total))
        guard !members.isEmpty else { return [] }
        let rawWeights = members.map { max(0.01, weights[$0.id] ?? 1) }
        let sum = rawWeights.reduce(0, +)
        var shares: [Double] = rawWeights.map { Money.round2(amount * $0 / sum) }
        let diff = Money.round2(amount - shares.reduce(0, +))
        if let last = shares.indices.last { shares[last] = Money.round2(shares[last] + diff) }
        return zip(members, shares).map { m, share in
            FamilyBudgetShareV6(id: m.id, name: m.name, amount: share, ratio: amount > 0 ? share / amount : 0)
        }
    }

    /// 通用 AA 结算：按权重应承担 total，结合每个人实际垫付 paid，贪心生成最少转账
    static func settle(total: Double, members: [AAMemberV6]) -> [AATransferV6] {
        let total = Money.round2(max(0, total))
        guard total > 0.005, members.count >= 1 else { return [] }
        let weights = members.map { max(0.01, $0.weight) }
        let weightSum = weights.reduce(0, +)
        guard weightSum > 0 else { return [] }
        var net: [Double] = zip(members, weights).map { m, w in
            let owed = total * w / weightSum
            return m.paid - owed
        }
        var debtorIdx = members.indices.filter { net[$0] < -0.005 }.sorted { net[$0] < net[$1] }
        var creditorIdx = members.indices.filter { net[$0] > 0.005 }.sorted { net[$0] > net[$1] }
        var out: [AATransferV6] = []
        var di = 0
        var ci = 0
        var guardCount = 0
        while di < debtorIdx.count && ci < creditorIdx.count && guardCount < 500 {
            guardCount += 1
            let d = debtorIdx[di]
            let c = creditorIdx[ci]
            let owe = -net[d]
            let credit = net[c]
            let transfer = Money.round2(min(owe, credit))
            if transfer > 0.005 {
                out.append(AATransferV6(id: "\(members[d].id)->\(members[c].id)-\(out.count)",
                                        fromName: members[d].name, toName: members[c].name,
                                        amount: transfer, note: "AA 分摊结算"))
                net[d] = Money.round2(net[d] + transfer)
                net[c] = Money.round2(net[c] - transfer)
            } else {
                if owe <= 0.005 { di += 1 }
                if credit <= 0.005 { ci += 1 }
                continue
            }
            if -net[d] <= 0.005 { di += 1 }
            if net[c] <= 0.005 { ci += 1 }
        }
        return out
    }

    // MARK: 共享账单码 / 家庭邀请码

    static func encodeBill(_ bill: SharedBillV6) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(bill) else { return "" }
        return billPrefix + base64URLEncode(data)
    }

    static func decodeBill(_ raw: String) -> SharedBillV6? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(billPrefix) else { return nil }
        let payload = String(trimmed.dropFirst(billPrefix.count))
        guard let data = base64URLDecode(payload) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let bill = try? decoder.decode(SharedBillV6.self, from: data) else { return nil }
        guard !bill.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              bill.total.isFinite, bill.total >= 0, bill.total < 100_000_000,
              !bill.payerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !bill.participants.isEmpty else { return nil }
        return bill
    }

    static func encodeInvite(state: FamilyLedgerState, ownerName: String, familyName: String = "我的家庭") -> String? {
        let invite = FamilyInviteV6(
            familyName: familyName, ownerName: ownerName,
            memberNames: state.members.map(\.name),
            sharedGoalName: state.sharedGoalName, sharedGoalTarget: state.sharedGoalTarget,
            sharedMonthlyBudget: state.sharedMonthlyBudget, createdAt: Date()
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(invite) else { return nil }
        return invitePrefix + base64URLEncode(data)
    }

    static func decodeInvite(_ raw: String) -> FamilyInviteV6? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(invitePrefix) else { return nil }
        guard let data = base64URLDecode(String(trimmed.dropFirst(invitePrefix.count))) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let invite = try? decoder.decode(FamilyInviteV6.self, from: data) else { return nil }
        guard !invite.ownerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              invite.sharedGoalTarget.isFinite, invite.sharedGoalTarget >= 0,
              invite.sharedMonthlyBudget.isFinite, invite.sharedMonthlyBudget >= 0,
              invite.memberNames.count <= 32 else { return nil }
        return invite
    }

    // MARK: 家庭月报

    static func monthlyReport(state: FamilyLedgerState, data: LedgerData, now: Date = Date()) -> FamilyMonthlyReportV6 {
        let ym = DateKey.currentYM(now: now)
        let plus = FamilyPlusEngine.snapshot(state: state)
        let stats = LedgerMath.monthStats(ym, txs: data.transactions)
        let used = stats.expense
        let budget = Money.round2(max(0, state.sharedMonthlyBudget))
        let remaining = Money.round2(budget - used)
        let ratio = budget > 0 ? used / budget : 0
        let lines = plus.contributions.map { c in
            FamilyContributionLineV6(id: c.memberId, name: c.name, emoji: c.emoji, roleTitle: c.roleTitle,
                                     fronted: c.fronted, owed: c.owed, net: c.net)
        }
        let top = lines.first(where: { $0.fronted > 0 })?.name ?? "暂无"
        var parts: [String] = []
        parts.append("\(DateKey.year(of: ym)) 年 \(DateKey.month(of: ym)) 月家庭月报")
        parts.append("成员 \(state.members.count) 位 · 共同预算 \(Money.symbol(budget)) · 本月支出 \(Money.symbol(used))")
        if budget > 0 {
            parts.append(remaining >= 0 ? "预算还剩 \(Money.symbol(remaining))（已用 \(Int((ratio * 100).rounded()))%）" : "预算超支 \(Money.symbol(-remaining))")
        }
        parts.append("待结算 \(plus.pendingCount) 笔，共 \(Money.symbol(plus.pendingAmount))；累计垫付最多：\(top)")
        if state.sharedGoalTarget > 0 {
            parts.append("共同目标「\(state.sharedGoalName.isEmpty ? "未命名" : state.sharedGoalName)」已累计 \(Money.symbol(plus.settledAmount)) / \(Money.symbol(state.sharedGoalTarget))（\(Int((plus.goalProgress * 100).rounded()))%）")
        }
        return FamilyMonthlyReportV6(
            ym: ym, memberCount: state.members.count, sharedBudget: budget, used: used, remaining: remaining,
            usedRatio: ratio, goalName: state.sharedGoalName, goalTarget: state.sharedGoalTarget,
            goalProgress: plus.goalProgress, pendingSettlementAmount: plus.pendingAmount,
            pendingSettlementCount: plus.pendingCount, topContributorName: top, lines: lines,
            summary: parts.joined(separator: "\n")
        )
    }

    // MARK: Base64URL

    static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func base64URLDecode(_ text: String) -> Data? {
        var s = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let rem = s.count % 4
        if rem == 1 { return nil }
        if rem > 0 { s += String(repeating: "=", count: 4 - rem) }
        return Data(base64Encoded: s)
    }
}