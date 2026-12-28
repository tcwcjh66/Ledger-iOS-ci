import SwiftUI

// MARK: - 标签与全局搜索（备注里写 #标签，支持关键词 / 类型 / 金额区间 / 日期范围）

struct LedgerSearchView: View {
    @Environment(LedgerStore.self) private var store
    @State private var query = ""
    @State private var selectedTag: String? = nil
    @State private var typeFilter: TxType? = nil
    @State private var selectedCategoryId: String? = nil
    @State private var selectedAccountId: String? = nil
    @State private var minText = ""
    @State private var maxText = ""
    @State private var useDateRange = false
    @State private var fromDate = Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
    @State private var toDate = Date()
    @State private var saved: [SavedSearchV74] = []
    @State private var saveName = ""
    @State private var searchMessage = ""

    private var filter: SearchFilter {
        var f = SearchFilter(query: query, tag: selectedTag, type: typeFilter)
        f.categoryId = selectedCategoryId
        f.accountId = selectedAccountId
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
                    savedCard
                    tagsCard
                    filterCard
                    resultCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { saved = SavedSearchStoreV74.load() }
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
                Button { parseNaturalQuery() } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "wand.and.stars").font(.system(size: 11, weight: .bold))
                        Text("解析").font(.system(size: 11.5, weight: .bold))
                    }
                    .foregroundStyle(XMColor.purple)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(XMColor.purple.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("智能解析查询")
                .accessibilityIdentifier("search.nlParse")
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .glassCard(radius: 20)
    }

    private var savedCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("⭐️").font(.system(size: 16))
                Text("保存的筛选").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                if !saved.isEmpty { Text("点名称套用 · 点 × 删除").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary) }
            }
            if saved.isEmpty {
                Text("把常用条件存下来：例如「外卖 ≥ 30 元」「本月 收入」，下次一点就能查。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(saved) { item in
                            HStack(spacing: 6) {
                                Button { applySaved(item) } label: {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.name).font(XMFont.rounded(12.5, weight: .bold)).foregroundStyle(XMColor.blue)
                                        Text(SavedSearchStoreV74.summary(item.filter)).font(.system(size: 10, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                                    }
                                }.buttonStyle(.plain)
                                Button { removeSaved(item) } label: {
                                    Image(systemName: "xmark.circle.fill").font(.system(size: 13)).foregroundStyle(XMColor.textTertiary)
                                }.buttonStyle(.plain)
                            }
                            .padding(.horizontal, 10).padding(.vertical, 7)
                            .background(XMColor.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }.padding(.vertical, 2)
                }
            }
            HStack(spacing: 8) {
                HubField(placeholder: "给当前筛选起个名字", text: $saveName)
                V74ChipButton(title: "保存", systemImage: "square.and.arrow.down") { saveCurrentFilter() }
                    .accessibilityIdentifier("search.saveFilter")
            }
            if !searchMessage.isEmpty {
                Text(searchMessage).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    .accessibilityIdentifier("search.message")
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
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
                Menu {
                    Button("全部分类") { selectedCategoryId = nil }
                    ForEach(store.categories) { c in
                        Button("\(c.icon) \(c.name)") { selectedCategoryId = c.id }
                    }
                } label: {
                    filterMenuLabel("分类", store.category(selectedCategoryId)?.name ?? "全部")
                }
                Menu {
                    Button("全部账户") { selectedAccountId = nil }
                    ForEach(store.spendableAccounts) { a in
                        Button("\(a.icon) \(a.name)") { selectedAccountId = a.id }
                    }
                } label: {
                    filterMenuLabel("账户", store.data.account(selectedAccountId)?.name ?? "全部")
                }
            }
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

    private func filterMenuLabel(_ title: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text("\(title)：\(value)").font(.system(size: 12.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(XMColor.textSecondary)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.7), lineWidth: 0.8))
    }

    private func parseNaturalQuery() {
        let f = NaturalSearchParserV74.parse(query, now: Date())
        apply(f)
        saveName = ""
        searchMessage = f.isEmpty ? "没识别到条件，试试「上个月 餐饮 大于100」或「本月 收入 500以上」" : "已解析为：\(SavedSearchStoreV74.summary(f))"
    }

    private func apply(_ f: SearchFilter) {
        query = f.query
        selectedTag = f.tag
        typeFilter = f.type
        selectedCategoryId = f.categoryId
        selectedAccountId = f.accountId
        minText = f.minAmount.map { TxDraft.text(from: $0) } ?? ""
        maxText = f.maxAmount.map { TxDraft.text(from: $0) } ?? ""
        if let from = f.from, let to = f.to {
            useDateRange = true
            fromDate = DateKey.date(from: from)
            toDate = DateKey.date(from: to)
        } else if f.from == nil && f.to == nil {
            useDateRange = false
        }
    }

    private func applySaved(_ item: SavedSearchV74) {
        apply(item.filter)
        searchMessage = "已套用「\(item.name)」：\(SavedSearchStoreV74.summary(item.filter))"
    }

    private func saveCurrentFilter() {
        var list = saved
        let name = saveName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { searchMessage = "先给筛选起个名字再保存"; return }
        guard !filter.isEmpty else { searchMessage = "当前没有筛选条件，先输入关键词或选择条件"; return }
        guard SavedSearchStoreV74.add(name: name, filter: filter, to: &list) != nil else { searchMessage = "保存失败，请重试"; return }
        saved = list
        SavedSearchStoreV74.save(list)
        saveName = ""
        searchMessage = "已保存筛选「\(name)」"
    }

    private func removeSaved(_ item: SavedSearchV74) {
        var list = saved
        SavedSearchStoreV74.remove(id: item.id, from: &list)
        saved = list
        SavedSearchStoreV74.save(list)
        searchMessage = "已删除筛选「\(item.name)」"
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
