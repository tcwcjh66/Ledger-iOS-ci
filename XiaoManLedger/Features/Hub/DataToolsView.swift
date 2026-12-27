import SwiftUI
import UniformTypeIdentifiers

// MARK: - 自动本地备份 + 通用 CSV 导入

struct DataToolsView: View {
    @Environment(LedgerStore.self) private var store
    @State private var backups: [URL] = []
    @State private var restoreTarget: URL?
    @State private var showImporter = false
    @State private var csvDrafts: [TxDraft] = []
    @State private var csvError: String?
    @State private var csvFileName = ""

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("自动备份 & CSV")
                    backupCard
                    NavigationLink(value: HubDestination.recycleBin) {
                        HStack(spacing: 10) {
                            Text("♻️").font(.system(size: 22))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("回收站 & 时间机器").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                Text("删除的账单 30 天内可恢复 · 按天快照一键回滚").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                        }
                        .padding(13).glassCard(radius: 22, interactive: true)
                    }.buttonStyle(.plain)
                    backupList
                    NavigationLink(value: HubDestination.backupCenterV38) {
                        HStack(spacing: 10) {
                            Text("🛡️").font(.system(size: 22))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("备份体检 2.0").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                Text("数据审计修复 · 完整归档校验 · 迁移与恢复演练 · CSV 2.0").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                        }
                        .padding(13).glassCard(radius: 22, interactive: true)
                    }.buttonStyle(.plain)
                    csvCard
                    if !csvDrafts.isEmpty { csvPreview }
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { backups = store.autoBackups() }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.commaSeparatedText, .plainText, .data], allowsMultipleSelection: false) { result in
            handleFile(result)
        }
        .confirmationDialog("恢复这份自动备份？", isPresented: Binding(get: { restoreTarget != nil }, set: { if !$0 { restoreTarget = nil } }), titleVisibility: .visible) {
            Button("恢复（覆盖当前账本）") {
                if let url = restoreTarget {
                    if let err = store.restoreAutoBackup(url) { store.showToast(err, style: .warning) }
                    else { store.showToast("已恢复到 \(url.lastPathComponent)", style: .success); backups = store.autoBackups() }
                }
                restoreTarget = nil
            }
            Button("取消", role: .cancel) { restoreTarget = nil }
        } message: {
            Text("会把当前账本整体替换成这份快照里的内容，恢复前建议先点一次「立即备份」。")
        }
    }

    private var backupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🛟", size: 44, gradientIndex: 0)
                VStack(alignment: .leading, spacing: 1) {
                    Text("自动本地备份").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("每天首次改动自动存一份，滚动保留最近 7 天，全部存在手机本地。")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
                }
                Spacer(minLength: 0)
            }
            CandyButton(title: "立即备份", emoji: "💾", index: 1) {
                if store.backupNow() {
                    backups = store.autoBackups()
                    store.showToast("已备份到本机（共 \(backups.count) 份）", style: .success)
                } else {
                    store.showToast("当前环境不支持文件备份", style: .warning)
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 26)
    }

    private var backupList: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "最近 7 天快照", trailingText: "\(backups.count) 份")
            if backups.isEmpty {
                EmptyStateView(icon: "🗂️", title: "还没有自动备份", message: "记一笔或点上面的「立即备份」就会生成第一份快照。")
            } else {
                VStack(spacing: 0) {
                    ForEach(backups, id: \.self) { url in
                        HStack(spacing: 12) {
                            Text("💾").font(.system(size: 18))
                                .frame(width: 38, height: 38)
                                .background(XMColor.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(backupTitle(url)).font(XMFont.rounded(15, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                                Text(url.lastPathComponent).font(.system(size: 11.5)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                            }
                            Spacer()
                            CandyButton(title: "恢复", emoji: "↩️", index: 2) { restoreTarget = url }
                        }
                        .padding(.vertical, 9)
                        if url != backups.last { Divider().overlay(XMColor.separator) }
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 4)
                .glassCard(radius: 24)
            }
        }
    }

    private func backupTitle(_ url: URL) -> String {
        let name = url.lastPathComponent.replacingOccurrences(of: AutoBackup.filePrefix, with: "").replacingOccurrences(of: ".json", with: "")
        let today = DateKey.todayKey()
        if name == today { return "今天 · \(name)" }
        let yesterday = DateKey.key(from: DateKey.addDays(-1, to: Date()))
        if name == yesterday { return "昨天 · \(name)" }
        return name
    }

    private var csvCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("📥").font(.system(size: 18))
                Text("CSV 导入（通用表格）").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
            }
            Text("表头需要包含「日期」与「金额」列，可选「类型 / 分类 / 账户 / 备注」。支持 Ledger 自己导出的 CSV，也支持其他记账软件导出的同类表格；分类、账户按名称匹配，认不出来时自动猜分类。")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
            HStack(spacing: 8) {
                CandyButton(title: "选择 CSV 文件", emoji: "📄", index: 0) { showImporter = true }
                CandyButton(title: "复制表头模板", emoji: "📋", index: 4) {
                    UIPasteboard.general.string = CSVImport.template()
                    store.showToast("模板已复制，填好后存成 CSV 再导入", style: .success)
                }
            }
            if let csvError {
                Text(csvError).font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.red)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 26)
    }

    private var csvPreview: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("预览 · \(csvFileName)").font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                Spacer()
                FunPill(text: "共 \(csvDrafts.count) 笔", emoji: "🧾", index: 1)
            }
            VStack(spacing: 0) {
                ForEach(Array(csvDrafts.prefix(8).enumerated()), id: \.offset) { pair in
                    let d = pair.element
                    HStack(spacing: 10) {
                        Text(store.category(d.categoryId)?.icon ?? "✨").font(.system(size: 18))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(d.note.isEmpty ? (store.category(d.categoryId)?.name ?? "未分类") : d.note)
                                .font(XMFont.rounded(14.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                            Text("\(DateKey.key(from: d.date)) · \(store.account(d.accountId)?.name ?? d.accountId)").font(.system(size: 11.5)).foregroundStyle(XMColor.textSecondary)
                        }
                        Spacer()
                        Text((d.type == .income ? "+" : "−") + Money.symbol(d.amount))
                            .font(XMFont.amount(14.5, weight: .bold))
                            .foregroundStyle(d.type == .income ? XMColor.green : XMColor.textPrimary)
                    }
                    .padding(.vertical, 8)
                    if pair.offset < min(8, csvDrafts.count) - 1 { Divider().overlay(XMColor.separator) }
                }
            }
            if csvDrafts.count > 8 {
                Text("只预览前 8 笔，导入时会全部处理。").font(.system(size: 11.5)).foregroundStyle(XMColor.textTertiary)
            }
            GlassPrimaryButton("确认导入 \(csvDrafts.count) 笔", systemImage: "square.and.arrow.down.fill") {
                let r = store.importTransactions(csvDrafts)
                store.showToast("CSV 导入完成：新增 \(r.added) 笔\(r.skipped > 0 ? "，跳过 \(r.skipped) 笔" : "")", style: .success)
                csvDrafts = []; csvFileName = ""; backups = store.autoBackups()
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 26)
    }

    private func handleFile(_ result: Result<[URL], Error>) {
        csvError = nil
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let secured = url.startAccessingSecurityScopedResource()
            defer { if secured { url.stopAccessingSecurityScopedResource() } }
            do {
                let raw = try Data(contentsOf: url)
                let text = StatementParser.decode(raw)
                let drafts = try CSVImport.parse(text, data: store.data)
                csvDrafts = drafts
                csvFileName = url.lastPathComponent
                store.showToast("识别到 \(drafts.count) 笔，确认后即可导入", style: .info)
            } catch {
                csvDrafts = []
                csvError = (error as? LocalizedError)?.errorDescription ?? "读取 CSV 失败：\(error.localizedDescription)"
            }
        case .failure(let error):
            csvError = "选择文件失败：\(error.localizedDescription)"
        }
    }
}
