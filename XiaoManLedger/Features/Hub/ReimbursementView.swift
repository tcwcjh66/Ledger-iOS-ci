import SwiftUI

// MARK: - v3.3 报销 / 退款管理：垫付待报销、退款在途、已到账一目了然

struct ReimbursementView: View {
    @Environment(LedgerStore.self) private var store
    @State private var filter: ReimburseStatus? = nil

    private var marked: [(tx: Tx, status: ReimburseStatus)] {
        store.sortedTransactions.compactMap { tx in
            guard let st = store.reimburseStatus(txId: tx.id) else { return nil }
            return (tx, st)
        }
    }

    private var shown: [(tx: Tx, status: ReimburseStatus)] {
        guard let filter else { return marked }
        return marked.filter { $0.status == filter }
    }

    private var pendingTotal: Double { ReimburseEngine.total(store.reimbursements, statuses: [.pending], txs: store.data.transactions) }
    private var refundingTotal: Double { ReimburseEngine.total(store.reimbursements, statuses: [.refunding], txs: store.data.transactions) }
    private var settledTotal: Double { ReimburseEngine.total(store.reimbursements, statuses: [.done, .refunded], txs: store.data.transactions) }

    private var recent: [Tx] {
        Array(store.sortedTransactions.filter { $0.type == .expense }.prefix(30))
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("报销与退款")
                    summaryCard
                    filterRow
                    if !marked.isEmpty { markedList }
                    recentCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🧾", size: 46, gradientIndex: 2)
                VStack(alignment: .leading, spacing: 1) {
                    Text("垫付待报销").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                    RollingNumberText(value: pendingTotal, prefix: "¥", font: XMFont.amount(30, weight: .heavy), color: .white)
                    Text("退款在途 \(Money.symbol(refundingTotal)) · 已报销/已退 \(Money.symbol(settledTotal))")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.92))
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                pill("待报销", "\(ReimburseEngine.count(store.reimbursements, status: .pending)) 笔", "⏳")
                pill("退款中", "\(ReimburseEngine.count(store.reimbursements, status: .refunding)) 笔", "📮")
                pill("已完成", "\(ReimburseEngine.count(store.reimbursements, status: .done) + ReimburseEngine.count(store.reimbursements, status: .refunded)) 笔", "✅")
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    private func pill(_ title: String, _ value: String, _ emoji: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(emoji) \(title)").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.88))
            Text(value).font(XMFont.rounded(13, weight: .bold)).foregroundStyle(.white)
        }
        .padding(.horizontal, 8).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(nil, label: "全部 \(marked.count)", emoji: "📋")
                ForEach(ReimburseStatus.allCases) { st in
                    filterChip(st, label: "\(st.title) \(ReimburseEngine.count(store.reimbursements, status: st))", emoji: st.emoji)
                }
            }
            .padding(.vertical, 1)
        }
    }

    private func filterChip(_ st: ReimburseStatus?, label: String, emoji: String) -> some View {
        let on = filter == st
        return Button {
            filter = st; Haptics.tap()
        } label: {
            Text("\(emoji) \(label)").font(.system(size: 12.5, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                .padding(.horizontal, 11).padding(.vertical, 8)
                .background(on ? AnyShapeStyle(XMColor.funGradients[1].opacity(0.65)) : AnyShapeStyle(Color.white.opacity(0.6)), in: Capsule())
                .overlay(Capsule().strokeBorder(on ? XMColor.blue.opacity(0.4) : Color.white.opacity(0.8), lineWidth: 1))
        }.buttonStyle(.plain)
    }

    private var markedList: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: filter == nil ? "标记过的账单" : (filter?.title ?? ""), trailingText: "\(shown.count) 笔")
            if shown.isEmpty {
                EmptyStateView(icon: "🗂️", title: "这个分类下没有账单", message: "在下方「最近账单」里给一笔支出标记报销或退款状态。")
            } else {
                ForEach(shown, id: \.tx.id) { item in
                    HStack(spacing: 12) {
                        Text(store.category(item.tx.categoryId)?.icon ?? "🧾").font(.system(size: 20))
                            .frame(width: 42, height: 42)
                            .background(Color(xmHex: item.status.colorHex).opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.tx.note.isEmpty ? (store.category(item.tx.categoryId)?.name ?? "未命名支出") : item.tx.note)
                                .font(XMFont.rounded(15, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                            Text("\(item.tx.date) · \(store.data.accountName(item.tx.accountId))")
                                .font(.system(size: 11.5)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("−" + Money.symbol(item.tx.amount)).font(XMFont.amount(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Menu {
                                ForEach(ReimburseStatus.allCases) { s in
                                    Button("\(s.emoji) 标为\(s.title)") { set(item.tx, s) }
                                }
                                Divider()
                                Button("移除标记", role: .destructive) { set(item.tx, nil) }
                            } label: {
                                Text("\(item.status.emoji) \(item.status.title)").font(.system(size: 11, weight: .heavy)).foregroundStyle(Color(xmHex: item.status.colorHex))
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(Color(xmHex: item.status.colorHex).opacity(0.14), in: Capsule())
                            }
                        }
                    }
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
                }
            }
        }
    }

    private var recentCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "最近支出 · 快速标记", trailingText: "点右侧按钮")
            if recent.isEmpty {
                EmptyStateView(icon: "🧾", title: "还没有支出", message: "记一笔支出后，可以在这里标记「待报销」或「退款中」。")
            } else {
                VStack(spacing: 0) {
                    ForEach(recent) { tx in
                        HStack(spacing: 10) {
                            Text(store.category(tx.categoryId)?.icon ?? "✨").font(.system(size: 18))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(tx.note.isEmpty ? (store.category(tx.categoryId)?.name ?? "支出") : tx.note)
                                    .font(XMFont.rounded(14.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                                Text("\(tx.date) · −\(Money.symbol(tx.amount))").font(.system(size: 11.5)).foregroundStyle(XMColor.textSecondary)
                            }
                            Spacer(minLength: 0)
                            Menu {
                                ForEach(ReimburseStatus.allCases) { s in
                                    Button("\(s.emoji) \(s.title)") { set(tx, s) }
                                }
                                if store.reimburseStatus(txId: tx.id) != nil {
                                    Divider()
                                    Button("移除标记", role: .destructive) { set(tx, nil) }
                                }
                            } label: {
                                Text(store.reimburseStatus(txId: tx.id).map { "\($0.emoji) \($0.shortTitle)" } ?? "标记")
                                    .font(.system(size: 11.5, weight: .heavy)).foregroundStyle(XMColor.blue)
                                    .padding(.horizontal, 9).padding(.vertical, 6)
                                    .background(XMColor.blue.opacity(0.12), in: Capsule())
                            }
                        }
                        .padding(.vertical, 8)
                        if tx.id != recent.last?.id { Divider().overlay(XMColor.separator) }
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 4).glassCard(radius: 24)
            }
        }
    }

    private func set(_ tx: Tx, _ status: ReimburseStatus?) {
        store.setReimburse(txId: tx.id, status: status)
        if status != nil { Haptics.success() } else { Haptics.soft() }
        store.showToast(status == nil ? "已移除标记" : "已标为「\(status?.title ?? "")」", style: .success)
    }
}
