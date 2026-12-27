import SwiftUI
import PhotosUI
import UIKit

// MARK: - v7.0 报销与票据档案 2.0

struct InvoiceVaultV7View: View {
    @Environment(LedgerStore.self) private var store
    @State private var archive = InvoiceStoredStateV7()
    @State private var text = ""
    @State private var parsed: InvoiceParseV7?
    @State private var pickedItem: PhotosPickerItem?
    @State private var imageData: Data?
    @State private var isOCR = false
    @State private var errorText: String?
    @State private var filter: ReimburseStatusV7? = nil
    @State private var selectedForBatch: Set<String> = []
    @State private var batchTitle = ""
    @State private var batchOwner = "我"
    @State private var batchProject = ""
    @State private var batchNote = ""
    @State private var pdfURL: URL?
    @State private var showPDFShare = false

    private let sampleInvoice = """
    电子发票（普通发票）
    发票号码：26122700012345678901
    开票日期：2026年12月21日
    销售方：广州晨光办公用品有限公司
    纳税人识别号：91440101MA5ABCDE12
    商品名称 数量 单价 金额
    中性笔 2盒 15.00 30.00
    文件夹 1个 12.00 12.00
    税额 4.86
    价税合计（小写）¥46.86
    """

    private let sampleReceipt = """
    瑞幸咖啡（天河店）
    2026-12-22 09:12
    生椰拿铁 x1 18.00
    合计 18.00
    """

    private var summary: ReimburseSummaryV7 { InvoiceV7.summary(invoices: archive.invoices, batches: archive.batches) }

    private var filteredInvoices: [InvoiceArchiveV7] {
        let list = filter == nil ? archive.invoices : archive.invoices.filter { $0.status == filter }
        return list.sorted { $0.createdAt > $1.createdAt }
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("票据档案 2.0")
                    V7Intro(emoji: "🧾", title: "报销与票据档案 2.0",
                            message: "相册 OCR 或粘贴发票 / 小票文本，自动识别发票号、税号、税额，重复票据自动拦截；选多张生成报销单 PDF，进度跟到到账。",
                            gradientIndex: 1)
                    inputCard
                    if let parsed { parsedCard(parsed) }
                    summaryCard
                    if !archive.invoices.isEmpty { invoiceListCard; batchBuilderCard }
                    if !archive.batches.isEmpty { batchListCard }
                    tipCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            archive = InvoiceV7.loadState()
        }
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            Task { await runOCR(item) }
        }
        .sheet(isPresented: $showPDFShare) {
            if let pdfURL { ActivityViewV7(items: [pdfURL]) }
        }
    }

    private var inputCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "① 放入发票 / 小票", trailingText: isOCR ? "OCR 识别中…" : "本机 Vision OCR")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        PhotosPicker(selection: $pickedItem, matching: .images) {
                            chipLabel(isOCR ? "识别中…" : "相册选图 OCR", emoji: "🖼️", tint: XMColor.blue)
                        }
                        .buttonStyle(.plain)
                        .disabled(isOCR)
                        V7ActionChip(title: "粘贴文本", emoji: "📋", tint: XMColor.teal) {
                            if let s = UIPasteboard.general.string, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                text = s
                                parsed = nil
                                errorText = nil
                            } else {
                                errorText = "剪贴板里没有文本，复制发票文字后再试。"
                            }
                        }
                        V7ActionChip(title: "示例发票", emoji: "🧮", tint: XMColor.purple) {
                            text = sampleInvoice
                            imageData = nil
                            parsed = nil
                            errorText = nil
                        }
                        V7ActionChip(title: "示例小票", emoji: "🧾", tint: XMColor.orange) {
                            text = sampleReceipt
                            imageData = nil
                            parsed = nil
                            errorText = nil
                        }
                    }
                }
                V7TextEditor(placeholder: "粘贴电子发票 / 小票文字，或点上方相册 OCR…", text: $text, minHeight: 130)
                if let imageData, let img = UIImage(data: imageData) {
                    HStack(spacing: 8) {
                        Image(uiImage: img).resizable().scaledToFill().frame(width: 54, height: 54).clipShape(RoundedRectangle(cornerRadius: 12))
                        Text("已附带票据原图，归档时会一起保存在本机")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(XMColor.textSecondary)
                        Spacer(minLength: 0)
                    }
                }
                if let errorText {
                    Text(errorText)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(XMColor.orange)
                }
                GlassPrimaryButton("解析票据并查重", systemImage: "doc.text.magnifyingglass", isEnabled: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isOCR) {
                    let p = InvoiceV7.parse(text: text, data: store.data, existing: archive.invoices)
                    parsed = p
                    errorText = p.amount <= 0 ? "没有识别到金额，检查是否包含「价税合计 / 实付 / 合计」。" : nil
                    if p.duplicateOf != nil {
                        Haptics.soft()
                    } else if p.amount > 0 {
                        Haptics.success()
                    }
                }
            }
        }
    }

    private func parsedCard(_ p: InvoiceParseV7) -> some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "② 核对与归档", trailingText: "置信度 \(p.confidence)%")
                HStack(spacing: 8) {
                    V6MetricBox(title: "金额", value: Money.symbol(p.amount), tint: XMColor.blue, caption: p.isInvoice ? "价税合计" : "小票合计")
                    V6MetricBox(title: "税额", value: Money.symbol(p.tax), tint: XMColor.orange, caption: String(format: "税率约 %.1f%%", p.taxRate * 100))
                    V6MetricBox(title: "识别类型", value: p.isInvoice ? "发票" : "小票", tint: p.isInvoice ? XMColor.purple : XMColor.teal, caption: "\(p.confidence)% 可信")
                }
                V7Row(title: "商户 / 销售方", value: p.merchant.isEmpty ? "未识别" : p.merchant)
                V7Row(title: "日期", value: p.dateKey)
                V7Row(title: "发票号码", value: p.invoiceNumber.isEmpty ? "未识别" : p.invoiceNumber)
                V7Row(title: "纳税人识别号 / 税号", value: p.merchantTaxId.isEmpty ? "未识别" : p.merchantTaxId)
                if let dup = p.duplicateOf {
                    V6InfoBanner(icon: "🛑", title: "检测到重复票据",
                                 message: "与已归档票据（ID \(dup)）发票号或税号 + 金额相同，已拦截，不会重复报销。",
                                 color: XMColor.red)
                }
                ForEach(Array(p.warnings.enumerated()), id: \.offset) { _, w in
                    Text("• \(w)").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.orange)
                }
                GlassPrimaryButton(p.duplicateOf == nil ? "归档这张票据" : "重复票据不可归档",
                                   systemImage: "tray.and.arrow.down.fill",
                                   isEnabled: p.amount > 0.005 && p.duplicateOf == nil) {
                    var fileName: String?
                    if let imageData { fileName = InvoiceV7.saveImage(imageData) }
                    guard let inv = InvoiceV7.makeArchive(from: p, fileName: fileName) else { return }
                    archive.invoices.insert(inv, at: 0)
                    InvoiceV7.saveState(archive)
                    parsed = nil
                    text = ""
                    imageData = nil
                    Haptics.success()
                    store.showToast("票据已归档，可在下方生成报销单", style: .success)
                }
            }
        }
    }

    private var summaryCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "票据总览", trailingText: "本机档案 \(archive.invoices.count) 张")
                HStack(spacing: 8) {
                    V6MetricBox(title: "票据总额", value: Money.symbol(summary.totalAmount), tint: XMColor.blue, caption: "\(summary.totalCount) 张")
                    V6MetricBox(title: "待报销", value: Money.symbol(summary.pendingAmount), tint: XMColor.orange, caption: "\(summary.pendingCount) 张")
                    V6MetricBox(title: "已到账", value: Money.symbol(summary.reimbursedAmount), tint: XMColor.green, caption: "已核销")
                }
                V6InfoBanner(icon: summary.totalCount == 0 ? "🧾" : "📚", title: summary.totalCount == 0 ? "还没有归档票据" : "票据档案已建立",
                             message: summary.summaryText, color: XMColor.blue)
                if archive.batches.isEmpty && archive.invoices.isEmpty {
                    V7EmptyState(emoji: "🖼️", title: "先归档第一张票据", message: "上面点「示例发票」→ 解析并查重 → 归档，立刻体验完整报销流程。")
                }
            }
        }
    }

    private var invoiceListCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "已归档票据", trailingText: "点右上角状态筛选")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        V6ChipButton(title: "全部", emoji: "🗂️", isSelected: filter == nil, tint: XMColor.blue) { filter = nil }
                        ForEach([ReimburseStatusV7.draft, .submitted, .approved, .reimbursed], id: \.rawValue) { s in
                            V6ChipButton(title: s.title, emoji: s.emoji, isSelected: filter == s, tint: statusColor(s)) { filter = s }
                        }
                    }
                }
                if filteredInvoices.isEmpty {
                    V7EmptyState(emoji: "📭", title: "这个状态下没有票据", message: "切换筛选或先归档一张票据。")
                } else {
                    ForEach(filteredInvoices) { inv in
                        invoiceRow(inv)
                    }
                }
            }
        }
    }

    private func invoiceRow(_ inv: InvoiceArchiveV7) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                invoiceThumb(inv)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(inv.title.isEmpty ? "票据" : inv.title)
                            .font(XMFont.rounded(13.5, weight: .bold))
                            .foregroundStyle(XMColor.textPrimary)
                            .lineLimit(1)
                        V6Tag(text: inv.status.title, color: statusColor(inv.status), emoji: inv.status.emoji)
                    }
                    Text("\(inv.dateKey) · \(inv.note) · \(Money.symbol(inv.amount))")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(XMColor.textSecondary)
                    if !inv.invoiceNumber.isEmpty {
                        Text("票号 \(inv.invoiceNumber)").font(.system(size: 10.8, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                    }
                    if !inv.merchantTaxId.isEmpty {
                        Text("税号 \(inv.merchantTaxId) · 税额 \(Money.symbol(inv.tax))").font(.system(size: 10.8, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                    }
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                if inv.batchId == nil && inv.status == .draft {
                    V7ActionChip(title: selectedForBatch.contains(inv.id) ? "已选入报销单" : "加入报销单",
                                 emoji: selectedForBatch.contains(inv.id) ? "☑️" : "⬜️", tint: XMColor.blue) {
                        if selectedForBatch.contains(inv.id) { selectedForBatch.remove(inv.id) } else { selectedForBatch.insert(inv.id) }
                    }
                } else if inv.batchId != nil {
                    V6Tag(text: "已归入报销单", color: XMColor.teal, emoji: "📎")
                }
                if inv.batchId == nil {
                    V7ActionChip(title: inv.status == .reimbursed ? "已到账" : "推进状态", emoji: inv.status.emoji, tint: statusColor(inv.status)) {
                        advanceInvoice(inv.id)
                    }
                    .disabled(inv.status == .reimbursed)
                }
                Spacer(minLength: 0)
                Button {
                    removeInvoice(inv.id)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(XMColor.red.opacity(0.8))
                        .padding(8)
                        .background(XMColor.red.opacity(0.10), in: Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(11)
        .background(Color.white.opacity(0.44), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.66), lineWidth: 0.7))
    }

    @ViewBuilder
    private func invoiceThumb(_ inv: InvoiceArchiveV7) -> some View {
        if let fileName = inv.fileName, let img = UIImage(contentsOfFile: InvoiceV7.imageURL(fileName: fileName).path) {
            Image(uiImage: img).resizable().scaledToFill().frame(width: 46, height: 46).clipShape(RoundedRectangle(cornerRadius: 12))
        } else {
            Text(inv.note.contains("发票") ? "🧮" : "🧾")
                .font(.system(size: 22))
                .frame(width: 46, height: 46)
                .background(XMColor.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var batchBuilderCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "生成报销单", trailingText: "已选 \(selectedForBatch.count) 张")
                HStack(spacing: 8) {
                    batchField("报销单标题（默认自动）", text: $batchTitle)
                    batchField("报销人", text: $batchOwner)
                }
                HStack(spacing: 8) {
                    batchField("项目 / 用途（可空）", text: $batchProject)
                    batchField("备注（可空）", text: $batchNote)
                }
                let selectedTotal = archive.invoices.filter { selectedForBatch.contains($0.id) }.reduce(0) { $0 + $1.amount }
                if selectedForBatch.isEmpty {
                    Text("先在上方票据列表点「加入报销单」，可多选一起生成 PDF。")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                } else {
                    Text("已选 \(selectedForBatch.count) 张，合计 \(Money.symbol(selectedTotal))")
                        .font(XMFont.rounded(13, weight: .bold))
                        .foregroundStyle(XMColor.blue)
                }
                GlassPrimaryButton(selectedForBatch.isEmpty ? "请先选择票据" : "生成报销单（\(selectedForBatch.count) 张）",
                                   systemImage: "doc.badge.plus",
                                   isEnabled: !selectedForBatch.isEmpty) {
                    createBatch()
                }
            }
        }
    }

    private func batchField(_ placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(XMColor.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.72), lineWidth: 0.8))
    }

    private var batchListCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "报销进度", trailingText: "\(archive.batches.count) 张报销单")
                ForEach(archive.batches.sorted { $0.createdAt > $1.createdAt }) { batch in
                    let invs = archive.invoices.filter { batch.invoiceIds.contains($0.id) }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Text(batch.title)
                                .font(XMFont.rounded(14, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                                .lineLimit(1)
                            V6Tag(text: batch.status.title, color: statusColor(batch.status), emoji: batch.status.emoji)
                            Spacer(minLength: 0)
                            Text(Money.symbol(batch.amount))
                                .font(XMFont.amount(14, weight: .heavy))
                                .foregroundStyle(XMColor.blue)
                        }
                        Text("\(batch.owner) · \(batch.project.isEmpty ? "未填项目" : batch.project) · \(invs.count) 张票据")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(XMColor.textSecondary)
                        if !batch.note.isEmpty {
                            Text(batch.note).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                        }
                        if let paid = batch.paidAt {
                            Text("到账时间：\(DateKey.key(from: paid))").font(.system(size: 11.2, weight: .semibold)).foregroundStyle(XMColor.green)
                        }
                        HStack(spacing: 8) {
                            if batch.status != .reimbursed {
                                V7ActionChip(title: "推进到「\(batch.status.next.title)」", emoji: batch.status.next.emoji, tint: statusColor(batch.status.next)) {
                                    advanceBatch(batch.id)
                                }
                            }
                            V7ActionChip(title: "导出 PDF 报销单", emoji: "📄", tint: XMColor.purple) {
                                exportPDF(batch: batch, invoices: invs)
                            }
                        }
                    }
                    .padding(11)
                    .background(Color.white.opacity(0.44), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.66), lineWidth: 0.7))
                }
            }
        }
    }

    private var tipCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "票据档案 2.0 说明")
                V7TipRow(index: "1", text: "重复判定：发票号码相同直接拦截；没有发票号时，用纳税人识别号 + 金额 + 日期近似查重。")
                V7TipRow(index: "2", text: "票据原图与归档数据只存本机沙盒，不上传；删除票据不会自动删除相册原图。")
                V7TipRow(index: "3", text: "报销单 PDF 会列出每张票据的日期、金额、发票号、税号与当前状态，可直接分享给财务。")
                V7TipRow(index: "4", text: "推进报销单状态时，关联票据会同步推进到「已到账」，确认钱真的到账后再点最后一步。")
            }
        }
    }

    private func chipLabel(_ title: String, emoji: String, tint: Color) -> some View {
        HStack(spacing: 4) {
            Text(emoji).font(.system(size: 13))
            Text(title).font(XMFont.rounded(12.5, weight: .bold)).foregroundStyle(tint).lineLimit(1)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(tint.opacity(0.12), in: Capsule())
        .overlay(Capsule().strokeBorder(tint.opacity(0.22), lineWidth: 0.8))
    }

    private func statusColor(_ s: ReimburseStatusV7) -> Color {
        switch s {
        case .draft: return XMColor.blue
        case .submitted: return XMColor.orange
        case .approved: return XMColor.purple
        case .reimbursed: return XMColor.green
        }
    }

    private func advanceInvoice(_ id: String) {
        guard let idx = archive.invoices.firstIndex(where: { $0.id == id }) else { return }
        let next = InvoiceV7.advance(status: archive.invoices[idx].status)
        archive.invoices[idx].status = next.status
        archive.invoices[idx].paidAt = next.paidAt
        InvoiceV7.saveState(archive)
        Haptics.soft()
    }

    private func removeInvoice(_ id: String) {
        archive.invoices.removeAll { $0.id == id }
        selectedForBatch.remove(id)
        for i in archive.batches.indices {
            archive.batches[i].invoiceIds.removeAll { $0 == id }
        }
        archive.batches.removeAll { $0.invoiceIds.isEmpty }
        InvoiceV7.saveState(archive)
        store.showToast("已从档案移除票据", style: .info)
    }

    private func createBatch() {
        let picked = archive.invoices.filter { selectedForBatch.contains($0.id) }
        guard var batch = InvoiceV7.makeBatch(title: batchTitle, owner: batchOwner, project: batchProject,
                                              invoices: picked, note: batchNote) else {
            store.showToast("没有可用的未归档票据", style: .info)
            return
        }
        batch.invoiceIds = picked.map { $0.id }
        archive.batches.insert(batch, at: 0)
        for id in picked.map({ $0.id }) {
            if let idx = archive.invoices.firstIndex(where: { $0.id == id }) { archive.invoices[idx].batchId = batch.id }
        }
        selectedForBatch = []
        batchTitle = ""
        batchProject = ""
        batchNote = ""
        InvoiceV7.saveState(archive)
        Haptics.success()
        store.showToast("报销单已生成，可继续推进进度或导出 PDF", style: .success)
    }

    private func advanceBatch(_ id: String) {
        guard let idx = archive.batches.firstIndex(where: { $0.id == id }) else { return }
        let next = InvoiceV7.advance(status: archive.batches[idx].status)
        archive.batches[idx].status = next.status
        if let s = next.submittedAt { archive.batches[idx].submittedAt = s }
        if let a = next.approvedAt { archive.batches[idx].approvedAt = a }
        if let p = next.paidAt { archive.batches[idx].paidAt = p }
        for invId in archive.batches[idx].invoiceIds {
            if let i = archive.invoices.firstIndex(where: { $0.id == invId }) {
                archive.invoices[i].status = next.status
                if let p = next.paidAt { archive.invoices[i].paidAt = p }
            }
        }
        InvoiceV7.saveState(archive)
        Haptics.soft()
        if next.status == .reimbursed { store.showToast("报销已标记为到账 💰", style: .success) }
    }

    private func exportPDF(batch: ReimburseBatchV7, invoices: [InvoiceArchiveV7]) {
        let report = InvoiceV7.report(for: batch, invoices: invoices)
        let data = InvoiceV7.renderPDF(report)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("报销单-\(batch.id).pdf")
        do {
            try data.write(to: url, options: .atomic)
            pdfURL = url
            showPDFShare = true
            Haptics.success()
        } catch {
            store.showToast("PDF 生成失败：\(error.localizedDescription)", style: .warning)
        }
    }

    @MainActor
    private func runOCR(_ item: PhotosPickerItem) async {
        isOCR = true
        errorText = nil
        defer {
            isOCR = false
            pickedItem = nil
        }
        do {
            guard let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                errorText = "读取图片失败，换一张更清晰的票据照片。"
                return
            }
            imageData = data
            let lines = await ReceiptOCRService.recognizeText(in: image)
            if lines.isEmpty {
                errorText = "图片里没有识别到文字，请正对票据拍清楚，或直接粘贴文本。"
                return
            }
            text = lines.joined(separator: "\n")
            let p = InvoiceV7.parse(text: text, data: store.data, existing: archive.invoices)
            parsed = p
        } catch {
            errorText = "读取图片出错：\(error.localizedDescription)"
        }
    }
}

// MARK: - v7.0 12 个月预测与压力测试 2.0

struct ForecastV7View: View {
    @Environment(LedgerStore.self) private var store
    @State private var selectedScenarioId = "base"

    private var investmentsValue: Double {
        store.investments.reduce(0) { $0 + InvestmentEngine.marketValue($1) }
    }

    private var debtsRemaining: Double {
        store.debts.filter { $0.direction == .borrow && !$0.settled }.reduce(0) { $0 + $1.remaining }
    }

    private var report: ForecastReportV7 {
        ForecastV7.makeReport(data: store.data, investmentsValue: investmentsValue, debtsRemaining: debtsRemaining)
    }

    private var selectedScenario: StressScenarioV7 {
        report.scenarios.first(where: { $0.id == selectedScenarioId }) ?? report.scenarios[0]
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("12 个月预测")
                    V7Intro(emoji: "🔮", title: "预测与压力测试 2.0",
                            message: "按最近 3 个月收支滚动推算未来 12 个月现金流；模拟收入中断、大额支出、利率变化，给出财务健康分与 FIRE 进度。",
                            gradientIndex: 3)
                    overviewCard
                    scenarioPicker
                    scenarioCard(selectedScenario)
                    healthCard
                    fireCard
                    monthListCard(selectedScenario)
                    tipCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var overviewCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "基准现金流", trailingText: "未来 12 个月")
                HStack(spacing: 8) {
                    V6MetricBox(title: "当前可用余额", value: Money.symbol(report.startingBalance), tint: XMColor.blue, caption: "可花账户合计")
                    V6MetricBox(title: "年末预计余额", value: Money.symbol(report.months.last?.endingBalance ?? 0), tint: XMColor.teal, caption: "基准情景")
                    V6MetricBox(title: "健康分", value: "\(report.health.score) \(report.health.grade)", tint: report.health.score >= 80 ? XMColor.green : XMColor.orange, caption: "综合评级")
                }
                Text(report.summary)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                V6InfoBanner(icon: "🧭", title: "最坏情景覆盖 \(String(format: "%.1f", worstMonths)) 个月",
                             message: "若连续 12 个月没有收入，现有余额最多覆盖 \(String(format: "%.1f", worstMonths)) 个月当前支出；应急金建议至少 3–6 个月。",
                             color: worstMonths >= 3 ? XMColor.green : XMColor.orange)
                V7ShareButton(title: "分享预测摘要", emoji: "📤", text: shareText)
            }
        }
    }

    private var worstMonths: Double {
        let avgExpense = report.months.first?.expense ?? 0
        guard avgExpense > 0.005 else { return 99 }
        return max(0, report.startingBalance / avgExpense)
    }

    private var scenarioPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(report.scenarios) { s in
                    V6ChipButton(title: s.title, emoji: s.emoji, isSelected: selectedScenarioId == s.id, tint: s.isBase ? XMColor.blue : (s.healthScore >= 70 ? XMColor.teal : XMColor.orange)) {
                        selectedScenarioId = s.id
                        Haptics.tap()
                    }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func scenarioCard(_ s: StressScenarioV7) -> some View {
        V7Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "\(s.emoji) \(s.title)", trailingText: "压力评分 \(s.healthScore)")
                Text(s.detail)
                    .font(.system(size: 12.2, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    V6MetricBox(title: "最低余额", value: Money.symbol(s.minBalance), tint: s.minBalance >= 0 ? XMColor.green : XMColor.red, caption: s.worstYM)
                    V6MetricBox(title: "年末余额", value: Money.symbol(s.endBalance), tint: s.endBalance >= 0 ? XMColor.teal : XMColor.red, caption: "第 12 个月")
                    V6MetricBox(title: "基准年末差", value: Money.symbol(s.endBalance - (report.months.last?.endingBalance ?? 0)), tint: XMColor.orange, caption: "对比基准")
                }
                balanceChart(s.months)
                V6InfoBanner(icon: s.minBalance < 0 ? "🚨" : "✅", title: s.minBalance < 0 ? "现金流会转负" : "现金流保持为正",
                             message: s.verdict, color: s.minBalance < 0 ? XMColor.orange : XMColor.green)
            }
        }
    }

    private func balanceChart(_ months: [ForecastMonthV7]) -> some View {
        let values = months.map { $0.endingBalance }
        let minV = min(0, values.min() ?? 0)
        let maxV = max(1, values.max() ?? 1)
        let span = max(1, maxV - minV)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(months) { m in
                    let ratio = CGFloat((m.endingBalance - minV) / span)
                    VStack(spacing: 3) {
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(m.endingBalance < 0 ? XMColor.red.opacity(0.65) : XMColor.blue.opacity(0.72))
                            .frame(height: max(5, ratio * 86))
                        Text(String(m.ym.suffix(2)))
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(XMColor.textTertiary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 108, alignment: .bottom)
            Text("柱高 = 每月末预计余额（红色表示转负）")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(XMColor.textTertiary)
        }
        .padding(10)
        .background(Color.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var healthCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "财务健康体检", trailingText: "\(report.health.score) 分 · \(report.health.grade) 级")
                V6InfoBanner(icon: "🩺", title: "体检结论", message: report.health.summary,
                             color: report.health.score >= 80 ? XMColor.green : (report.health.score >= 60 ? XMColor.orange : XMColor.red))
                ForEach(report.health.items) { item in
                    V6ProgressRow(title: "\(item.emoji) \(item.title)", leading: "\(item.score)/\(item.maxScore)", trailing: item.detail,
                                  progress: Double(item.score) / Double(max(1, item.maxScore)),
                                  tint: item.score >= item.maxScore * 3 / 4 ? XMColor.green : XMColor.orange)
                }
            }
        }
    }

    private var fireCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "FIRE 进度", trailingText: "年支出 × 25")
                HStack(spacing: 8) {
                    V6MetricBox(title: "FIRE 目标", value: Money.symbol(report.fire.fireNumber), tint: XMColor.blue)
                    V6MetricBox(title: "当前资产", value: Money.symbol(report.fire.currentAssets), tint: XMColor.teal, caption: "余额 + 投资")
                    V6MetricBox(title: "月均结余", value: Money.symbol(report.fire.monthlySurplus), tint: report.fire.monthlySurplus > 0 ? XMColor.green : XMColor.red)
                }
                ProgressBar(progress: report.fire.progress, tint: XMColor.blue, height: 9)
                Text(report.fire.title)
                    .font(XMFont.rounded(14, weight: .heavy))
                    .foregroundStyle(XMColor.blue)
                Text(report.fire.detail)
                    .font(.system(size: 12.2, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func monthListCard(_ s: StressScenarioV7) -> some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "逐月明细", trailingText: s.title)
                ForEach(s.months) { m in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(m.ym).font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            if m.event != "常规月份" {
                                V6Tag(text: m.event, color: m.event.contains("中断") ? XMColor.red : XMColor.orange)
                            }
                            Spacer()
                            Text("余额 " + Money.symbol(m.endingBalance))
                                .font(XMFont.amount(13, weight: .bold))
                                .foregroundStyle(m.endingBalance < 0 ? XMColor.red : XMColor.blue)
                        }
                        HStack(spacing: 10) {
                            Text("收入 \(Money.symbol(m.income))").font(.system(size: 11.2, weight: .medium)).foregroundStyle(XMColor.green)
                            Text("支出 \(Money.symbol(m.expense))").font(.system(size: 11.2, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                            Spacer()
                            Text((m.net >= 0 ? "+" : "") + Money.symbol(m.net)).font(.system(size: 11.5, weight: .bold)).foregroundStyle(m.net >= 0 ? XMColor.green : XMColor.red)
                        }
                    }
                    .padding(10)
                    .background(Color.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                }
            }
        }
    }

    private var tipCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "预测口径说明")
                V7TipRow(index: "1", text: "基准收入 / 支出取最近 3 个月平均值，并与本月、固定周期支出取较大值，分期月供另外计入。")
                V7TipRow(index: "2", text: "收入中断情景假设未来 12 个月新增收入为 0；大额支出情景在第 3 个月叠加 8000 元；利率情景按借入负债 +2% 年化估算。")
                V7TipRow(index: "3", text: "FIRE 目标按年支出 × 25 估算，假设年化 5% 收益，仅做规划参考，不构成投资建议。")
            }
        }
    }

    private var shareText: String {
        let s = selectedScenario
        return """
        🔮 Ledger 12 个月预测
        \(report.summary)
        财务健康分：\(report.health.score)（\(report.health.grade)）
        \(report.fire.title) · \(report.fire.detail)
        当前情景：\(s.title) — 最低余额 \(Money.symbol(s.minBalance))，年末 \(Money.symbol(s.endBalance))，压力评分 \(s.healthScore)
        — 由 Ledger 本地估算，不构成投资建议
        """
    }
}