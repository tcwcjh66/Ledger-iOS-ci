import SwiftUI
import PhotosUI
import UIKit

// MARK: - v6.0 智能收单 4.0：相册 OCR / 粘贴文本 → 小票与电子发票解析 → 多商品拆行 → 一键入账

struct ReceiptScanV6View: View {
    @Environment(LedgerStore.self) private var store
    @State private var text = ""
    @State private var parsed: ReceiptParsedV6?
    @State private var pickedItem: PhotosPickerItem?
    @State private var isOCR = false
    @State private var errorText: String?
    @State private var splitMode = true
    @State private var accountId = ""
    @State private var processedNote: String?

    private let sampleReceipt = """
    永辉超市（天河店）
    2026-12-20 18:32
    1. 纯牛奶 2 12.80 25.60
    2. 吐司面包 8.50
    3. 红富士苹果 6.00
    优惠 -3.00
    合计 37.10
    发票号码 88441209
    """

    private let sampleInvoice = """
    电子发票（普通发票）
    发票号码：26122000012345678901
    开票日期：2026年12月21日
    销售方：广州晨光办公用品有限公司
    商品名称 数量 单价 金额
    中性笔 2盒 15.00 30.00
    文件夹 1个 12.00 12.00
    税额 4.86
    价税合计（小写）¥46.86
    """

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("智能收单 4.0")
                    introCard
                    inputCard
                    if let parsed { resultCard(parsed) } else { emptyCard }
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
            if accountId.isEmpty {
                accountId = store.data.settings.lastAccountId ?? store.spendableAccounts.first?.id ?? ""
                if store.spendableAccounts.first(where: { $0.id == accountId }) == nil {
                    accountId = store.spendableAccounts.first?.id ?? ""
                }
            }
        }
        .onChange(of: text) { _, _ in
            processedNote = nil
        }
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            Task { await runOCR(item) }
        }
    }

    private var introCard: some View {
        HStack(spacing: 12) {
            MascotOrb(emoji: "🧾", size: 48, gradientIndex: 0)
            VStack(alignment: .leading, spacing: 3) {
                Text("小票 / 电子发票，一次读明白")
                    .font(XMFont.rounded(15, weight: .bold))
                    .foregroundStyle(XMColor.textPrimary)
                Text("本机 Vision OCR · 多商品拆行 · 优惠退款识别 · 拆成多笔入账")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .glassCard(radius: 24)
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "① 放入小票 / 发票", trailingText: isOCR ? "识别中…" : "离线 OCR")
            HStack(spacing: 8) {
                PhotosPicker(selection: $pickedItem, matching: .images) {
                    actionChip(title: isOCR ? "识别中…" : "相册选图 OCR", emoji: "🖼️", tint: XMColor.blue)
                }
                .buttonStyle(.plain)
                .disabled(isOCR)
                Button {
                    if let s = UIPasteboard.general.string, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        text = s
                        parseNow()
                    } else {
                        errorText = "剪贴板里没有文本，先复制小票文本或银行卡账单。"
                    }
                } label: {
                    actionChip(title: "粘贴文本", emoji: "📋", tint: XMColor.teal)
                }
                .buttonStyle(.plain)
                Button {
                    text = sampleReceipt
                    parseNow()
                } label: {
                    actionChip(title: "示例小票", emoji: "✨", tint: XMColor.orange)
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                Button {
                    text = sampleInvoice
                    parseNow()
                } label: {
                    actionChip(title: "示例电子发票", emoji: "🧮", tint: XMColor.purple)
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            }
            TextEditor(text: $text)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(XMColor.textPrimary)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 130)
                .padding(8)
                .background(Color.white.opacity(0.56), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.72), lineWidth: 0.8))
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("把小票 / 发票文字粘贴到这里，或点上方相册 OCR…")
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(XMColor.textTertiary)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                }
            if let errorText {
                Text(errorText)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(XMColor.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            GlassPrimaryButton("识别并解析", systemImage: "sparkles.magnifyingglass", isEnabled: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                parseNow()
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func resultCard(_ p: ReceiptParsedV6) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "② 核对解析结果", trailingText: "置信度 \(Int((p.confidence * 100).rounded()))%")
            HStack(spacing: 8) {
                V6MetricBox(title: "实付金额", value: Money.symbol(p.total), tint: XMColor.blue)
                V6MetricBox(title: "优惠", value: Money.symbol(p.discount), tint: XMColor.orange)
                V6MetricBox(title: "退款", value: Money.symbol(p.refund), tint: XMColor.red)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    V6Tag(text: p.isInvoice ? "电子发票" : "消费小票", color: p.isInvoice ? XMColor.purple : XMColor.blue, emoji: p.isInvoice ? "🧮" : "🧾")
                    if p.hasDiscount { V6Tag(text: "含优惠", color: XMColor.orange, emoji: "🏷️") }
                    if p.hasRefund { V6Tag(text: "含退款", color: XMColor.red, emoji: "↩️") }
                    V6Tag(text: "\(p.items.filter { !$0.isDiscount && !$0.isRefund }.count) 件商品", color: XMColor.teal)
                }
                infoRow("商户 / 销售方", p.merchant)
                infoRow("日期", p.dateKey)
                if let inv = p.invoiceNumber { infoRow("发票号码", inv) }
                if let tax = p.tax { infoRow("税额", Money.symbol(tax)) }
                infoRow("净入账金额", Money.symbol(p.netTotal))
            }
            if !p.items.isEmpty {
                Divider().opacity(0.35)
                ForEach(p.items) { item in
                    HStack(spacing: 8) {
                        Text(item.isDiscount ? "🏷️" : (item.isRefund ? "↩️" : "🛍️"))
                            .font(.system(size: 15))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.name.isEmpty ? "商品" : item.name)
                                .font(XMFont.rounded(13.5, weight: .semibold))
                                .foregroundStyle(XMColor.textPrimary)
                                .lineLimit(1)
                            if item.quantity > 1.01 {
                                Text("数量 ×\(String(format: "%.0f", item.quantity))")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(XMColor.textTertiary)
                            }
                        }
                        Spacer()
                        Text((item.isDiscount || item.isRefund ? "−" : "") + Money.symbol(item.amount))
                            .font(XMFont.amount(13.5, weight: .bold))
                            .foregroundStyle(item.isDiscount || item.isRefund ? XMColor.orange : XMColor.textPrimary)
                    }
                }
            }
            if !p.warnings.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(p.warnings.enumerated()), id: \.offset) { _, w in
                        Text("• \(w)")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(XMColor.orange)
                    }
                }
            }
            Divider().opacity(0.35)
            Toggle(isOn: $splitMode) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("按商品拆成多笔入账")
                        .font(XMFont.rounded(14, weight: .bold))
                        .foregroundStyle(XMColor.textPrimary)
                    Text(splitMode ? "将生成 \(plannedDraftCount(p)) 笔，优惠按比例分摊" : "只记 1 笔整单，备注商户名")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                }
            }
            .tint(XMColor.blue)
            .disabled(p.items.filter { !$0.isDiscount && !$0.isRefund }.isEmpty)

            HStack(spacing: 10) {
                Text("入账账户")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(XMColor.textSecondary)
                Menu {
                    ForEach(store.spendableAccounts) { acc in
                        Button("\(acc.icon) \(acc.name)") { accountId = acc.id }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(accountLabel)
                            .font(XMFont.rounded(13, weight: .bold))
                            .foregroundStyle(XMColor.textPrimary)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(XMColor.textSecondary)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.65), in: Capsule())
                }
                Spacer()
            }

            if let note = processedNote {
                V6InfoBanner(icon: "✅", title: "已入账", message: note, color: XMColor.green)
            }
            GlassPrimaryButton(processedNote == nil ? "确认入账 \(splitMode ? plannedDraftCount(p) : 1) 笔" : "已入账",
                               systemImage: "checkmark.circle.fill",
                               isEnabled: p.netTotal > 0.005 && !accountId.isEmpty && processedNote == nil) {
                commit(p)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var emptyCard: some View {
        V6InfoBanner(icon: "🧾", title: "等待小票内容",
                     message: "粘贴小票文字、从相册选图 OCR，或点「示例小票 / 示例电子发票」快速体验解析与多商品拆行。",
                     color: XMColor.blue)
    }

    private var tipCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "收单 4.0 小贴士")
            tipRow("1", "电子发票会优先读取「价税合计 / 实付 / 合计」作为入账金额，发票号码单独保存到备注。")
            tipRow("2", "商品行支持「1. 纯牛奶 2 12.80 25.60」「商品名 x2 12.00」等常见格式。")
            tipRow("3", "优惠 / 折扣 / 满减按商品金额比例分摊，拆完合计严格等于实付，不会多出一分钱。")
            tipRow("4", "相册 OCR 全部在本机 Vision 完成，图片与文字都不上传。")
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 22)
    }

    private func tipRow(_ idx: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(idx)
                .font(XMFont.rounded(11.5, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(XMColor.blue.opacity(0.85), in: Circle())
            Text(body)
                .font(.system(size: 12.2, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
            Spacer()
            Text(value)
                .font(XMFont.rounded(13, weight: .semibold))
                .foregroundStyle(XMColor.textPrimary)
                .lineLimit(1)
        }
    }

    private func actionChip(title: String, emoji: String, tint: Color) -> some View {
        HStack(spacing: 4) {
            Text(emoji).font(.system(size: 13))
            Text(title)
                .font(XMFont.rounded(12.5, weight: .bold))
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(tint.opacity(0.12), in: Capsule())
        .overlay(Capsule().strokeBorder(tint.opacity(0.22), lineWidth: 0.8))
    }

    private var accountLabel: String {
        guard let acc = store.spendableAccounts.first(where: { $0.id == accountId }) else { return "选择账户" }
        return "\(acc.icon) \(acc.name)"
    }

    private func plannedDraftCount(_ p: ReceiptParsedV6) -> Int {
        let drafts = SmartReceiptV6.splitDrafts(p, accountId: accountId, categories: store.data.categories)
        return max(1, drafts.count)
    }

    private func parseNow() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            errorText = "请先粘贴小票文本，或用相册 OCR / 示例小票。"
            return
        }
        errorText = nil
        processedNote = nil
        let result = SmartReceiptV6.parse(text: trimmed, categories: store.data.categories, defaultDate: Date())
        parsed = result
        if result.total <= 0.005 {
            errorText = "没有识别到有效金额，检查一下是否包含「合计 / 实付 / 价税合计」和金额数字。"
        } else {
            Haptics.soft()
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
                errorText = "读取图片失败，换一张清晰的小票照片试试。"
                return
            }
            let lines = await ReceiptOCRService.recognizeText(in: image)
            if lines.isEmpty {
                errorText = "图片里没有识别到文字，请靠近一点拍清楚小票或直接粘贴文本。"
                return
            }
            text = lines.joined(separator: "\n")
            parseNow()
        } catch {
            errorText = "读取图片出错：\(error.localizedDescription)"
        }
    }

    private func commit(_ p: ReceiptParsedV6) {
        guard !accountId.isEmpty else {
            errorText = "请先选择一个入账账户。"
            return
        }
        let drafts: [TxDraft]
        if splitMode {
            drafts = SmartReceiptV6.splitDrafts(p, accountId: accountId, categories: store.data.categories)
        } else if let one = SmartReceiptV6.singleDraft(p, accountId: accountId, categories: store.data.categories) {
            drafts = [one]
        } else {
            drafts = []
        }
        guard !drafts.isEmpty else {
            errorText = "没有可入账的草稿，请检查金额。"
            return
        }
        let res = store.importTransactions(drafts)
        if res.added > 0 {
            Haptics.success()
            let skipText = res.skipped > 0 ? "，跳过 \(res.skipped) 笔重复" : ""
            let msg = "已入账 \(res.added) 笔，合计 \(Money.symbol(drafts.reduce(0) { $0 + $1.amount }))\(skipText)"
            processedNote = msg
            store.showToast(msg, style: .success)
        } else if res.skipped > 0 {
            processedNote = "这 \(res.skipped) 笔已经记过啦，已自动去重。"
            store.showToast("已自动跳过重复账单", style: .info)
        } else {
            errorText = "入账失败：账户不可用或金额为 0，请检查后再试。"
        }
    }
}