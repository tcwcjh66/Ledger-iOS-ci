import SwiftUI

struct BillsView: View {
    enum BillFilter: String, CaseIterable, Identifiable {
        case all, expense, income, transfer
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return "全部"
            case .expense: return "支出"
            case .income: return "收入"
            case .transfer: return "转账"
            }
        }
    }

    @Environment(LedgerStore.self) private var store
    @Environment(UIRouter.self) private var router
    @State private var ym: String = DateKey.currentYM()
    @State private var filter: BillFilter = .all
    @State private var search = ""
    @State private var visibleDays = 4
    @AppStorage(PrivacyTools.maskKey) private var privacyMask: Bool = false

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    titleBlock
                    searchField
                    MonthSwitcher(ym: $ym)
                    summaryCard
                    GlassSegmented(options: BillFilter.allCases.map { ($0, $0.title) }, selection: $filter)
                    content
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: ym) { _, _ in visibleDays = 4 }
        .onChange(of: filter) { _, _ in visibleDays = 4 }
        .onChange(of: search) { _, _ in visibleDays = 4 }
        .onAppear { locateSpotlightTx() }
        .onChange(of: router.spotlightTxId) { _, _ in locateSpotlightTx() }
    }

    private func locateSpotlightTx() {
        guard let id = router.spotlightTxId,
              let tx = store.data.transactions.first(where: { $0.id == id }) else { return }
        ym = tx.ym
        filter = .all
        search = tx.note.isEmpty ? (store.category(tx.categoryId)?.name ?? "") : tx.note
        visibleDays = 31
        router.spotlightTxId = nil
        store.showToast("已定位到 Spotlight 搜索的账单", style: .info)
    }

    private var titleBlock: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("账单")
                .font(XMFont.rounded(28, weight: .heavy))
                .foregroundStyle(XMColor.textPrimary)
            Spacer()
            Text("\(monthTxs.count) 笔")
                .font(XMFont.rounded(14, weight: .semibold))
                .foregroundStyle(XMColor.textSecondary)
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(XMColor.textTertiary)
            TextField("搜索备注、分类、账户或金额", text: $search)
                .font(.system(size: 15))
                .foregroundStyle(XMColor.textPrimary)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !search.isEmpty {
                Button {
                    search = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(XMColor.textTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .glassCard(radius: 18)
    }

    private var summaryCard: some View {
        let st = store.monthStats(ym)
        return HStack(spacing: 0) {
            summaryItem("支出", privacyMask ? "¥••••" : Money.symbol(st.expense), XMColor.textPrimary)
            Divider().frame(height: 30).overlay(XMColor.separator)
            summaryItem("收入", privacyMask ? "¥••••" : Money.symbol(st.income), XMColor.green)
            Divider().frame(height: 30).overlay(XMColor.separator)
            summaryItem("结余", privacyMask ? "¥••••" : Money.symbol(st.balance), XMColor.blue)
        }
        .padding(.vertical, 14)
        .glassCard(radius: 24)
    }

    private func summaryItem(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
            Text(value)
                .font(XMFont.amount(16, weight: .bold))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    private var monthTxs: [Tx] {
        store.sortedTransactions.filter { $0.ym == ym }
    }

    private var filteredTxs: [Tx] {
        monthTxs.filter { tx in
            switch filter {
            case .all: break
            case .expense: if tx.type != .expense { return false }
            case .income: if tx.type != .income { return false }
            case .transfer: if tx.type != .transfer { return false }
            }
            let q = search.trimmingCharacters(in: .whitespaces).lowercased()
            if q.isEmpty { return true }
            let cat = store.data.categoryName(tx.categoryId).lowercased()
            let acc = store.data.accountName(tx.accountId).lowercased()
            let to = store.data.accountName(tx.toAccountId).lowercased()
            let amount = String(format: "%.2f", tx.amount)
            return tx.note.lowercased().contains(q) || cat.contains(q) || acc.contains(q) || to.contains(q) || amount.contains(q)
        }
    }

    private var dayGroups: [(day: String, txs: [Tx])] {
        var order: [String] = []
        var map: [String: [Tx]] = [:]
        for t in filteredTxs {
            if map[t.date] == nil { order.append(t.date) }
            map[t.date, default: []].append(t)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    @ViewBuilder
    private var content: some View {
        if dayGroups.isEmpty {
            EmptyStateView(icon: "🔍", title: "没有找到匹配的账单",
                           message: search.isEmpty ? "这个月还没有账单，点下方「记一笔」开始记录" : "换一个关键词，或者切换筛选条件试试",
                           actionTitle: search.isEmpty ? "记一笔" : nil,
                           action: search.isEmpty ? { router.presentAdd() } : nil)
                .padding(.top, 6)
        } else {
            ForEach(Array(dayGroups.prefix(visibleDays).enumerated()), id: \.element.day) { pair in
                let group = pair.element
                VStack(alignment: .leading, spacing: 6) {
                    dayHeader(group.day, txs: group.txs)
                    GlassCard(radius: 24, padding: 14) {
                        VStack(spacing: 0) {
                            ForEach(Array(group.txs.enumerated()), id: \.element.id) { index, tx in
                                Button {
                                    router.presentEdit(tx, accounts: store.accounts)
                                } label: {
                                    TxRow(tx: tx)
                                }
                                .buttonStyle(.plain)
                                .disabled(tx.goalId != nil)
                                .accessibilityIdentifier("bill.tx.\(tx.id)")
                                if index < group.txs.count - 1 {
                                    Divider().overlay(XMColor.separator)
                                }
                            }
                        }
                    }
                }
            }
            if dayGroups.count > visibleDays {
                Button {
                    visibleDays += 4
                    Haptics.soft()
                } label: {
                    Text("加载更早的账单（还有 \(dayGroups.count - visibleDays) 天）")
                        .font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.blue)
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(Color.white.opacity(0.6), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("加载更早的账单")
            }
        }
    }

    private func dayHeader(_ day: String, txs: [Tx]) -> some View {
        let today = DateKey.todayKey()
        let prefix = day == today ? "今天 · " : (day == DateKey.key(from: DateKey.addDays(-1, to: Date())) ? "昨天 · " : "")
        let expense = txs.filter { $0.type == .expense }.reduce(0.0) { $0 + $1.amount }
        let income = txs.filter { $0.type == .income }.reduce(0.0) { $0 + $1.amount }
        return HStack {
            Text("\(prefix)\(DateKey.dayLabel(day)) \(DateKey.weekdayShort(day))")
                .font(XMFont.rounded(14, weight: .bold))
                .foregroundStyle(XMColor.textPrimary)
            Spacer()
            if expense > 0 {
                Text("支出 \(privacyMask ? "¥••••" : Money.symbol(expense))")
                    .font(XMFont.rounded(12.5, weight: .semibold))
                    .foregroundStyle(XMColor.textSecondary)
            }
            if income > 0 {
                Text("收入 \(privacyMask ? "¥••••" : Money.symbol(income))")
                    .font(XMFont.rounded(12.5, weight: .semibold))
                    .foregroundStyle(XMColor.green)
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 6)
    }
}