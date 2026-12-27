import SwiftUI

struct AccountDetailView: View {
    @Environment(LedgerStore.self) private var store
    @Environment(UIRouter.self) private var router
    @Environment(\.dismiss) private var dismiss
    let accountId: String

    @State private var showEdit = false
    @State private var showTransfer = false
    @State private var showDeleteConfirm = false

    private var account: LedgerAccount? { store.account(accountId) }

    var body: some View {
        ZStack {
            AuroraBackground()
            if let acc = account {
                content(acc)
            } else {
                VStack {
                    SubHeader("账户详情")
                    EmptyStateView(icon: "👻", title: "账户不存在", message: "它可能已经被删除了")
                    Spacer()
                }
                .padding(.horizontal, 20)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showEdit) {
            if let acc = account { AccountEditorSheet(editing: acc) }
        }
        .sheet(isPresented: $showTransfer) {
            TransferSheet(prefillFromId: accountId)
        }
        .confirmationDialog("删除这个账户？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除账户", role: .destructive) { deleteAccount() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只有没有任何关联流水的账户才能删除，删除后不可恢复。")
        }
    }

    private func content(_ acc: LedgerAccount) -> some View {
        let bal = store.balance(acc)
        let ym = DateKey.currentYM()
        let monthTxs = store.data.transactions.filter { $0.ym == ym && ($0.accountId == acc.id || $0.toAccountId == acc.id) }
        let monthOut = monthTxs.filter { $0.type == .expense && $0.accountId == acc.id }.reduce(0.0) { $0 + $1.amount }
            + monthTxs.filter { $0.type == .transfer && $0.accountId == acc.id }.reduce(0.0) { $0 + $1.amount }
        let monthIn = monthTxs.filter { $0.type == .income && $0.accountId == acc.id }.reduce(0.0) { $0 + $1.amount }
            + monthTxs.filter { $0.type == .transfer && $0.toAccountId == acc.id }.reduce(0.0) { $0 + $1.amount }
        let related = store.sortedTransactions.filter { $0.accountId == acc.id || $0.toAccountId == acc.id }
        let accent = Color(xmHex: acc.colorHex)

        return ScrollView {
            VStack(spacing: 14) {
                SubHeader(acc.name) {
                    if acc.id != Vault.id {
                        Button { showEdit = true } label: {
                            Image(systemName: "pencil")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                                .frame(width: 38, height: 38)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .glassCard(radius: 19, interactive: true)
                        .accessibilityLabel("编辑账户")
                    }
                }

                // Hero
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 8) {
                        Text(acc.icon).font(.system(size: 22))
                        Text("\(acc.name) · \(acc.id == Vault.id ? "目标专户" : acc.type.title)")
                            .font(XMFont.rounded(14, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.92))
                        Spacer()
                    }
                    Text(Money.symbol(bal))
                        .font(XMFont.amount(40, weight: .heavy))
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.55)
                        .lineLimit(1)
                        .padding(.top, 10)
                    if acc.isCredit && acc.creditLimit > 0 {
                        Text("可用额度 \(Money.symbol(acc.creditLimit + min(0, bal)))")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.86))
                            .padding(.top, 4)
                    }
                    HStack(spacing: 0) {
                        heroMetric("本月流出", Money.symbol(monthOut))
                        Divider().frame(height: 30).overlay(Color.white.opacity(0.3))
                        heroMetric("本月流入", Money.symbol(monthIn))
                        Divider().frame(height: 30).overlay(Color.white.opacity(0.3))
                        heroMetric("累计笔数", "\(related.count) 笔")
                    }
                    .padding(.top, 16)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .heroBlue(radius: 30,
                          gradient: LinearGradient(colors: [accent.opacity(0.92), accent, Color(hex: 0x3E8FEF)],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                          glow: accent)

                // 操作
                HStack(spacing: 10) {
                    if acc.id != Vault.id {
                        GlassSecondaryButton("转账", systemImage: "arrow.left.arrow.right") { showTransfer = true }
                        GlassSecondaryButton("编辑", systemImage: "pencil") { showEdit = true }
                    }
                    Button {
                        showDeleteConfirm = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "trash").font(.system(size: 13, weight: .semibold))
                            Text("删除").font(XMFont.rounded(15, weight: .semibold))
                        }
                        .foregroundStyle(XMColor.red)
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(FallbackGlassButtonStyle(tint: XMColor.red))
                }

                // 流水
                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(title: "流水明细", trailingText: related.isEmpty ? nil : "最近 \(min(related.count, 30)) 笔")
                    if related.isEmpty {
                        EmptyStateView(icon: "🧾", title: "还没有相关流水", message: "用这个账户记一笔，或转一笔账试试")
                    } else {
                        GlassCard(radius: 26, padding: 14) {
                            VStack(spacing: 0) {
                                let list = Array(related.prefix(30))
                                ForEach(Array(list.enumerated()), id: \.element.id) { index, tx in
                                    Button {
                                        router.presentEdit(tx, accounts: store.accounts)
                                    } label: {
                                        TxRow(tx: tx)
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(tx.goalId != nil)
                                    if index < list.count - 1 {
                                        Divider().overlay(XMColor.separator)
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .padding(.bottom, 60)
        }
        .scrollIndicators(.hidden)
    }

    private func heroMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.78))
            Text(value)
                .font(XMFont.amount(15, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
    }

    private func deleteAccount() {
        if let error = store.deleteAccount(id: accountId) {
            store.showToast(error, style: .warning)
        } else {
            dismiss()
        }
    }
}