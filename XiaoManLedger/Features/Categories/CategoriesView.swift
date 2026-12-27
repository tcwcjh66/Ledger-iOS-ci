import SwiftUI

struct CategoriesView: View {
    @Environment(LedgerStore.self) private var store
    @State private var kind: CategoryKind = .expense
    @State private var showNew = false
    @State private var editing: LedgerCategory?

    private var list: [LedgerCategory] {
        store.categories.filter { $0.type == kind }
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    SubHeader("分类管理") {
                        Button {
                            showNew = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                                .frame(width: 38, height: 38)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .glassCard(radius: 19, interactive: true)
                        .accessibilityLabel("添加分类")
                        .accessibilityIdentifier("categories.add")
                    }

                    GlassSegmented(options: [(CategoryKind.expense, "支出分类"), (CategoryKind.income, "收入分类")], selection: $kind)

                    let ym = DateKey.currentYM()
                    let stats = store.monthStats(ym)
                    GlassCard(radius: 26, padding: 14) {
                        VStack(spacing: 0) {
                            ForEach(Array(list.enumerated()), id: \.element.id) { index, cat in
                                let spent = kind == .expense ? (stats.byCategory[cat.id] ?? 0) : (stats.incomeByCategory[cat.id] ?? 0)
                                let count = store.data.transactions.filter { $0.ym == ym && $0.categoryId == cat.id && $0.type == (kind == .expense ? .expense : .income) }.count
                                Button {
                                    editing = cat
                                } label: {
                                    categoryRow(cat, spent: spent, count: count)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button {
                                        editing = cat
                                    } label: { Label("编辑", systemImage: "pencil") }
                                    Button(role: .destructive) {
                                        if let err = store.deleteCategory(id: cat.id) { store.showToast(err, style: .warning) }
                                    } label: { Label("删除", systemImage: "trash") }
                                }
                                if index < list.count - 1 {
                                    Divider().overlay(XMColor.separator)
                                }
                            }
                        }
                    }

                    Text(kind == .expense ? "删除分类后，原有账单会自动归入「其他」，不会丢失。" : "删除收入分类后，原有账单会自动归入「其他」。")
                        .font(.system(size: 12))
                        .foregroundStyle(XMColor.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 60)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showNew) {
            CategoryEditorSheet(editing: nil, defaultKind: kind)
        }
        .sheet(item: $editing) { cat in
            CategoryEditorSheet(editing: cat, defaultKind: cat.type)
        }
    }

    private func categoryRow(_ cat: LedgerCategory, spent: Double, count: Int) -> some View {
        HStack(spacing: 12) {
            CategoryIconBadge(icon: cat.icon, colorHex: cat.colorHex, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(cat.name)
                    .font(XMFont.rounded(16, weight: .semibold))
                    .foregroundStyle(XMColor.textPrimary)
                Text("本月 \(count) 笔\(cat.budget > 0 && kind == .expense ? " · 预算 \(Money.symbol(cat.budget))" : "")")
                    .font(.system(size: 12.5))
                    .foregroundStyle(XMColor.textSecondary)
            }
            Spacer(minLength: 6)
            Text(Money.symbol(spent))
                .font(XMFont.amount(15.5, weight: .bold))
                .foregroundStyle(spent > 0 ? XMColor.textPrimary : XMColor.textTertiary)
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(XMColor.textTertiary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

// MARK: - 分类编辑

struct CategoryEditorSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let editing: LedgerCategory?
    let defaultKind: CategoryKind

    @State private var name = ""
    @State private var icon = "✨"
    @State private var colorHex = "#0A7CFF"
    @State private var kind: CategoryKind = .expense
    @State private var budgetText = ""
    @State private var showDeleteConfirm = false
    @State private var loaded = false
    @FocusState private var nameFocused: Bool

    private let emojis = ["🍜", "🍔", "🧋", "☕", "🍎", "🍰", "🛒", "🛍️", "👕", "👟", "💄", "🚌", "🚗", "⛽", "🚲",
                          "🏠", "💡", "🛋️", "🧴", "🧹", "💊", "📚", "✏️", "🎮", "🎬", "🎤", "🎧", "📱", "💻", "🎁",
                          "🧧", "✈️", "🏨", "⚽", "🎨", "🐱", "💰", "💼", "📈", "🎀", "✨", "❤️", "🍻", "📦", "🪙", "🏦", "💳", "🎓"]

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(editing == nil ? "添加分类" : "编辑分类")
                            .font(XMFont.rounded(20, weight: .heavy))
                            .foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                    }

                    HStack(spacing: 12) {
                        Text(icon)
                            .font(.system(size: 26))
                            .frame(width: 54, height: 54)
                            .background(Color(xmHex: colorHex).opacity(0.18), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                        TextField("分类名称，如：夜宵", text: $name)
                            .font(XMFont.rounded(17, weight: .semibold))
                            .foregroundStyle(XMColor.textPrimary)
                            .focused($nameFocused)
                            .submitLabel(.done)
                            .onSubmit { nameFocused = false }
                            .accessibilityIdentifier("category.name")
                    }
                    .padding(14)
                    .glassCard(radius: 22)

                    if editing == nil {
                        block("类型") {
                            GlassSegmented(options: [(CategoryKind.expense, "支出分类"), (CategoryKind.income, "收入分类")], selection: $kind)
                        }
                    }

                    block("图标") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 8) {
                            ForEach(emojis, id: \.self) { emoji in
                                Button {
                                    icon = emoji
                                } label: {
                                    Text(emoji)
                                        .font(.system(size: 19))
                                        .frame(width: 36, height: 36)
                                        .background(Color(xmHex: colorHex).opacity(icon == emoji ? 0.24 : 0.07),
                                                    in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                        .overlay {
                                            if icon == emoji {
                                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                    .strokeBorder(Color(xmHex: colorHex), lineWidth: 1.6)
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    block("颜色") {
                        ScrollView(.horizontal) {
                            HStack(spacing: 10) {
                                ForEach(Defaults.palette, id: \.self) { hex in
                                    Button {
                                        colorHex = hex
                                    } label: {
                                        Circle()
                                            .fill(Color(xmHex: hex))
                                            .frame(width: 30, height: 30)
                                            .overlay {
                                                if colorHex == hex {
                                                    Circle().strokeBorder(Color.white, lineWidth: 2.5).padding(3)
                                                }
                                            }
                                            .overlay {
                                                if colorHex == hex {
                                                    Circle().strokeBorder(Color(xmHex: hex), lineWidth: 2)
                                                }
                                            }
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .scrollIndicators(.hidden)
                    }

                    if kind == .expense {
                        block("分类月预算（可选）") {
                            HStack {
                                Text("¥").foregroundStyle(XMColor.textSecondary)
                                TextField("不设就留空", text: $budgetText)
                                    .keyboardType(.decimalPad)
                                    .font(XMFont.amount(18, weight: .semibold))
                                    .foregroundStyle(XMColor.textPrimary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .glassCard(radius: 16)
                        }
                    }

                    GlassPrimaryButton(editing == nil ? "添加分类" : "保存修改", systemImage: "checkmark",
                                       isEnabled: !name.trimmingCharacters(in: .whitespaces).isEmpty,
                                       accessibilityID: "category.save") {
                        save()
                    }

                    if editing != nil {
                        Button {
                            showDeleteConfirm = true
                        } label: {
                            Text("删除这个分类")
                                .font(XMFont.rounded(15, weight: .semibold))
                                .foregroundStyle(XMColor.red)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(FallbackGlassButtonStyle(tint: XMColor.red))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear(perform: loadIfNeeded)
        .confirmationDialog("删除「\(name)」？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除分类", role: .destructive) { deleteCategory() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("已记账的流水不会丢，会自动归入「其他」。")
        }
    }

    private func block<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(XMFont.rounded(13, weight: .semibold))
                .foregroundStyle(XMColor.textSecondary)
            content()
        }
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        if let cat = editing {
            name = cat.name; icon = cat.icon; colorHex = cat.colorHex; kind = cat.type
            budgetText = cat.budget > 0 ? TxDraft.text(from: cat.budget) : ""
        } else {
            kind = defaultKind
            icon = defaultKind == .expense ? "✨" : "💰"
            colorHex = Defaults.palette[0]
        }
    }

    private func save() {
        let error = store.saveCategory(
            id: editing?.id, name: name, icon: icon, colorHex: colorHex, type: kind,
            budget: Double(budgetText) ?? 0
        )
        if let error {
            store.showToast(error, style: .warning)
        } else {
            dismiss()
        }
    }

    private func deleteCategory() {
        guard let id = editing?.id else { return }
        if let error = store.deleteCategory(id: id) {
            store.showToast(error, style: .warning)
        } else {
            dismiss()
        }
    }
}