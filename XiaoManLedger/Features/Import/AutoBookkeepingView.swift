import SwiftUI
import PhotosUI
import UIKit

// MARK: - 自动记账 2.0：支付截图 / 剪贴板 / 银行短信 → 多笔结构化账单 → 去重入账

struct AutoBookkeepingView: View {
    @Environment(LedgerStore.self) private var store
    let autoClipboard: Bool

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var slips: [PaymentSlip] = []
    @State private var duplicateCount = 0
    @State private var isLoading = false
    @State private var progressText = ""
    @State private var errorText: String?
    @State private var didAutoClipboard = false
    @State private var showPasteBox = false
    @State private var pasteText = ""
    @State private var processedCount = 0

    init(autoClipboard: Bool = false) {
        self.autoClipboard = autoClipboard
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("自动记账 2.0")
                    heroCard
                    sourceCard
                    if showPasteBox { pasteCard }
                    if isLoading { loadingCard }
                    if let errorText { errorCard(errorText) }
                    if !slips.isEmpty { listCard; confirmCard }
                    tipsCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            Task {
                await processPhotos(items)
                pickerItems = []
            }
        }
        .onAppear {
            guard autoClipboard, !didAutoClipboard else { return }
            didAutoClipboard = true
            Task {
                try? await Task.sleep(nanoseconds: 300_000_000)
                await loadClipboard()
            }
        }
    }

    // MARK: 顶部

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Text("🧾").font(.system(size: 30))
                    .frame(width: 56, height: 56)
                    .background(.white.opacity(0.24), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("截图里的账单，小账替你抄好")
                        .font(XMFont.rounded(19, weight: .heavy)).foregroundStyle(.white)
                    Text("支持微信 / 支付宝 / 云闪付 / 银行短信，多笔凭证自动拆开")
                        .font(.system(size: 12.2, weight: .semibold)).foregroundStyle(.white.opacity(0.93))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                statPill("识别流水", "\(slips.count)")
                statPill("已去重", "\(duplicateCount)")
                statPill("累计处理", "\(processedCount)")
                Spacer(minLength: 0)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    private func statPill(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(XMFont.rounded(16, weight: .heavy)).foregroundStyle(.white)
            Text(title).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.82))
        }
        .padding(.horizontal, 11).padding(.vertical, 7)
        .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("选择凭证来源").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .images, photoLibrary: .shared()) {
                HStack(spacing: 8) {
                    Image(systemName: "photo.stack.fill")
                    Text("选择支付截图 / 小票（最多 10 张）")
                }
                .font(XMFont.rounded(15.5, weight: .semibold)).foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(XMColor.blue, in: Capsule())
            }
            .buttonStyle(.plain).disabled(isLoading)

            HStack(spacing: 10) {
                Button {
                    Task { await loadClipboard() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.on.clipboard.fill")
                        Text("读取剪贴板截图")
                    }
                    .font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(XMColor.teal)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(XMColor.teal.opacity(0.12), in: Capsule())
                    .overlay(Capsule().strokeBorder(XMColor.teal.opacity(0.35), lineWidth: 1))
                }
                .buttonStyle(.plain).disabled(isLoading)

                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { showPasteBox.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "text.alignleft")
                        Text("粘贴文本")
                    }
                    .font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(XMColor.blue)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(XMColor.blue.opacity(0.10), in: Capsule())
                    .overlay(Capsule().strokeBorder(XMColor.blue.opacity(0.3), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }

            NavigationLink(value: HubDestination.statementImport) {
                HStack(spacing: 8) {
                    Image(systemName: "tablecells")
                    Text("导入微信 / 支付宝官方账单 CSV（整月账单）")
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                }
                .font(XMFont.rounded(13.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(Color.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var pasteCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("粘贴支付短信 / 账单文本").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            TextEditor(text: $pasteText)
                .font(.system(size: 13.5)).foregroundStyle(XMColor.textPrimary)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 110)
                .padding(8)
                .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.75), lineWidth: 0.8))
                .overlay(alignment: .topLeading) {
                    if pasteText.isEmpty {
                        Text("例：您尾号1234的储蓄卡消费人民币28.50元，商户：瑞幸咖啡，时间：2026-12-27")
                            .font(.system(size: 12.5)).foregroundStyle(XMColor.textTertiary)
                            .padding(.horizontal, 14).padding(.vertical, 16).allowsHitTesting(false)
                    }
                }
            GlassPrimaryButton("识别文本里的账单", systemImage: "wand.and.stars", isEnabled: !pasteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                let parsed = PaymentSlipParser.parse(text: pasteText)
                consume(parsed, addProcessed: 1)
                if parsed.isEmpty { errorText = "没有识别到金额，请确认文本里包含「实付 / 合计 / 消费」等金额信息。" }
                pasteText = ""
            }
        }
        .padding(14).glassCard(radius: 24)
    }

    private var loadingCard: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text(progressText.isEmpty ? "正在本机识别图片文字…" : progressText)
                .font(.system(size: 13.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
    }

    private func errorCard(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(XMColor.orange)
            Text(text).font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 18)
    }

    // MARK: 结果列表

    private var listCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text("识别结果（确认后才会入账）").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("可改金额 / 商户").font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
            if duplicateCount > 0 {
                HStack(spacing: 6) {
                    Text("🧹").font(.system(size: 13))
                    Text("已自动跳过 \(duplicateCount) 笔与账本重复的流水").font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                .background(XMColor.teal.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            ForEach($slips) { $slip in
                slipRow($slip)
                if slip.id != slips.last?.id { Divider().opacity(0.25) }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func slipRow(_ slip: Binding<PaymentSlip>) -> some View {
        let s = slip.wrappedValue
        let catName = store.category(QuickParser.guessCategoryId(s.merchant + " " + s.rawText, type: s.kind, categories: store.data.categories))?.name ?? "未分类"
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(s.source.icon).font(.system(size: 18))
                Text(s.source.rawValue).font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.blue)
                Text("· \(s.confidenceLabel) \(Int(s.confidence * 100))%")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(s.confidence >= 0.8 ? XMColor.teal : (s.confidence >= 0.6 ? XMColor.orange : XMColor.red))
                Spacer(minLength: 0)
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { slips.removeAll { $0.id == s.id } }
                } label: {
                    Image(systemName: "trash").font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                        .frame(width: 28, height: 28).background(Color.white.opacity(0.5), in: Circle())
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                TextField("商户", text: slip.merchant)
                    .font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                TextField("金额", value: slip.amount, format: .number.precision(.fractionLength(0...2)))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(XMFont.amount(16, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                    .frame(width: 104)
                    .padding(.horizontal, 10).padding(.vertical, 8)
                    .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            HStack(spacing: 8) {
                Picker("", selection: slip.kind) {
                    Text("支出").tag(TxType.expense)
                    Text("收入").tag(TxType.income)
                }
                .pickerStyle(.segmented).frame(width: 128)
                DatePicker("", selection: Binding(
                    get: { DateKey.date(from: s.dateKey) },
                    set: { slip.wrappedValue.dateKey = DateKey.key(from: $0) }
                ), displayedComponents: .date)
                .labelsHidden().datePickerStyle(.compact)
                Spacer(minLength: 0)
                Text("分类 · \(catName)")
                    .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            }
        }
        .padding(.vertical, 3)
    }

    private var confirmCard: some View {
        VStack(spacing: 9) {
            GlassPrimaryButton("确认入账 \(slips.count) 笔", systemImage: "tray.and.arrow.down.fill", isEnabled: !isLoading && slips.allSatisfy { $0.amount > 0 && !$0.merchant.trimmingCharacters(in: .whitespaces).isEmpty }) {
                let accountId = store.data.accounts.first?.id ?? ""
                let drafts = AutoBookkeeper.makeDrafts(slips: slips, categories: store.data.categories, accountId: accountId)
                let res = store.importTransactions(drafts)
                if res.added > 0 {
                    Haptics.success()
                    store.showToast("自动记账成功：新增 \(res.added) 笔" + (res.skipped > 0 ? "，跳过 \(res.skipped) 笔重复" : ""), style: .success)
                } else {
                    store.showToast("这些都已在账本里，没有新增", style: .info)
                }
                slips = []; duplicateCount = 0; errorText = nil
            }
            Text("入账后可在首页「回收站」30 天内找回或删除；分类由小账根据商户自动判断。")
                .font(.system(size: 11.5)).foregroundStyle(XMColor.textTertiary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private var tipsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("💡").font(.system(size: 17))
                Text("自动记账小贴士").font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            tipRow("1", "微信 / 支付宝账单页截图直接选，一张图多笔会自动拆开。")
            tipRow("2", "同一天、同金额、同商户的流水会自动去重，不会记两遍。")
            tipRow("3", "Android / 苹果快捷指令可把截图放进剪贴板，再一键读取。")
            tipRow("4", "OCR 全程在本机 Vision 完成，图片不上传。")
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }

    private func tipRow(_ idx: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(idx).font(XMFont.rounded(11.5, weight: .heavy)).foregroundStyle(.white)
                .frame(width: 20, height: 20).background(XMColor.blue.opacity(0.85), in: Circle())
            Text(text).font(.system(size: 12.2, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: 识别管线

    @MainActor
    private func processPhotos(_ items: [PhotosPickerItem]) async {
        isLoading = true
        errorText = nil
        var collected: [PaymentSlip] = []
        for (i, item) in items.enumerated() {
            progressText = "正在识别第 \(i + 1) / \(items.count) 张…"
            do {
                guard let data = try await item.loadTransferable(type: Data.self),
                      let image = UIImage(data: data) else { continue }
                let lines = await ReceiptOCRService.recognizeText(in: image)
                let text = lines.joined(separator: "\n")
                let parsed = PaymentSlipParser.parse(text: text)
                collected.append(contentsOf: parsed)
            } catch {
                continue
            }
        }
        isLoading = false
        progressText = ""
        if collected.isEmpty {
            errorText = "没有从图片里识别到金额。请确认选的是支付成功页 / 账单详情，而不是聊天截图。"
        } else {
            consume(collected, addProcessed: items.count)
        }
    }

    @MainActor
    private func loadClipboard() async {
        guard let image = UIPasteboard.general.image else {
            errorText = "剪贴板里没有图片。先复制一张支付截图，或直接选择相册里的截图。"
            return
        }
        isLoading = true
        errorText = nil
        progressText = "正在识别剪贴板截图…"
        let lines = await ReceiptOCRService.recognizeText(in: image)
        isLoading = false
        progressText = ""
        let parsed = PaymentSlipParser.parse(text: lines.joined(separator: "\n"))
        if parsed.isEmpty {
            errorText = "剪贴板图片里没有识别到账单金额，换一张支付成功截图试试。"
        } else {
            consume(parsed, addProcessed: 1)
        }
    }

    private func consume(_ parsed: [PaymentSlip], addProcessed: Int) {
        let screen = AutoBookkeeper.screen(slips: parsed, existing: store.data.transactions, categories: store.data.categories)
        // 同一批里多个来源重复时也去重
        var existingIds = Set(slips.map { $0.fingerprint })
        var fresh: [PaymentSlip] = []
        var dup = screen.duplicates.count
        for s in screen.fresh {
            if existingIds.insert(s.fingerprint).inserted { fresh.append(s) } else { dup += 1 }
        }
        slips.append(contentsOf: fresh)
        duplicateCount += dup
        processedCount += addProcessed
        if !fresh.isEmpty { Haptics.success() }
    }
}