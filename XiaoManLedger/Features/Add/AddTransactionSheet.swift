import SwiftUI

/// 记一笔 / 编辑账单（支出 · 收入 · 转账），带自定义键盘、分类宫格、账户胶囊与日期快捷选项
struct AddTransactionSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(FunStore.self) private var fun
    @Environment(\.dismiss) private var dismiss
    let editingDraft: TxDraft?

    @State private var draft: TxDraft
    @State private var showDeleteConfirm = false
    @State private var sticker: String = ""
    @State private var mood: String = ""
    @State private var reimburse: ReimburseStatus? = nil
    @State private var continuous = false
    @State private var smartHint = ""
    @State private var lastSuggestedCategory: String? = nil
    @State private var savedFlash = ""
    @FocusState private var noteFocused: Bool

    private let keypadRows: [[String]] = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], [".", "0", "⌫"]]
    private let operatorKeys: [String] = ["+", "-", "×", "÷"]

    init(editingDraft: TxDraft?) {
        self.editingDraft = editingDraft
        _draft = State(initialValue: editingDraft ?? TxDraft.new(date: Date()))
    }

    private var isEditing: Bool { draft.id != nil }

    private var typeOptions: [(TxType, String)] {
        [(.expense, "支出"), (.income, "收入"), (.transfer, "转账")]
    }

    private var categories: [LedgerCategory] {
        store.categories.filter { $0.type == (draft.type == .income ? .income : .expense) }
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            VStack(spacing: 10) {
                header
                GlassSegmented(options: typeOptions, selection: Binding(
                    get: { draft.type },
                    set: { setType($0) }
                ))
                .padding(.horizontal, 20)

                amountDisplay
                    .padding(.horizontal, 22)

                ScrollView {
                    VStack(spacing: 14) {
                        if draft.type != .transfer { categoryGrid }
                        noteField
                        if draft.type == .expense { reimbursePicker }
                        if draft.type != .transfer { decorationPicker }
                        dateRow
                        if draft.type == .transfer { transferAccountPickers } else { accountPicker }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                }
                .scrollIndicators(.hidden)

                keypad
                    .padding(.horizontal, 20)
                actionButtons
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }
            .padding(.top, 10)
        }
        .onAppear(perform: prepareDraft)
        .confirmationDialog("删除这笔账单？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) { deleteDraft() }
            Button("取消", role: .cancel) {}
        }
    }

    // MARK: 顶部

    private var header: some View {
        HStack {
            GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
            Spacer()
            Text(isEditing ? "编辑账单" : (draft.type == .transfer ? "转账" : "记一笔"))
                .font(XMFont.rounded(17, weight: .bold))
                .foregroundStyle(XMColor.textPrimary)
            Spacer()
            // 与左侧按钮等宽，保证标题居中
            Color.clear.frame(width: 36, height: 36)
        }
        .padding(.horizontal, 20)
    }

    private var amountDisplay: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("¥")
                    .font(XMFont.rounded(24, weight: .bold))
                    .foregroundStyle(draft.type == .income ? XMColor.green : XMColor.blue)
                Text(draft.amountText.isEmpty ? "0" : draft.amountText)
                    .font(XMFont.amount(46, weight: .heavy))
                    .foregroundStyle(draft.amountText.isEmpty ? XMColor.textTertiary : XMColor.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                    .animation(.snappy(duration: 0.15), value: draft.amountText)
                    .accessibilityIdentifier("add.amount")
                Spacer()
                if !isEditing && draft.type != .transfer && isQuickAccount {
                    Text("· 默认用上一个账户")
                        .font(.system(size: 11))
                        .foregroundStyle(XMColor.textTertiary)
                        .lineLimit(1)
                }
            }
            if draft.expression.hasOperator {
                HStack(spacing: 6) {
                    Image(systemName: "equal.circle.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.blue)
                    if let err = draft.expression.error {
                        Text(err == "incomplete" && draft.expression.isComplete == false ? "算式还没写完，继续输入数字" : "算式无法计算，请检查")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.orange)
                    } else {
                        Text("= ¥\(draft.expression.formatted)")
                            .font(XMFont.amount(15, weight: .bold)).foregroundStyle(XMColor.blue)
                        if !draft.expression.isComplete {
                            Text("继续输入…").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                        }
                    }
                }
                .accessibilityIdentifier("add.expressionResult")
            }
            if !smartHint.isEmpty {
                HStack(spacing: 5) {
                    Text("✨").font(.system(size: 11))
                    Text(smartHint).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.purple)
                }
                .accessibilityIdentifier("add.smartHint")
            }
            if !savedFlash.isEmpty {
                Text(savedFlash).font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.green)
                    .accessibilityIdentifier("add.savedFlash")
            }
        }
        .padding(.vertical, 2)
    }

    private var isQuickAccount: Bool { draft.accountId == store.settings.lastAccountId }

    // MARK: 分类

    private var categoryGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 12) {
            ForEach(categories) { cat in
                let selected = draft.categoryId == cat.id
                Button {
                    draft.categoryId = cat.id
                } label: {
                    VStack(spacing: 5) {
                        CategoryIconBadge(icon: cat.icon, colorHex: cat.colorHex, size: 46)
                            .overlay {
                                if selected {
                                    RoundedRectangle(cornerRadius: 46 * 0.32, style: .continuous)
                                        .strokeBorder(XMColor.blue, lineWidth: 2)
                                }
                            }
                            .scaleEffect(selected ? 1.06 : 1)
                        Text(cat.name)
                            .font(XMFont.rounded(12, weight: selected ? .bold : .medium))
                            .foregroundStyle(selected ? XMColor.blue : XMColor.textSecondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("add.category.\(cat.id)")
                .animation(.snappy(duration: 0.2), value: selected)
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: 备注 & 日期

    private var noteField: some View {
        HStack(spacing: 8) {
            Image(systemName: "square.and.pencil")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(XMColor.textTertiary)
            TextField("备注（可选）", text: $draft.note)
                .font(.system(size: 15))
                .foregroundStyle(XMColor.textPrimary)
                .focused($noteFocused)
                .submitLabel(.done)
                .onSubmit { noteFocused = false }
                .onChange(of: draft.note) { _, _ in applySmartSuggestionIfNeeded() }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .glassCard(radius: 16)
    }

    // MARK: 报销 / 退款

    private var reimbursePicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("🧾").font(.system(size: 13))
                Text("报销 / 退款").font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                if let reimburse, reimburse.isSettled {
                    Text("已处理").font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.green)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    chipButton(title: "不标记", emoji: "➖", on: reimburse == nil, index: 0) { reimburse = nil }
                    ForEach(Array(ReimburseStatus.allCases.enumerated()), id: \.offset) { pair in
                        let st = pair.element
                        chipButton(title: st.title, emoji: st.emoji, on: reimburse == st, index: pair.offset + 1) { reimburse = st }
                    }
                }
                .padding(.vertical, 1)
            }
        }
        .padding(11)
        .glassCard(radius: 18)
    }

    private func chipButton(title: String, emoji: String, on: Bool, index: Int, action: @escaping () -> Void) -> some View {
        Button {
            action()
            Haptics.tap()
        } label: {
            Text("\(emoji) \(title)").font(.system(size: 12, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(on ? AnyShapeStyle(XMColor.funGradients[index % XMColor.funGradients.count].opacity(0.65)) : AnyShapeStyle(Color.white.opacity(0.55)), in: Capsule())
                .overlay(Capsule().strokeBorder(on ? XMColor.blue.opacity(0.4) : Color.white.opacity(0.8), lineWidth: 1))
        }.buttonStyle(.plain)
    }

    // MARK: 贴纸 & 心情

    private var decorationPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("🎨").font(.system(size: 13))
                Text("贴纸 & 心情").font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                if !sticker.isEmpty || !mood.isEmpty {
                    Button("清除") { sticker = ""; mood = ""; Haptics.tap() }
                        .font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.blue).buttonStyle(.plain)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(DecorationCatalog.stickers.enumerated()), id: \.offset) { pair in
                        let em = pair.element
                        Button {
                            sticker = sticker == em ? "" : em
                            Haptics.tap()
                        } label: {
                            Text(em).font(.system(size: 19))
                                .frame(width: 36, height: 36)
                                .background(sticker == em ? AnyShapeStyle(XMColor.funGradients[pair.offset % XMColor.funGradients.count].opacity(0.75)) : AnyShapeStyle(Color.white.opacity(0.55)), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(sticker == em ? XMColor.blue.opacity(0.4) : Color.white.opacity(0.8), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 1)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(DecorationCatalog.moods.enumerated()), id: \.offset) { pair in
                        let m = pair.element
                        let on = mood == m.emoji
                        Button {
                            mood = on ? "" : m.emoji
                            Haptics.tap()
                        } label: {
                            HStack(spacing: 3) {
                                Text(m.emoji).font(.system(size: 16))
                                Text(m.name).font(.system(size: 11.5, weight: .bold)).foregroundStyle(on ? XMColor.textPrimary : XMColor.textSecondary)
                            }
                            .padding(.horizontal, 9).padding(.vertical, 7)
                            .background(on ? AnyShapeStyle(XMColor.funGradients[(pair.offset + 3) % XMColor.funGradients.count].opacity(0.65)) : AnyShapeStyle(Color.white.opacity(0.55)), in: Capsule())
                            .overlay(Capsule().strokeBorder(on ? XMColor.blue.opacity(0.35) : Color.white.opacity(0.8), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 1)
            }
        }
        .padding(11)
        .glassCard(radius: 18)
    }

    private var dateRow: some View {
        HStack(spacing: 8) {
            quickDateChip("今天", offset: 0)
            quickDateChip("昨天", offset: -1)
            quickDateChip("前天", offset: -2)
            Spacer(minLength: 4)
            DatePicker("", selection: $draft.date, in: DateKey.date(from: "2020-01-01")...Date(), displayedComponents: .date)
                .labelsHidden()
                .datePickerStyle(.compact)
                .environment(\.locale, Locale(identifier: "zh_CN"))
        }
    }

    private func quickDateChip(_ title: String, offset: Int) -> some View {
        let target = DateKey.addDays(offset, to: Date())
        let selected = DateKey.key(from: draft.date) == DateKey.key(from: target)
        return Button {
            draft.date = target
        } label: {
            let text = Text(title)
                .font(XMFont.rounded(13, weight: .semibold))
                .foregroundStyle(selected ? Color.white : XMColor.textSecondary)
                .padding(.horizontal, 13)
                .padding(.vertical, 7)
            if selected {
                text.background(Capsule().fill(XMColor.blue))
                    .overlay { Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.8) }
                    .shadow(color: XMColor.blue.opacity(0.3), radius: 8, x: 0, y: 4)
            } else {
                text.glassCard(radius: 16)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: 账户

    private var accountPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(draft.type == .income ? "收款账户" : "付款账户")
                .font(XMFont.rounded(13, weight: .semibold))
                .foregroundStyle(XMColor.textSecondary)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(store.spendableAccounts) { acc in
                        accountChip(acc, selected: draft.accountId == acc.id) { draft.accountId = acc.id }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
        }
    }

    private var transferAccountPickers: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text("从（转出）")
                    .font(XMFont.rounded(13, weight: .semibold))
                    .foregroundStyle(XMColor.textSecondary)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(store.spendableAccounts) { acc in
                            accountChip(acc, selected: draft.accountId == acc.id) {
                                draft.accountId = acc.id
                                if draft.toAccountId == acc.id {
                                    draft.toAccountId = store.spendableAccounts.first(where: { $0.id != acc.id })?.id ?? ""
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("到（转入）")
                    .font(XMFont.rounded(13, weight: .semibold))
                    .foregroundStyle(XMColor.textSecondary)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(store.spendableAccounts.filter { $0.id != draft.accountId }) { acc in
                            accountChip(acc, selected: draft.toAccountId == acc.id) { draft.toAccountId = acc.id }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollIndicators(.hidden)
            }
        }
    }

    private func accountChip(_ acc: LedgerAccount, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            let core = HStack(spacing: 6) {
                Text(acc.icon).font(.system(size: 14))
                VStack(alignment: .leading, spacing: 0) {
                    Text(acc.name)
                        .font(XMFont.rounded(13, weight: .semibold))
                        .foregroundStyle(selected ? Color.white : XMColor.textPrimary)
                    Text(Money.symbol(store.balance(acc)))
                        .font(XMFont.amount(10.5, weight: .medium))
                        .foregroundStyle(selected ? Color.white.opacity(0.85) : XMColor.textTertiary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            if selected {
                core.background(Capsule().fill(XMColor.blue))
                    .overlay { Capsule().strokeBorder(Color.white.opacity(0.35), lineWidth: 0.8) }
                    .shadow(color: XMColor.blue.opacity(0.3), radius: 8, x: 0, y: 4)
            } else {
                core.glassCard(radius: 20)
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: 键盘

    private var keypad: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(operatorKeys, id: \.self) { op in
                    Button {
                        draft.press(op)
                        Haptics.tap()
                    } label: {
                        Text(op)
                            .font(XMFont.rounded(21, weight: .bold))
                            .foregroundStyle(XMColor.blue)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(KeypadButtonStyle())
                    .accessibilityIdentifier("add.op.\(op)")
                }
                Button {
                    draft.press("AC")
                    smartHint = ""
                    savedFlash = ""
                    Haptics.tap()
                } label: {
                    Text("AC")
                        .font(XMFont.rounded(15, weight: .bold))
                        .foregroundStyle(XMColor.textSecondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(KeypadButtonStyle())
                .accessibilityIdentifier("add.op.AC")
            }
            ForEach(keypadRows, id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(row, id: \.self) { key in
                        Button {
                            draft.press(key)
                            Haptics.tap()
                        } label: {
                            Group {
                                if key == "⌫" {
                                    Image(systemName: "delete.left.fill").font(.system(size: 19, weight: .semibold))
                                } else {
                                    Text(key).font(XMFont.rounded(24, weight: .semibold))
                                }
                            }
                            .foregroundStyle(XMColor.textPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(KeypadButtonStyle())
                        .accessibilityIdentifier("add.key.\(key)")
                    }
                }
            }
        }
        .padding(8)
        .glassCard(radius: 22)
    }

    private var actionButtons: some View {
        HStack(spacing: 10) {
            if isEditing {
                Button {
                    showDeleteConfirm = true
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(XMColor.red)
                        .frame(width: 52, height: 50)
                        .glassCard(radius: 25, interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("删除这笔账单")
                .accessibilityIdentifier("add.delete")
            }
            if !isEditing {
                Button {
                    continuous.toggle()
                    Haptics.tap()
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: continuous ? "infinity.circle.fill" : "infinity.circle").font(.system(size: 19, weight: .semibold))
                        Text("连续记账").font(.system(size: 9.5, weight: .bold))
                    }
                    .foregroundStyle(continuous ? .white : XMColor.blue)
                    .frame(width: 58, height: 50)
                    .background(continuous ? AnyShapeStyle(XMColor.blue) : AnyShapeStyle(Color.white.opacity(0.55)), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(continuous ? Color.white.opacity(0.3) : XMColor.blue.opacity(0.25), lineWidth: 0.8))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("连续记账")
                .accessibilityValue(continuous ? "1" : "0")
                .accessibilityIdentifier("add.continuous")
            }
            GlassPrimaryButton(isEditing ? "保存修改" : "保存", systemImage: "checkmark",
                               tint: draft.type == .income ? XMColor.green : XMColor.blue,
                               isEnabled: draft.amount > 0 && !draft.accountId.isEmpty,
                               accessibilityID: "add.save") {
                save()
            }
        }
    }

    // MARK: 逻辑

    private func prepareDraft() {
        if let id = draft.id, let deco = store.decoration(id) {
            sticker = deco.sticker
            mood = deco.mood
        }
        if let id = draft.id, let st = store.reimburseStatus(txId: id) { reimburse = st }
        if draft.accountId.isEmpty || store.spendableAccounts.first(where: { $0.id == draft.accountId }) == nil {
            if let last = store.settings.lastAccountId, store.spendableAccounts.contains(where: { $0.id == last }) {
                draft.accountId = last
            } else {
                draft.accountId = store.spendableAccounts.first?.id ?? ""
            }
        }
        if draft.type == .transfer {
            if draft.toAccountId.isEmpty || draft.toAccountId == draft.accountId {
                draft.toAccountId = store.spendableAccounts.first(where: { $0.id != draft.accountId })?.id ?? ""
            }
        } else if draft.categoryId.isEmpty || store.category(draft.categoryId)?.type != (draft.type == .income ? .income : .expense) {
            draft.categoryId = categories.first?.id ?? ""
        }
    }

    private func setType(_ newType: TxType) {
        guard newType != draft.type else { return }
        draft.type = newType
        smartHint = ""
        lastSuggestedCategory = nil
        if newType == .transfer {
            draft.categoryId = ""
            if draft.toAccountId.isEmpty || draft.toAccountId == draft.accountId {
                draft.toAccountId = store.spendableAccounts.first(where: { $0.id != draft.accountId })?.id ?? ""
            }
        } else {
            let kind: CategoryKind = newType == .income ? .income : .expense
            if store.category(draft.categoryId)?.type != kind {
                draft.categoryId = store.categories.first(where: { $0.type == kind })?.id ?? ""
            }
        }
    }

    private func smartReasonText(_ reason: String) -> String {
        switch reason {
        case "sameNote": return "同备注记忆"
        case "similarNote": return "相似备注记忆"
        case "lastAccount": return "上次用这个账户的分类"
        default: return "最近常用分类"
        }
    }

    /// v7.4：根据备注相似度 / 同账户最近分类自动预选，用户手动改过分类后不再覆盖
    private func applySmartSuggestionIfNeeded() {
        guard !isEditing, draft.type != .transfer else { return }
        let trimmed = draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            smartHint = ""
            lastSuggestedCategory = nil
            return
        }
        guard let suggestion = SmartEntryMemoryV74.suggest(type: draft.type, note: trimmed, data: store.data, accountId: draft.accountId) else { return }
        let defaultId = categories.first?.id
        if draft.categoryId.isEmpty || draft.categoryId == defaultId || draft.categoryId == lastSuggestedCategory {
            if draft.categoryId != suggestion.categoryId {
                draft.categoryId = suggestion.categoryId
            }
            lastSuggestedCategory = suggestion.categoryId
            smartHint = "已智能归类到「\(store.category(suggestion.categoryId)?.name ?? "分类")」· \(smartReasonText(suggestion.reason))"
        }
    }

    private func save() {
        noteFocused = false
        let beforeIDs = Set(store.data.transactions.map(\.id))
        if let error = store.saveTransaction(draft) {
            store.showToast(error, style: .warning)
            Haptics.warning()
            return
        }
        let txID = draft.id ?? store.data.transactions.first(where: { !beforeIDs.contains($0.id) })?.id
        if let txID, draft.type != .transfer {
            store.setDecoration(txId: txID, sticker: sticker, mood: mood)
        }
        if let txID, draft.type == .expense {
            store.setReimburse(txId: txID, status: reimburse)
        }
        _ = fun.sync(store: store)
        if continuous && !isEditing {
            // 连续记账 2.0：保留类型 / 账户 / 日期 / 分类，清空金额与备注，不关闭面板
            let savedText = Money.symbol(draft.amount)
            let keptType = draft.type
            let keptAccount = draft.accountId
            let keptTo = draft.toAccountId
            let keptCategory = draft.categoryId
            let keptDate = draft.date
            draft = TxDraft(id: nil, type: keptType, amountText: "", categoryId: keptCategory, accountId: keptAccount, toAccountId: keptTo, date: keptDate, note: "")
            sticker = ""
            mood = ""
            reimburse = nil
            smartHint = ""
            lastSuggestedCategory = nil
            savedFlash = "✓ 已保存 \(savedText)，继续记下一笔"
            Haptics.success()
            return
        }
        if fun.celebration == nil {
            fun.celebrate(message: "记好啦 🐳 小鱼干 +1", emoji: draft.type == .income ? "💰" : "✨")
        }
        dismiss()
    }

    private func deleteDraft() {
        guard let id = draft.id else { return }
        if let error = store.deleteTransaction(id: id) {
            store.showToast(error, style: .warning)
            return
        }
        // 等 confirmationDialog 完全收起后再 dismiss sheet，避免 iOS 26 上两个 dismiss 事务互相抵消导致编辑页不关闭
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { dismiss() }
    }
}

/// 键盘按键：按下时浅蓝高亮
struct KeypadButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(configuration.isPressed ? XMColor.blue.opacity(0.16) : Color.white.opacity(0.0))
            )
    }
}