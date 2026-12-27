import Foundation

// MARK: - v3.6 家庭账本 2.0：成员角色 / 共同目标 / 共同预算 / AA 结算（纯 Foundation）

enum FamilyRole: String, Codable, CaseIterable, Hashable, Sendable {
    case owner, adult, teen, viewer

    var title: String {
        switch self {
        case .owner: return "管理员"
        case .adult: return "家庭成员"
        case .teen: return "青少年"
        case .viewer: return "只读成员"
        }
    }

    var icon: String {
        switch self {
        case .owner: return "👑"
        case .adult: return "🙋"
        case .teen: return "🧒"
        case .viewer: return "👀"
        }
    }

    var canEdit: Bool { self != .viewer }
    var canManageMembers: Bool { self == .owner }
}

struct FamilyMember: Codable, Hashable, Identifiable, Sendable {
    var id: String
    var name: String
    var role: FamilyRole
    var emoji: String
    var colorHex: String
    var joinedAt: Date

    init(id: String = "", name: String = "", role: FamilyRole = .adult, emoji: String = "🙂",
         colorHex: String = "#5AB8FF", joinedAt: Date = Date()) {
        self.id = id
        self.name = name
        self.role = role
        self.emoji = emoji
        self.colorHex = colorHex
        self.joinedAt = joinedAt
    }
}

struct FamilySettlement: Codable, Hashable, Identifiable, Sendable {
    var id: String
    /// 付款方（欠款人）
    var fromMemberId: String
    /// 收款方（垫付人）
    var toMemberId: String
    var amount: Double
    var date: String
    var note: String
    var settled: Bool

    init(id: String = "", fromMemberId: String = "", toMemberId: String = "", amount: Double = 0,
         date: String = "", note: String = "", settled: Bool = false) {
        self.id = id
        self.fromMemberId = fromMemberId
        self.toMemberId = toMemberId
        self.amount = amount
        self.date = date
        self.note = note
        self.settled = settled
    }
}

struct FamilyLedgerState: Codable, Equatable, Sendable {
    var members: [FamilyMember] = []
    var settlements: [FamilySettlement] = []
    var sharedGoalName: String = ""
    var sharedGoalTarget: Double = 0
    var sharedMonthlyBudget: Double = 0
    var updatedAt: Date = Date()

    init(members: [FamilyMember] = [], settlements: [FamilySettlement] = [], sharedGoalName: String = "",
         sharedGoalTarget: Double = 0, sharedMonthlyBudget: Double = 0, updatedAt: Date = Date()) {
        self.members = members
        self.settlements = settlements
        self.sharedGoalName = sharedGoalName
        self.sharedGoalTarget = sharedGoalTarget
        self.sharedMonthlyBudget = sharedMonthlyBudget
        self.updatedAt = updatedAt
    }
}

struct FamilyBalance: Identifiable, Equatable, Sendable {
    var id: String { memberId }
    var memberId: String
    var name: String
    var emoji: String
    /// 正数 = 别人还应给你；负数 = 你还应付出
    var balance: Double
}

enum FamilyEngine {

    static func member(_ state: FamilyLedgerState, id: String) -> FamilyMember? {
        state.members.first { $0.id == id }
    }

    static func validateMember(name: String, role: FamilyRole, existing: [FamilyMember], editingId: String? = nil) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "写一下成员昵称" }
        guard trimmed.count <= 12 else { return "昵称最多 12 个字" }
        let others = existing.filter { $0.id != editingId }
        if others.contains(where: { $0.name == trimmed }) { return "已经有同名成员了" }
        if role == .owner, others.contains(where: { $0.role == .owner }) { return "家庭里只能有一位管理员" }
        if existing.count >= 12, editingId == nil { return "最多 12 位家庭成员" }
        return nil
    }

    /// 首次使用时确保有一个管理员成员
    static func ensureOwner(_ state: FamilyLedgerState, name: String = "我", now: Date = Date()) -> FamilyLedgerState {
        guard state.members.isEmpty else { return state }
        var s = state
        s.members = [FamilyMember(id: "fm-owner", name: name, role: .owner, emoji: "👑", colorHex: "#5AB8FF", joinedAt: now)]
        s.updatedAt = now
        return s
    }

    static func addMember(_ state: FamilyLedgerState, name: String, role: FamilyRole = .adult,
                          emoji: String = "🙂", colorHex: String = "#5AB8FF", now: Date = Date()) -> (state: FamilyLedgerState, member: FamilyMember?, error: String?) {
        var s = ensureOwner(state, now: now)
        if let err = validateMember(name: name, role: role, existing: s.members) { return (s, nil, err) }
        let m = FamilyMember(id: "fm_" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8).lowercased(),
                             name: name.trimmingCharacters(in: .whitespacesAndNewlines), role: role,
                             emoji: emoji, colorHex: colorHex, joinedAt: now)
        s.members.append(m)
        s.updatedAt = now
        return (s, m, nil)
    }

    static func updateMember(_ state: FamilyLedgerState, id: String, name: String, role: FamilyRole, emoji: String, now: Date = Date()) -> (state: FamilyLedgerState, error: String?) {
        var s = state
        guard let idx = s.members.firstIndex(where: { $0.id == id }) else { return (s, "成员不存在") }
        if let err = validateMember(name: name, role: role, existing: s.members, editingId: id) { return (s, err) }
        s.members[idx].name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        s.members[idx].role = role
        s.members[idx].emoji = emoji
        s.updatedAt = now
        return (s, nil)
    }

    static func removeMember(_ state: FamilyLedgerState, id: String, now: Date = Date()) -> (state: FamilyLedgerState, error: String?) {
        var s = state
        guard let m = s.members.first(where: { $0.id == id }) else { return (s, "成员不存在") }
        if m.role == .owner { return (s, "管理员不能被移除，可以把其他成员设为管理员后再移交") }
        let active = s.settlements.filter { !$0.settled && ($0.fromMemberId == id || $0.toMemberId == id) }
        if !active.isEmpty { return (s, "该成员还有未结清的 AA 款项，先结清再移除") }
        s.members.removeAll { $0.id == id }
        s.updatedAt = now
        return (s, nil)
    }

    static func validateSettlement(_ state: FamilyLedgerState, from: String, to: String, amount: Double, dateKey: String) -> String? {
        guard !state.members.isEmpty else { return "先添加家庭成员" }
        guard state.members.contains(where: { $0.id == from }) else { return "请选择付款成员" }
        guard state.members.contains(where: { $0.id == to }) else { return "请选择收款成员" }
        guard from != to else { return "付款方和收款方不能是同一人" }
        guard amount.isFinite, amount > 0 else { return "AA 金额要大于 0" }
        guard DateKey.isValidKey(dateKey) else { return "请选择有效日期" }
        return nil
    }

    static func addSettlement(_ state: FamilyLedgerState, from: String, to: String, amount: Double,
                              note: String = "", dateKey: String? = nil, now: Date = Date()) -> (state: FamilyLedgerState, settlement: FamilySettlement?, error: String?) {
        var s = ensureOwner(state, now: now)
        let dk = dateKey ?? DateKey.key(from: now)
        let amt = Money.round2(amount)
        if let err = validateSettlement(s, from: from, to: to, amount: amt, dateKey: dk) { return (s, nil, err) }
        let item = FamilySettlement(id: "fs_" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8).lowercased(),
                                    fromMemberId: from, toMemberId: to, amount: amt, date: dk,
                                    note: note.trimmingCharacters(in: .whitespacesAndNewlines), settled: false)
        s.settlements.insert(item, at: 0)
        s.updatedAt = now
        return (s, item, nil)
    }

    static func markSettled(_ state: FamilyLedgerState, settlementId: String, now: Date = Date()) -> FamilyLedgerState {
        var s = state
        guard let idx = s.settlements.firstIndex(where: { $0.id == settlementId }) else { return s }
        s.settlements[idx].settled = true
        s.updatedAt = now
        return s
    }

    static func deleteSettlement(_ state: FamilyLedgerState, settlementId: String, now: Date = Date()) -> FamilyLedgerState {
        var s = state
        s.settlements.removeAll { $0.id == settlementId }
        s.updatedAt = now
        return s
    }

    /// 未结清余额：正 = 应收（别人应给你），负 = 应付（你应给别人）
    static func balances(_ state: FamilyLedgerState) -> [FamilyBalance] {
        var map: [String: Double] = [:]
        for m in state.members { map[m.id] = 0 }
        for s in state.settlements where !s.settled {
            if map[s.fromMemberId] != nil { map[s.fromMemberId, default: 0] -= s.amount }
            if map[s.toMemberId] != nil { map[s.toMemberId, default: 0] += s.amount }
        }
        return state.members.map { m in
            FamilyBalance(memberId: m.id, name: m.name, emoji: m.emoji, balance: Money.round2(map[m.id] ?? 0))
        }
    }

    /// 最少转账次数的 AA 结算建议（只生成建议，确认后由 addSettlement 写入一条结清记录）
    static func suggestedTransfers(_ state: FamilyLedgerState) -> [FamilySettlement] {
        var debtors = balances(state).filter { $0.balance < -0.005 }.map { (id: $0.memberId, amount: -$0.balance) }
        var creditors = balances(state).filter { $0.balance > 0.005 }.map { (id: $0.memberId, amount: $0.balance) }
        debtors.sort { $0.amount > $1.amount }
        creditors.sort { $0.amount > $1.amount }
        var out: [FamilySettlement] = []
        var di = 0, ci = 0
        while di < debtors.count && ci < creditors.count {
            let pay = min(debtors[di].amount, creditors[ci].amount)
            if pay > 0.005 {
                out.append(FamilySettlement(id: "sug-\(di)-\(ci)", fromMemberId: debtors[di].id, toMemberId: creditors[ci].id,
                                            amount: Money.round2(pay), date: DateKey.todayKey(), note: "AA 结算建议", settled: false))
            }
            debtors[di].amount -= pay
            creditors[ci].amount -= pay
            if debtors[di].amount <= 0.005 { di += 1 }
            if creditors[ci].amount <= 0.005 { ci += 1 }
        }
        return out
    }

    static func setSharedGoal(_ state: FamilyLedgerState, name: String, target: Double, now: Date = Date()) -> FamilyLedgerState {
        var s = state
        s.sharedGoalName = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))
        s.sharedGoalTarget = Money.round2(max(0, target))
        s.updatedAt = now
        return s
    }

    static func setSharedBudget(_ state: FamilyLedgerState, monthly: Double, now: Date = Date()) -> FamilyLedgerState {
        var s = state
        s.sharedMonthlyBudget = Money.round2(max(0, monthly))
        s.updatedAt = now
        return s
    }

    /// 合并两台设备的家庭状态：成员按 id 去重；AA 记录按 id 取较新（settled 优先 true）；共同目标取 updatedAt 较新
    static func merge(local: FamilyLedgerState, incoming: FamilyLedgerState) -> FamilyLedgerState {
        var out = local
        var memberIDs = Set(local.members.map(\.id))
        for m in incoming.members where !memberIDs.contains(m.id) {
            out.members.append(m)
            memberIDs.insert(m.id)
        }
        var byID: [String: Int] = [:]
        for (i, s) in out.settlements.enumerated() { byID[s.id] = i }
        for s in incoming.settlements {
            if let i = byID[s.id] {
                if s.settled && !out.settlements[i].settled { out.settlements[i] = s }
            } else {
                out.settlements.append(s)
                byID[s.id] = out.settlements.count - 1
            }
        }
        if incoming.updatedAt > local.updatedAt {
            out.sharedGoalName = incoming.sharedGoalName
            out.sharedGoalTarget = incoming.sharedGoalTarget
            out.sharedMonthlyBudget = incoming.sharedMonthlyBudget
            out.updatedAt = incoming.updatedAt
        }
        if out.members.isEmpty, !incoming.members.isEmpty { out.members = incoming.members }
        return out
    }
}

enum FamilyFileCodec {
    static func encode(_ state: FamilyLedgerState) -> Data {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return (try? enc.encode(state)) ?? Data()
    }

    static func decode(_ raw: Data) -> FamilyLedgerState {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return (try? dec.decode(FamilyLedgerState.self, from: raw)) ?? FamilyLedgerState()
    }
}
