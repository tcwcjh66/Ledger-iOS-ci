import Foundation

// MARK: - v3.7 家庭 2.0：贡献排行榜 + 家庭月报（纯 Foundation）

struct FamilyLeaderboardEntry: Identifiable, Equatable, Sendable {
    var id: String { memberId }
    var memberId: String
    var name: String
    var emoji: String
    var colorHex: String
    var role: FamilyRole
    var paidTotal: Double      // 帮大家垫付的金额
    var shareTotal: Double     // 应该承担 / 欠大家的金额
    var settledCount: Int
    var rank: Int
}

struct FamilyMonthlyReport: Equatable, Sendable {
    var ym: String
    var totalAmount: Double
    var settledAmount: Double
    var unsettledAmount: Double
    var settlementCount: Int
    var topMemberName: String
    var topMemberEmoji: String
    var perPerson: Double
    var summary: String
}

extension FamilyEngine {

    static func leaderboard(_ state: FamilyLedgerState) -> [FamilyLeaderboardEntry] {
        let members = state.members
        let active = state.settlements.filter { !$0.settled }
        var rows: [FamilyLeaderboardEntry] = members.map { m in
            let paid = state.settlements.filter { $0.toMemberId == m.id }.reduce(0) { $0 + $1.amount }
            let share = active.filter { $0.fromMemberId == m.id }.reduce(0) { $0 + $1.amount }
            let settled = state.settlements.filter { $0.settled && ($0.fromMemberId == m.id || $0.toMemberId == m.id) }.count
            return FamilyLeaderboardEntry(memberId: m.id, name: m.name, emoji: m.emoji, colorHex: m.colorHex,
                                          role: m.role, paidTotal: Money.round2(paid), shareTotal: Money.round2(share),
                                          settledCount: settled, rank: 0)
        }
        rows.sort { a, b in
            if a.paidTotal != b.paidTotal { return a.paidTotal > b.paidTotal }
            if a.settledCount != b.settledCount { return a.settledCount > b.settledCount }
            return a.memberId < b.memberId
        }
        for i in rows.indices { rows[i].rank = i + 1 }
        return rows
    }

    static func monthlyReport(_ state: FamilyLedgerState, ym: String) -> FamilyMonthlyReport {
        let month = state.settlements.filter { $0.date.hasPrefix(ym) }
        let total = month.reduce(0) { $0 + $1.amount }
        let settled = month.filter(\.settled).reduce(0) { $0 + $1.amount }
        let active = month.filter { !$0.settled }
        var paidByMember: [String: Double] = [:]
        for s in month { paidByMember[s.toMemberId, default: 0] += s.amount }
        let topID = paidByMember.max { $0.value < $1.value }?.key
        let top = state.members.first { $0.id == topID }
        let count = max(1, state.members.count)
        let per = Money.round2(total / Double(count))
        let topText: String
        if let top, (paidByMember[top.id] ?? 0) > 0 {
            topText = "本月垫付最多的是 \(top.emoji) \(top.name)（\(Money.symbol(Money.round2(paidByMember[top.id] ?? 0)))）"
        } else {
            topText = "本月还没有垫付记录"
        }
        let summary: String
        if month.isEmpty {
            summary = "\(ym) 还没有家庭账目，记一笔共同开销试试。"
        } else {
            summary = "\(ym) 家庭共 \(month.count) 笔，合计 \(Money.symbol(Money.round2(total)))，已结清 \(Money.symbol(Money.round2(settled)))，待结清 \(Money.symbol(Money.round2(active.reduce(0) { $0 + $1.amount })))，人均 \(Money.symbol(per))。\(topText)。"
        }
        return FamilyMonthlyReport(ym: ym, totalAmount: Money.round2(total), settledAmount: Money.round2(settled),
                                   unsettledAmount: Money.round2(active.reduce(0) { $0 + $1.amount }),
                                   settlementCount: month.count, topMemberName: top?.name ?? "-",
                                   topMemberEmoji: top?.emoji ?? "👑", perPerson: per, summary: summary)
    }
}
