import SwiftUI
import PhotosUI
import UIKit
import UniformTypeIdentifiers

// MARK: - 智能导入：微信 / 支付宝账单 CSV，或支付截图 OCR 识别

struct StatementImportView: View {
    enum Mode: String, CaseIterable {
        case file, ocr
        var title: String { self == .file ? "账单文件" : "截图识别" }
    }

    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var mode: Mode = .file
    @State private var showFilePicker = false
    @State private var photoItem: PhotosPickerItem?
    @State private var batchItems: [PhotosPickerItem] = []
    @State private var batchProgress = ""
    @State private var isLoading = false
    @State private var errorText: String?
    @State private var records: [ImportedTx] = []
    @State private var sourceText: String = ""
    @State private var didAutoClipboard = false
    /// 由 xiaoman://scan?clipboard=1 或快捷指令打开时为 true：进入页面自动读剪贴板里的支付截图
    let autoClipboard: Bool

    init(autoClipboard: Bool = false) {
        self.autoClipboard = autoClipboard
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    GlassSegmented(options: Mode.allCases.map { ($0, $0.title) }, selection: $mode)

                    if mode == .file { fileCard }
                    if mode == .ocr { ocrCard }
                    if mode == .ocr { shortcutCard }

                    if isLoading {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text(mode == .file ? "正在解析账单…" : (batchProgress.isEmpty ? "正在识别图片文字…" : batchProgress))
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(XMColor.textSecondary)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(radius: 20)
                    }

                    if let errorText {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(XMColor.orange)
                            Text(errorText)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(XMColor.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassCard(radius: 18)
                    }

                    if !records.isEmpty {
                        previewCard
                        confirmButton
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
        }
        .onChange(of: mode) { _, _ in
            records = []; errorText = nil; sourceText = ""
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { await runOCR(item) }
        }
        .onChange(of: batchItems) { _, items in
            guard !items.isEmpty else { return }
            Task { await runBatchOCR(items) }
        }
        .fileImporter(isPresented: $showFilePicker,
                      allowedContentTypes: [.commaSeparatedText, .plainText, .text, .data, .pdf],
                      allowsMultipleSelection: false) { result in
            handleFile(result)
        }
        .onAppear {
            guard autoClipboard, !didAutoClipboard else { return }
            didAutoClipboard = true
            mode = .ocr
            Task {
                // 等弹层动画结束、剪贴板内容就绪后再读图
                try? await Task.sleep(nanoseconds: 350_000_000)
                await loadClipboardImage()
            }
        }
    }

    // MARK: 头部

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("智能导入")
                    .font(XMFont.rounded(22, weight: .heavy))
                    .foregroundStyle(XMColor.textPrimary)
                Text("账单原始文件只在本机解析，不联网、不上传")
                    .font(.system(size: 12.5))
                    .foregroundStyle(XMColor.textSecondary)
            }
            Spacer()
            GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
        }
        .padding(.top, 6)
    }

    // MARK: 账单文件

    private var fileCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("支持官方导出的 CSV 账单 / 银行信用卡 PDF 账单")
                .font(XMFont.rounded(15.5, weight: .bold))
                .foregroundStyle(XMColor.textPrimary)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(StatementSource.allCases) { src in
                    HStack(alignment: .top, spacing: 8) {
                        Text(src.icon).font(.system(size: 15))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(src.rawValue)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(XMColor.textPrimary)
                            Text(src.fileHint)
                                .font(.system(size: 11.5))
                                .foregroundStyle(XMColor.textTertiary)
                                .lineSpacing(1)
                        }
                    }
                }
            }
            GlassPrimaryButton("选择账单文件（CSV / PDF）", systemImage: "folder.badge.plus", isEnabled: !isLoading) {
                errorText = nil
                showFilePicker = true
            }
            Text("微信 / 支付宝账单解压后是 .csv 文件；银行、信用卡电子账单可直接选 .pdf，本机 PDFKit 提取文字后按「日期 + 金额」逐行解析。已退款、已关闭和“不计收支”的记录会自动跳过，已在账本里的相同记录不会重复导入。")
                .font(.system(size: 11.5))
                .foregroundStyle(XMColor.textTertiary)
                .lineSpacing(2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    // MARK: 截图识别

    private var ocrCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("拍一张小票，或选一张支付成功截图")
                .font(XMFont.rounded(15.5, weight: .bold))
                .foregroundStyle(XMColor.textPrimary)
            Text("系统 Vision 在本机识别图片里的「实付 / 合计」金额与商户名，识别结果只作候选，确认后才会入账。")
                .font(.system(size: 12.5))
                .foregroundStyle(XMColor.textSecondary)
                .lineSpacing(2)
            PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                HStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle.angled")
                    Text("选择单张小票 / 支付截图")
                }
                .font(XMFont.rounded(16, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(XMColor.blue, in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isLoading)

            Button {
                Task { await loadClipboardImage() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "doc.on.clipboard.fill")
                    Text("读取剪贴板截图（快捷指令自动记账）")
                }
                .font(XMFont.rounded(15.5, weight: .semibold))
                .foregroundStyle(XMColor.teal)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(XMColor.teal.opacity(0.12), in: Capsule())
                .overlay(Capsule().strokeBorder(XMColor.teal.opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(isLoading)
            .accessibilityLabel("读取剪贴板里的支付截图并识别金额")

            PhotosPicker(selection: $batchItems, maxSelectionCount: 10, matching: .images, photoLibrary: .shared()) {
                HStack(spacing: 8) {
                    Image(systemName: "square.stack.3d.up.fill")
                    Text("批量选截图（最多 10 张 · 自动合并去重）")
                }
                .font(XMFont.rounded(15, weight: .semibold))
                .foregroundStyle(XMColor.blue)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(Color.white.opacity(0.65), in: Capsule())
                .overlay(Capsule().strokeBorder(XMColor.blue.opacity(0.28), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(isLoading)
            .accessibilityLabel("批量选择支付截图识别记账")

            Text("📸 小技巧：把相册里最近的支付截图一次勾选最多 10 张，会逐张 OCR 后合并成一份待确认清单，重复的金额与时间会自动跳过。")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    // MARK: 快捷指令自动记账（v3.5，免费 Apple ID 也能用）

    private var shortcutCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("⚡️").font(.system(size: 18))
                Text("快捷指令 · 支付后自动截图记账").font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            Text("不用手动选图：在「快捷指令」里做一条自动化，支付完截屏 → 拷贝到剪贴板 → 打开 Ledger 截图页，进页面就会自动 OCR 出待确认账单。")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            VStack(alignment: .leading, spacing: 7) {
                shortcutStep("1", "新建快捷指令，添加「截屏」")
                shortcutStep("2", "添加「拷贝到剪贴板」，把截屏图片放进去")
                shortcutStep("3", "添加「打开 URL」，填 xiaoman://scan?clipboard=1")
                shortcutStep("4", "在「自动化」里设为付款后 / 打开微信、支付宝后运行，或绑定轻点背面两下")
            }
            HStack(spacing: 8) {
                CandyButton(title: "复制步骤", emoji: "📋", index: 0) {
                    UIPasteboard.general.string = """
                    Ledger 截图自动记账：
                    1. 新建快捷指令 → 添加「截屏」
                    2. 添加「拷贝到剪贴板」
                    3. 添加「打开 URL」→ xiaoman://scan?clipboard=1
                    4. 绑定自动化（打开微信/支付宝后或轻点背面两下）
                    5. 回到 Ledger 自动识别截图，确认后入账
                    """
                    store.showToast("步骤已复制，去快捷指令 App 粘贴着做", style: .success)
                }
                CandyButton(title: "打开快捷指令", emoji: "🚀", index: 4) {
                    if let url = URL(string: "shortcuts://"), UIApplication.shared.canOpenURL(url) {
                        UIApplication.shared.open(url)
                    }
                }
            }
            Text("免费 Apple ID 侧载也能用，不依赖分享扩展或付费开发者账号；识别仍在本机 Vision 完成，图片不会上传。")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func shortcutStep(_ index: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(index)
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(XMColor.blue, in: Circle())
            Text(text)
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(1.5)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 预览

    private var drafts: [TxDraft] { records.map { draft(for: $0) } }

    /// 结合「商户纠错记忆」：以前改过分类的商户，导入时直接沿用你纠正后的分类
    private func draft(for rec: ImportedTx) -> TxDraft {
        var d = StatementImporter.draft(for: rec, data: store.data)
        if rec.type == .expense, let learned = store.merchantCategoryId(for: rec.counterparty + " " + rec.note),
           store.expenseCategories.contains(where: { $0.id == learned }) {
            d.categoryId = learned
        }
        return d
    }

    private var totalExpense: Double {
        records.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount }
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("待导入 \(records.count) 笔")
                    .font(XMFont.rounded(16, weight: .bold))
                    .foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("支出 \(Money.symbol(totalExpense))")
                    .font(XMFont.amount(12.5, weight: .bold))
                    .foregroundStyle(XMColor.textSecondary)
            }
            if !sourceText.isEmpty {
                Text(sourceText)
                    .font(.system(size: 11.5))
                    .foregroundStyle(XMColor.textTertiary)
            }
            VStack(spacing: 0) {
                ForEach(Array(records.prefix(100).enumerated()), id: \.element.id) { index, rec in
                    previewRow(rec)
                    if index < min(records.count, 100) - 1 {
                        Divider().overlay(XMColor.separator)
                    }
                }
            }
            if records.count > 100 {
                Text("仅预览前 100 笔，确认导入会导入全部 \(records.count) 笔")
                    .font(.system(size: 11.5))
                    .foregroundStyle(XMColor.textTertiary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func previewRow(_ rec: ImportedTx) -> some View {
        let draft = draft(for: rec)
        let cat = store.category(draft.categoryId)
        let acc = store.account(draft.accountId)
        let note = draft.note.isEmpty ? (rec.counterparty.isEmpty ? "未备注" : rec.counterparty) : draft.note
        return HStack(spacing: 10) {
            CategoryIconBadge(icon: cat?.icon ?? "✨", colorHex: cat?.colorHex ?? "#8E8E93", size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(note)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(XMColor.textPrimary)
                    .lineLimit(1)
                Text("\(String(rec.dateKey.dropFirst(5))) · \(cat?.name ?? "未分类") · \(acc?.name ?? "未选账户")")
                    .font(.system(size: 11.5))
                    .foregroundStyle(XMColor.textTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Text((rec.type == .income ? "+" : "−") + Money.symbol(rec.amount))
                .font(XMFont.amount(14.5, weight: .bold))
                .foregroundStyle(rec.type == .income ? XMColor.green : XMColor.textPrimary)
        }
        .padding(.vertical, 8)
    }

    private var confirmButton: some View {
        GlassPrimaryButton("确认导入 \(records.count) 笔", systemImage: "tray.and.arrow.down.fill", isEnabled: !isLoading) {
            let result = store.importTransactions(drafts)
            if result.added > 0 {
                for (rec, d) in zip(records, drafts) where rec.type == .expense {
                    store.learnMerchantRule(note: d.note.isEmpty ? rec.counterparty : d.note, categoryId: d.categoryId)
                }
                Haptics.success()
                _ = FunStore.shared.sync(store: store)
                if FunStore.shared.celebration == nil {
                    FunStore.shared.celebrate(message: "导入成功 ✨ 已整理 \(result.added) 笔账单", emoji: "📥")
                }
                dismiss()
            }
        }
    }

    // MARK: 处理

    private func apply(_ recs: [ImportedTx], source: StatementSource, label: String) {
        let fresh = StatementImporter.forImport(records: recs, data: store.data)
        records = fresh
        sourceText = label
        if fresh.isEmpty {
            errorText = "共解析到 \(recs.count) 笔，但都已经在账本里了，没有新的记录可导入"
        } else if fresh.count < recs.count {
            errorText = nil
            sourceText = "\(label) · 已自动跳过 \(recs.count - fresh.count) 笔重复记录"
        } else {
            errorText = nil
        }
    }

    private func handleFile(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let secured = url.startAccessingSecurityScopedResource()
            defer { if secured { url.stopAccessingSecurityScopedResource() } }
            if url.pathExtension.lowercased() == "pdf" {
                let pdfRecs = PDFStatementService.parse(url: url)
                if pdfRecs.isEmpty {
                    records = []; sourceText = ""
                    errorText = "没有从这份 PDF 里识别到「日期 + 金额」行。扫描版 PDF 请改用「截图识别」或让银行导出文字版 PDF / CSV。"
                } else {
                    apply(pdfRecs, source: .wechat, label: "银行 / 信用卡 PDF 账单 · 共解析 \(pdfRecs.count) 笔")
                }
                return
            }
            do {
                let raw = try Data(contentsOf: url)
                let text = StatementParser.decode(raw)
                let parsed = try StatementParser.parse(text)
                apply(parsed.records, source: parsed.source, label: "\(parsed.source.rawValue)账单 · 共解析 \(parsed.records.count) 笔")
            } catch {
                records = []; sourceText = ""
                errorText = (error as? LocalizedError)?.errorDescription ?? "读取文件失败：\(error.localizedDescription)"
            }
        case .failure(let error):
            errorText = "选择文件失败：\(error.localizedDescription)"
        }
    }

    private func runBatchOCR(_ items: [PhotosPickerItem]) async {
        isLoading = true
        errorText = nil
        records = []; sourceText = ""
        defer { isLoading = false; batchItems = []; batchProgress = "" }
        var all: [ImportedTx] = []
        var failed = 0
        for (idx, item) in items.enumerated() {
            batchProgress = "正在识别第 \(idx + 1) / \(items.count) 张截图…"
            do {
                guard let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                    failed += 1
                    continue
                }
                let lines = await ReceiptOCRService.recognizeText(in: image)
                let recs = ReceiptTextParser.parse(lines: lines, dateKey: DateKey.todayKey())
                if recs.isEmpty { failed += 1 } else { all.append(contentsOf: recs) }
            } catch {
                failed += 1
            }
            await Task.yield()
        }
        if all.isEmpty {
            errorText = "这 \(items.count) 张图片里都没有识别到金额，换更清晰的支付截图试试"
        } else {
            apply(all, source: .wechat, label: "批量截图识别 · \(items.count) 张图片\(failed > 0 ? "（\(failed) 张未识别到金额）" : "") · 共找到 \(all.count) 个金额候选")
            let r = FunStore.shared.sync(store: store)
            _ = r
        }
    }

    private func runOCR(_ item: PhotosPickerItem) async {
        isLoading = true
        errorText = nil
        records = []; sourceText = ""
        defer { isLoading = false; photoItem = nil }
        do {
            guard let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                errorText = "读取图片失败，换一张试试"
                return
            }
            let lines = await ReceiptOCRService.recognizeText(in: image)
            let recs = ReceiptTextParser.parse(lines: lines, dateKey: DateKey.todayKey())
            if recs.isEmpty {
                errorText = "没有从图片里识别到金额，换一张更清晰的支付截图或小票试试"
            } else {
                apply(recs, source: .wechat, label: "截图识别 · 共找到 \(recs.count) 个金额候选")
            }
        } catch {
            errorText = "识别失败：\(error.localizedDescription)"
        }
    }

    /// 从系统剪贴板读取支付截图 → 本机 Vision OCR → 生成待确认账单（供快捷指令自动化调用）
    private func loadClipboardImage() async {
        guard !isLoading else { return }
        guard let image = UIPasteboard.general.image else {
            mode = .ocr
            errorText = "剪贴板里没有图片。先运行快捷指令「截屏 → 拷贝到剪贴板 → 打开 xiaoman://scan?clipboard=1」，或在相册里手动选一张支付截图。"
            return
        }
        isLoading = true
        errorText = nil
        records = []; sourceText = ""
        defer { isLoading = false }
        let lines = await ReceiptOCRService.recognizeText(in: image)
        let recs = ReceiptTextParser.parse(lines: lines, dateKey: DateKey.todayKey())
        if recs.isEmpty {
            errorText = "剪贴板图片里没有识别到金额，换一张更清晰的支付成功截图或小票试试"
        } else {
            apply(recs, source: .wechat, label: "剪贴板截图识别 · 共找到 \(recs.count) 个金额候选")
        }
    }
}