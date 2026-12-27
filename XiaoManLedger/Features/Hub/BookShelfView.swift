import SwiftUI

// MARK: - 多账本：切换 / 新建 / 重命名 / 归档 / 删除

struct BookShelfView: View {
    @Environment(LedgerStore.self) private var store
    @State private var showEditor = false
    @State private var editingBook: LedgerBook?
    @State private var deleteTarget: LedgerBook?

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("我的账本") {
                        GlassIconButton(systemImage: "plus", size: 38, tint: XMColor.blue) {
                            editingBook = nil; showEditor = true
                        }
                    }
                    mosaic
                    SceneBookV38Card()
                    liveSection
                    if !store.archivedBooks.isEmpty { archivedSection }
                    tipsCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showEditor) {
            BookEditorSheet(book: editingBook).environment(store)
        }
        .confirmationDialog("删除账本？", isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }), titleVisibility: .visible) {
            Button("删除「\(deleteTarget?.name ?? "")」", role: .destructive) {
                if let b = deleteTarget, let err = store.deleteBook(id: b.id) { store.showToast(err, style: .warning) }
                deleteTarget = nil
            }
            Button("取消", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("这本账本里的全部流水、账户与目标都会被删除，无法恢复。")
        }
    }

    /// v7.0 隐私保险箱 2.0：启用保护后，隐藏账本不出现在账本书架与切换列表中
    private var visibleLiveBooks: [LedgerBook] {
        PrivacyVaultV7.visibleBooks(store.liveBooks, config: PrivacyVaultV7.load())
    }

    private var visibleArchivedBooks: [LedgerBook] {
        PrivacyVaultV7.visibleBooks(store.archivedBooks, config: PrivacyVaultV7.load())
    }

    private var mosaic: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(Array(visibleLiveBooks.enumerated()), id: \.offset) { pair in
                    let idx = pair.offset
                    let b = pair.element
                    Button {
                        if let err = store.switchBook(id: b.id) { store.showToast(err, style: .warning) }
                    } label: {
                        VStack(spacing: 6) {
                            Text(b.icon).font(.system(size: 26))
                            Text(b.name).font(XMFont.rounded(12.5, weight: .bold))
                                .foregroundStyle(b.id == store.activeBookId ? .white : XMColor.textPrimary)
                                .lineLimit(1)
                        }
                        .frame(width: 84, height: 84)
                        .background {
                            if b.id == store.activeBookId {
                                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(XMColor.funGradients[idx % XMColor.funGradients.count])
                            } else {
                                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white.opacity(0.6))
                            }
                        }
                        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.75), lineWidth: 1))
                        .shadow(color: XMColor.blue.opacity(0.12), radius: 8, y: 4)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var liveSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "使用中的账本", trailingText: "\(visibleLiveBooks.count) 本")
            VStack(spacing: 10) {
                ForEach(visibleLiveBooks) { b in
                    bookRow(b, archived: false)
                }
            }
        }
    }

    private var archivedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "已归档", trailingText: "\(visibleArchivedBooks.count) 本")
            VStack(spacing: 10) {
                ForEach(visibleArchivedBooks) { b in bookRow(b, archived: true) }
            }
        }
    }

    private func bookRow(_ b: LedgerBook, archived: Bool) -> some View {
        let isActive = b.id == store.activeBookId
        let payload = store.bookSummary(id: b.id)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(b.icon).font(.system(size: 24))
                    .frame(width: 46, height: 46)
                    .background(Color(xmHex: b.colorHex).opacity(0.20), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(b.name).font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        if isActive { FunPill(text: "当前", emoji: "⭐️", index: 3) }
                        if archived { FunPill(text: "已归档", emoji: "📦", index: 5) }
                    }
                    Text(payload)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
            }
            HStack(spacing: 8) {
                if !isActive {
                    CandyButton(title: archived ? "取消归档并切换" : "切换到这本", emoji: "🔁", index: 1) {
                        if archived { _ = store.setBookArchived(id: b.id, archived: false) }
                        if let err = store.switchBook(id: b.id) { store.showToast(err, style: .warning) }
                    }
                }
                CandyButton(title: "编辑", emoji: "✏️", index: 2) {
                    editingBook = b; showEditor = true
                }
                CandyButton(title: archived ? "取消归档" : "归档", emoji: "📦", index: 4) {
                    if let err = store.setBookArchived(id: b.id, archived: !archived) { store.showToast(err, style: .warning) }
                }
                if store.books.count > 1 && !isActive {
                    Button {
                        deleteTarget = b
                    } label: {
                        Image(systemName: "trash").font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.red)
                            .frame(width: 34, height: 34)
                            .background(Color.white.opacity(0.55), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24, tint: isActive ? Color(xmHex: b.colorHex).opacity(0.10) : nil)
    }

    private var tipsCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("💡").font(.system(size: 20))
            Text("每本账本都有独立的流水、账户余额、预算、存钱目标与周期规则。切换账本后首页、统计、小组件都会跟着换；归档的账本不会出现在切换列表里，但数据一直保留。")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .lineSpacing(3)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 22)
    }
}

/// 新建 / 编辑账本
struct BookEditorSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let book: LedgerBook?

    @State private var name: String
    @State private var icon: String
    @State private var colorHex: String

    init(book: LedgerBook?) {
        self.book = book
        _name = State(initialValue: book?.name ?? "")
        _icon = State(initialValue: book?.icon ?? "🏠")
        _colorHex = State(initialValue: book?.colorHex ?? "#5AB8FF")
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text(book == nil ? "新建账本" : "编辑账本")
                            .font(XMFont.rounded(22, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                    }
                    .padding(.top, 8)

                    HStack(spacing: 12) {
                        Text(icon).font(.system(size: 30))
                            .frame(width: 64, height: 64)
                            .background(Color(xmHex: colorHex).opacity(0.25), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.8), lineWidth: 1))
                        HubField(placeholder: "账本名称，比如「日本旅行」", text: $name)
                    }

                    Text("选个图标").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 10) {
                        ForEach(BookFactory.iconPresets, id: \.self) { emoji in
                            Button { icon = emoji } label: {
                                Text(emoji).font(.system(size: 22))
                                    .frame(width: 40, height: 40)
                                    .background(icon == emoji ? Color(xmHex: colorHex).opacity(0.35) : Color.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text("选个颜色").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    HStack(spacing: 12) {
                        ForEach(BookFactory.colorPresets, id: \.self) { hex in
                            Button { colorHex = hex } label: {
                                Circle().fill(Color(xmHex: hex)).frame(width: 30, height: 30)
                                    .overlay(Circle().strokeBorder(.white, lineWidth: colorHex == hex ? 3 : 0))
                                    .shadow(color: Color(xmHex: hex).opacity(0.4), radius: 5, y: 2)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    GlassPrimaryButton(book == nil ? "创建并切换过去" : "保存修改", systemImage: "checkmark.circle.fill") {
                        let err: String?
                        if let book {
                            err = store.renameBook(id: book.id, name: name, icon: icon, colorHex: colorHex)
                        } else {
                            err = store.addBook(name: name, icon: icon, colorHex: colorHex)
                        }
                        if let err { store.showToast(err, style: .warning) } else { dismiss() }
                    }
                    .padding(.top, 6)
                    Text(book == nil ? "新账本会从空白开始：默认分类与账户，预算、目标、周期规则都不会带上旧账本的。" : "修改只影响账本名称、图标与颜色，不影响里面的账目。")
                        .font(.system(size: 12)).foregroundStyle(XMColor.textTertiary)
                }
                .padding(.horizontal, 20).padding(.bottom, 30)
            }
        }
    }
}
