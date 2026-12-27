import SwiftUI

// MARK: - 账单回收站 + 数据时间机器

struct RecycleBinView: View {
    @Environment(LedgerStore.self) private var store
    @State private var backups: [URL] = []
    @State private var pendingRestore: DeletedTx?
    @State private var pendingBackup: URL?

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("回收站 & 时间机器")
                    heroCard
                    recycleCard
                    backupCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { backups = store.autoBackups() }
    }

    private var heroCard: some View {
        HStack(spacing: 12) {
            MascotOrb(emoji: "🧹", size: 48, gradientIndex: 2)
            VStack(alignment: .leading, spacing: 2) {
                Text("删错了也能救回来").font(XMFont.rounded(18, weight: .heavy)).foregroundStyle(.white)
                Text("账单删除后保留 30 天；每天还会自动留一份本机快照")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.92))
            }
            Spacer(minLength: 0)
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.18), radius: 14, y: 6)
    }

    private var recycleCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeader(title: "已删除账单", trailingText: "\(store.recycled.count) 笔")
                if !store.recycled.isEmpty {
                    CandyButton(title: "清空", emoji: "🗑️", index: 3) {
                        store.emptyRecycleBin()
                    }
                }
            }
            if store.recycled.isEmpty {
                EmptyStateView(icon: "♻️", title: "回收站是空的", message: "在账单页删除的流水会先来到这里，30 天内随时可以恢复。")
            } else {
                VStack(spacing: 0) {
                    ForEach(store.recycled) { item in
                        HStack(spacing: 11) {
                            Text(store.category(item.tx.categoryId)?.icon ?? "🧾")
                                .font(.system(size: 20))
                                .frame(width: 40, height: 40)
                                .background(XMColor.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(rowTitle(item.tx))
                                    .font(XMFont.rounded(14.5, weight: .bold))
                                    .foregroundStyle(XMColor.textPrimary)
                                    .lineLimit(1)
                                Text("\(item.tx.date) · 删除于 \(shortDate(item.deletedAt))")
                                    .font(.system(size: 11.5)).foregroundStyle(XMColor.textSecondary)
                            }
                            Spacer(minLength: 4)
                            VStack(alignment: .trailing, spacing: 4) {
                                Text(amountText(item.tx))
                                    .font(XMFont.amount(14.5, weight: .bold))
                                    .foregroundStyle(item.tx.type == .income ? XMColor.green : XMColor.textPrimary)
                                HStack(spacing: 6) {
                                    Button("恢复") { pendingRestore = item }
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundStyle(XMColor.blue)
                                        .padding(.horizontal, 8).padding(.vertical, 4)
                                        .background(XMColor.blue.opacity(0.12), in: Capsule())
                                        .buttonStyle(.plain)
                                    Button {
                                        store.permanentlyDeleteRecycled(id: item.tx.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(XMColor.red)
                                            .padding(5)
                                            .background(XMColor.red.opacity(0.10), in: Circle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(.vertical, 9)
                        if item.id != store.recycled.last?.id { Divider().overlay(XMColor.separator) }
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 4)
                .glassCard(radius: 24)
            }
        }
        .alert("恢复这笔账单？", isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } })) {
            Button("恢复") {
                if let item = pendingRestore {
                    if let err = store.restoreRecycled(id: item.tx.id) { store.showToast(err, style: .warning) }
                }
                pendingRestore = nil
            }
            Button("取消", role: .cancel) { pendingRestore = nil }
        } message: {
            Text("恢复后会重新计入余额、预算与统计。")
        }
    }

    private var backupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "数据时间机器", trailingText: "最近 7 天")
            Text("每次改动会自动覆盖当天快照；选一份快照即可整体回滚到当时的账本。")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            if backups.isEmpty {
                EmptyStateView(icon: "🕰️", title: "还没有时间快照", message: "记一笔或点「立即备份」后就会生成第一份时间快照。")
            } else {
                VStack(spacing: 0) {
                    ForEach(backups, id: \.self) { url in
                        HStack(spacing: 12) {
                            Text("🕰️").font(.system(size: 18))
                                .frame(width: 38, height: 38)
                                .background(XMColor.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(backupTitle(url)).font(XMFont.rounded(15, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                                Text(url.lastPathComponent).font(.system(size: 11.5)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                            }
                            Spacer()
                            CandyButton(title: "回滚", emoji: "↩️", index: 2) { pendingBackup = url }
                        }
                        .padding(.vertical, 9)
                        if url != backups.last { Divider().overlay(XMColor.separator) }
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 4)
                .glassCard(radius: 24)
            }
        }
        .alert("回滚到这份时间快照？", isPresented: Binding(get: { pendingBackup != nil }, set: { if !$0 { pendingBackup = nil } })) {
            Button("回滚", role: .destructive) {
                if let url = pendingBackup {
                    if let err = store.restoreAutoBackup(url) { store.showToast(err, style: .warning) }
                    else {
                        store.showToast("已回滚到 \(url.lastPathComponent)", style: .success)
                        backups = store.autoBackups()
                    }
                }
                pendingBackup = nil
            }
            Button("取消", role: .cancel) { pendingBackup = nil }
        } message: {
            Text("当前账本会被这份快照整体替换；如果只是删错一笔，建议优先用上面的回收站恢复。")
        }
    }

    private func rowTitle(_ tx: Tx) -> String {
        if !tx.note.isEmpty { return tx.note }
        if tx.type == .transfer { return "转账" }
        return store.category(tx.categoryId)?.name ?? "未分类"
    }

    private func amountText(_ tx: Tx) -> String {
        switch tx.type {
        case .income: return "+" + Money.symbol(tx.amount)
        case .expense: return "−" + Money.symbol(tx.amount)
        case .transfer: return "⇄ " + Money.symbol(tx.amount)
        }
    }

    private func shortDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "MM-dd HH:mm"
        return f.string(from: date)
    }

    private func backupTitle(_ url: URL) -> String {
        let name = url.lastPathComponent.replacingOccurrences(of: AutoBackup.filePrefix, with: "").replacingOccurrences(of: ".json", with: "")
        let today = DateKey.todayKey()
        if name == today { return "今天 · \(name)" }
        let yesterday = DateKey.key(from: DateKey.addDays(-1, to: Date()))
        if name == yesterday { return "昨天 · \(name)" }
        return name
    }
}