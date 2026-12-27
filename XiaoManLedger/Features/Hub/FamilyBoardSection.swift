import SwiftUI

// MARK: - v3.7 家庭 2.0：贡献排行榜 + 家庭月报 + 分享

struct FamilyBoardSection: View {
    @Environment(LedgerStore.self) private var store

    private var board: [FamilyLeaderboardEntry] { store.familyLeaderboard() }
    private var report: FamilyMonthlyReport { store.familyMonthlyReport() }

    var body: some View {
        VStack(spacing: 14) {
            leaderboardCard
            monthlyReportCard
        }
    }

    private var leaderboardCard: some View {
        let rows = board
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🏆").font(.system(size: 18))
                Text("家庭贡献榜").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "按垫付金额", emoji: "✨", index: 1)
            }
            if rows.isEmpty {
                Text("添加家庭成员并记一笔 AA，就会生成贡献排行。").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(rows.prefix(5)) { row in
                    HStack(spacing: 10) {
                        Text(medal(row.rank)).font(.system(size: 20)).frame(width: 30)
                        Text(row.emoji).font(.system(size: 20)).frame(width: 36, height: 36)
                            .background(Color(xmHex: row.colorHex).opacity(0.2), in: Circle())
                        VStack(alignment: .leading, spacing: 1) {
                            Text(row.name).font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                            Text("垫付 \(Money.symbol(row.paidTotal)) · 待分摊 \(Money.symbol(row.shareTotal)) · 已结清 \(row.settledCount) 笔")
                                .font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1).minimumScaleFactor(0.72)
                        }
                        Spacer(minLength: 4)
                        Text(row.role.icon).font(.system(size: 15))
                    }
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(row.rank == 1 ? XMColor.orange.opacity(0.10) : Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var monthlyReportCard: some View {
        let r = report
        let shareText = "【Ledger 家庭月报】\(r.summary)"
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("📰").font(.system(size: 18))
                Text("家庭月报 · \(r.ym)").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                ShareLink(item: shareText) {
                    Text("分享").font(.system(size: 11.5, weight: .heavy)).foregroundStyle(XMColor.blue)
                        .padding(.horizontal, 10).padding(.vertical, 6).background(XMColor.blue.opacity(0.12), in: Capsule())
                }.buttonStyle(.plain)
            }
            Text(r.summary).font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
            HStack(spacing: 8) {
                reportStat("合计", Money.symbol(r.totalAmount), "🧾")
                reportStat("已结清", Money.symbol(r.settledAmount), "✅")
                reportStat("待结清", Money.symbol(r.unsettledAmount), "⏳")
                reportStat("人均", Money.symbol(r.perPerson), "🧮")
            }
            HStack(spacing: 6) {
                Text("👑").font(.system(size: 14))
                Text(r.settlementCount == 0 ? "本月还没有共同账目" : "本月垫付冠军：\(r.topMemberEmoji) \(r.topMemberName)")
                    .font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            Text("原生 iCloud 家庭共享（CKShare）需要付费开发者账号与 iCloud 容器；本 App 保持免费签名优先，更多设备合并可在「云同步与家庭账本」用 6 位共享码完成。")
                .font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func reportStat(_ title: String, _ value: String, _ emoji: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text("\(emoji) \(title)").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
            Text(value).font(XMFont.amount(12.5, weight: .heavy)).foregroundStyle(XMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 7).padding(.vertical, 7).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func medal(_ rank: Int) -> String {
        switch rank {
        case 1: return "🥇"
        case 2: return "🥈"
        case 3: return "🥉"
        default: return "#\(rank)"
        }
    }
}
