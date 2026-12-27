import SwiftUI

// MARK: - 标签与全局搜索（备注里写 #标签，支持关键词 / 类型 / 金额区间 / 日期范围）

struct LedgerSearchView: View {
    @Environment(LedgerStore.self) private var store
    @State private var query = ""
    @State private var selectedTag: String? = nil
    @State private var typeFilter: TxType? = nil
    @State private var minText = ""
    @State private var maxText = ""
    @State private var useDateRange = false
    @State private var fromDate = Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
    @State private var toDate = Date()

    private var filter: SearchFilter {
        var f = SearchFilter(query: query, tag: selectedTag, type: typeFilter)
        if let mn = Double(minText), mn > 0 { f.minAmount = mn }
        if let mx = Double(maxText), mx > 0 { f.maxAmount = mx }
        if useDateRange {
            f.from = DateKey.key(from: fromDate)
            f.to = DateKey.key(from: toDate)
        }
        return f
    }

    private var results: [Tx] { store.searchTransactions(filter) }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("标签与搜索")
                    searchBox
                    tagsCard
                    filterCard
                    resultCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var searchBox: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .bold)).foregroundStyle(XMColor.blue)
            TextField("搜备注、分类、账户、金额、日期…", text: $query)
                .font(.system(size: 15.5, weight: .medium)).foregroundStyle(XMColor.textPrimary)
                .autocorrectionDisabled()
                .accessibilityIdentifier("search.field")
            if !query.isEmpty {
                Button { query = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(XMColor.textTertiary)
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .glassCard(radius: 20)
    }

    private var tagsCard: some View {
        let tags = store.allTags
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🏷️").font(.system(size: 18))
                Text("标签").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("在备注里写 #聚餐 #报销 就会自动归类").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
            if tags.isEmpty {
                Text("还没有标签。下次记一笔时在备注里加上 #旅行 或 #AA 试试～")
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        tagChip("全部", count: store.data.transactions.count, selected: selectedTag == nil) { selectedTag = nil }
                        ForEach(Array(tags.prefix(30).enumerated()), id: \.offset) { pair in
                            let idx = pair.offset
                            let t = pair.element
                            tagChip("#\(t.tag)", count: t.count, selected: selectedTag == t.tag, index: idx + 1) {
                                selectedTag = selectedTag == t.tag ? nil : t.tag
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func tagChip(_ title: String, count: Int, selected: Bool, index: Int = 0, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title).font(XMFont.rounded(13, weight: .bold))
                Text("\(count)").font(.system(size: 11, weight: .semibold)).opacity(0.75)
            }
            .foregroundStyle(selected ? .white : XMColor.textPrimary.opacity(0.85))
            .padding(.horizontal, 11).padding(.vertical, 7)
            .background(selected ? AnyShapeStyle(XMColor.heroGradient) : AnyShapeStyle(XMColor.funGradients[index % XMColor.funGradients.count].opacity(0.55)), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.7), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }

    private var filterCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🎛️").font(.system(size: 18))
                Text("筛选").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            GlassSegmented(options: [(nil as TxType?, "全部"), (.expense, "支出"), (.income, "收入"), (.transfer, "转账")],
                           selection: $typeFilter)
            HStack(spacing: 10) {
                HubField(placeholder: "最低金额", text: $minText, keyboard: .decimalPad)
                HubField(placeholder: "最高金额", text: $maxText, keyboard: .decimalPad)
            }
            Toggle(isOn: $useDateRange) {
                Text("限定日期范围").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
            }.tint(XMColor.blue)
            if useDateRange {
                HStack(spacing: 10) {
                    DatePicker("从", selection: $fromDate, displayedComponents: .date).labelsHidden()
                    Text("至").font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    DatePicker("到", selection: $toDate, displayedComponents: .date).labelsHidden()
                    Spacer()
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var resultCard: some View {
        let list = results
        let sum = Money.round2(list.reduce(0) { $0 + ($1.type == .expense ? $1.amount : ($1.type == .income ? -$1.amount : 0)) })
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("搜索结果").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                if !filter.isEmpty {
                    FunPill(text: "\(list.count) 笔 · 净支出 \(Money.symbol(sum))", emoji: "🔎", index: 1)
                        .accessibilityIdentifier("search.summary")
                }
            }
            if !filter.isEmpty && list.isEmpty {
                EmptyStateView(icon: "🫧", title: "没找到匹配的账单", message: "换个关键词或清空筛选条件试试。")
            } else if filter.isEmpty {
                Text("输入关键词或点一个标签开始搜索，全部 \(store.data.transactions.count) 笔流水都在这里。")
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary).padding(.vertical, 8)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(list.prefix(100))) { tx in
                        TxRow(tx: tx, showsDate: true)
                        if tx.id != list.prefix(100).last?.id { Divider().overlay(XMColor.separator) }
                    }
                    if list.count > 100 {
                        Text("只显示前 100 笔，共 \(list.count) 笔，再加点条件缩小范围吧")
                            .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textTertiary).padding(.top, 8)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 4)
                .glassCard(radius: 24)
            }
        }
    }
}
