import SwiftUI

// MARK: - 转账

struct TransferSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let prefillFromId: String?

    @State private var amountText = ""
    @State private var fromId = ""
    @State private var toId = ""
    @State private var note = ""
    @State private var date = Date()

    private var amount: Double { Double(amountText) ?? 0 }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("账户转账")
                            .font(XMFont.rounded(20, weight: .heavy))
                            .foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                    }

                    amountField
                    pickerBlock(title: "从（转出）", selectedId: fromId) { id in
                        fromId = id
                        if toId == id {
                            toId = store.spendableAccounts.first(where: { $0.id != id })?.id ?? ""
                        }
                    }
                    pickerBlock(title: "到（转入）", selectedId: toId) { id in
                        toId = id
                    }
                    HStack(spacing: 8) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(XMColor.textTertiary)
                        TextField("备注（可选，如：转到微信零花）", text: $note)
                            .font(.system(size: 15))
                            .foregroundStyle(XMColor.textPrimary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .glassCard(radius: 16)

                    HStack {
                        Text("日期")
                            .font(XMFont.rounded(14, weight: .semibold))
                            .foregroundStyle(XMColor.textSecondary)
                        Spacer()
                        DatePicker("", selection: $date, in: DateKey.date(from: "2020-01-01")...Date(), displayedComponents: .date)
                            .labelsHidden()
                            .environment(\.locale, Locale(identifier: "zh_CN"))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .glassCard(radius: 16)

                    GlassPrimaryButton("确认转账", systemImage: "arrow.left.arrow.right",
                                       isEnabled: amount > 0 && !fromId.isEmpty && !toId.isEmpty && fromId != toId) {
                        confirm()
                    }
                    if fromId == toId && !fromId.isEmpty {
                        Text("转出和转入不能是同一个账户")
                            .font(.system(size: 12.5))
                            .foregroundStyle(XMColor.orange)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear(perform: initialise)
    }

    private var amountField: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text("¥")
                .font(XMFont.rounded(22, weight: .bold))
                .foregroundStyle(XMColor.blue)
            TextField("0.00", text: $amountText)
                .font(XMFont.amount(38, weight: .heavy))
                .foregroundStyle(XMColor.textPrimary)
                .keyboardType(.decimalPad)
            if !amountText.isEmpty {
                Button {
                    amountText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(XMColor.textTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .glassCard(radius: 24)
    }

    private func pickerBlock(title: String, selectedId: String, onPick: @escaping (String) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(XMFont.rounded(13, weight: .semibold))
                .foregroundStyle(XMColor.textSecondary)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(store.spendableAccounts) { acc in
                        let selected = acc.id == selectedId
                        Button {
                            onPick(acc.id)
                        } label: {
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
                            } else {
                                core.glassCard(radius: 20)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func initialise() {
        guard fromId.isEmpty else { return }
        let list = store.spendableAccounts
        if let pre = prefillFromId, list.contains(where: { $0.id == pre }) {
            fromId = pre
        } else if let last = store.settings.lastAccountId, list.contains(where: { $0.id == last }) {
            fromId = last
        } else {
            fromId = list.first?.id ?? ""
        }
        toId = list.first(where: { $0.id != fromId })?.id ?? ""
    }

    private func confirm() {
        let draft = TxDraft(
            id: nil, type: .transfer, amountText: amountText, categoryId: "",
            accountId: fromId, toAccountId: toId, date: date,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        if let error = store.saveTransaction(draft) {
            store.showToast(error, style: .warning)
        } else {
            dismiss()
        }
    }
}

// MARK: - 新增 / 编辑账户

struct AccountEditorSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let editing: LedgerAccount?

    @State private var name = ""
    @State private var kind: AccountKind = .debit
    @State private var icon = "🏦"
    @State private var colorHex = "#0A7CFF"
    @State private var initialText = ""
    @State private var limitText = ""
    @State private var showDeleteConfirm = false
    @State private var loaded = false

    private let icons = ["💬", "💠", "🏦", "💳", "💵", "🪙", "📱", "🎓", "🏠", "🚌", "🧧", "🐷"]

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(editing == nil ? "添加账户" : "编辑账户")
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
                        TextField("账户名称，如：招商银行卡", text: $name)
                            .font(XMFont.rounded(17, weight: .semibold))
                            .foregroundStyle(XMColor.textPrimary)
                    }
                    .padding(14)
                    .glassCard(radius: 22)

                    fieldBlock("账户类型") {
                        GlassSegmented(options: AccountKind.allCases.map { ($0, $0.title) }, selection: $kind)
                    }

                    fieldBlock("图标") {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(icons, id: \.self) { emoji in
                                    Button {
                                        icon = emoji
                                    } label: {
                                        Text(emoji)
                                            .font(.system(size: 21))
                                            .frame(width: 42, height: 42)
                                            .background(Color(xmHex: colorHex).opacity(icon == emoji ? 0.24 : 0.08),
                                                        in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                                            .overlay {
                                                if icon == emoji {
                                                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                                                        .strokeBorder(Color(xmHex: colorHex), lineWidth: 1.8)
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

                    fieldBlock("颜色") {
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

                    fieldBlock(kind == .credit ? "初始欠款（可为 0）" : "初始余额") {
                        HStack {
                            Text("¥").foregroundStyle(XMColor.textSecondary)
                            TextField("0.00", text: $initialText)
                                .keyboardType(.decimalPad)
                                .font(XMFont.amount(18, weight: .semibold))
                                .foregroundStyle(XMColor.textPrimary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .glassCard(radius: 16)
                    }

                    if kind == .credit {
                        fieldBlock("信用额度") {
                            HStack {
                                Text("¥").foregroundStyle(XMColor.textSecondary)
                                TextField("如 5000", text: $limitText)
                                    .keyboardType(.decimalPad)
                                    .font(XMFont.amount(18, weight: .semibold))
                                    .foregroundStyle(XMColor.textPrimary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .glassCard(radius: 16)
                        }
                    }

                    GlassPrimaryButton(editing == nil ? "添加账户" : "保存修改", systemImage: "checkmark", isEnabled: !name.trimmingCharacters(in: .whitespaces).isEmpty) {
                        save()
                    }

                    if editing != nil {
                        Button {
                            showDeleteConfirm = true
                        } label: {
                            Text("删除这个账户")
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
        .confirmationDialog("删除这个账户？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除账户", role: .destructive) { deleteAccount() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只有没有任何关联流水的账户才能删除，删除后不可恢复。")
        }
    }

    private func fieldBlock<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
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
        if let acc = editing {
            name = acc.name
            kind = acc.type
            icon = acc.icon
            colorHex = acc.colorHex
            initialText = acc.initial == 0 ? "" : TxDraft.text(from: acc.initial)
            limitText = acc.creditLimit == 0 ? "" : TxDraft.text(from: acc.creditLimit)
        }
    }

    private func save() {
        let error = store.saveAccount(
            id: editing?.id, name: name, type: kind, icon: icon, colorHex: colorHex,
            initial: Double(initialText) ?? 0, creditLimit: Double(limitText) ?? 0
        )
        if let error {
            store.showToast(error, style: .warning)
        } else {
            dismiss()
        }
    }

    private func deleteAccount() {
        guard let id = editing?.id else { return }
        if let error = store.deleteAccount(id: id) {
            store.showToast(error, style: .warning)
        } else {
            dismiss()
        }
    }
}