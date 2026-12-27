import SwiftUI
import UIKit

// MARK: - v7.0 对账中心 2.0

struct ReconcileViewV7: View {
    @Environment(LedgerStore.self) private var store
    @State private var text = ""
    @State private var report: ReconcileReportV7?
    @State private var accountId = ""
    @State private var importedNote: String?
    @State private var filter: ReconcileStatusV7? = nil

    private var filteredItems: [ReconcileItemV7] {
        guard let report else { return [] }
        let items = filter == nil ? report.items : report.items.filter { $0.status == filter }
        return Array(items.prefix(80))
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("对账中心 2.0")
                    V7Intro(emoji: "🔍", title: "把账单和账本对得明明白白",
                            message: "支持微信 / 支付宝 / 银行卡 / 信用卡账单文本：自动去重、退款冲销、识别内部转账、标出缺失流水并一键补录。",
                            gradientIndex: 0)
                    inputCard
                    if let report {
                        summaryCard(report)
                        if !filteredItems.isEmpty { filterCard }
                        itemsCard(report)
                        if report.summary.missingCount > 0 { fillCard(report) }
                        if !report.summary.warnings.isEmpty { warningCard(report.summary.warnings) }
                    } else {
                        V6InfoBanner(icon: "📥", title: "等待账单文本",
                                     message: "粘贴账单 CSV / 文本，或点「填充示例」先体验完整对账流程。",
                                     color: XMColor.blue)
                    }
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
            importedNote = nil
        }
    }

    private var inputCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "① 放入账单文本", trailingText: "全程离线解析")
                HStack(spacing: 8) {
                    V7ActionChip(title: "粘贴文本", emoji: "📋", tint: XMColor.teal) {
                        if let s = UIPasteboard.general.string, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            text = s
                            report = nil
                        } else {
                            store.showToast("剪贴板里没有文本，已为你填入示例账单", style: .info)
                            text = ReconcileV7.sampleCSV
                        }
                    }
                    V7ActionChip(title: "填充示例", emoji: "✨", tint: XMColor.orange) {
                        text = ReconcileV7.sampleCSV
                        report = nil
                    }
                    Spacer(minLength: 0)
                }
                V7TextEditor(placeholder: "把微信 / 支付宝 / 银行账单 CSV 或文本粘贴到这里，或点「填充示例」…", text: $text, minHeight: 150)
                HStack(spacing: 10) {
                    Text("补录到账户")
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
                            Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.65), in: Capsule())
                    }
                    Spacer(minLength: 0)
                }
                GlassPrimaryButton("开始对账", systemImage: "arrow.left.arrow.right.circle.fill", isEnabled: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                    let result = ReconcileV7.analyze(text: text, data: store.data, accountId: accountId)
                    report = result
                    filter = result.summary.missingCount > 0 ? .missing : nil
                    importedNote = nil
                    if result.isEmpty { store.showToast("没有识别到流水，检查表头是否含交易时间与金额", style: .info) }
                    else { Haptics.success() }
                }
            }
        }
    }

    private func summaryCard(_ r: ReconcileReportV7) -> some View {
        V7Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "② 对账结果", trailingText: "\(r.summary.formatLabel) · \(r.summary.rowCount) 行")
                HStack(spacing: 8) {
                    V6MetricBox(title: "已匹配", value: "\(r.summary.matchedCount)", tint: XMColor.green, caption: "账本已有")
                    V6MetricBox(title: "待补录", value: "\(r.summary.missingCount)", tint: XMColor.orange, caption: "缺失流水")
                    V6MetricBox(title: "已去重", value: "\(r.summary.duplicateCount)", tint: XMColor.gray, caption: "重复行")
                }
                HStack(spacing: 8) {
                    V6MetricBox(title: "退款冲销", value: "\(r.summary.refundCount)", tint: XMColor.purple, caption: "不重复入账")
                    V6MetricBox(title: "内部转账", value: "\(r.summary.transferCount)", tint: XMColor.teal, caption: "已排除")
                    V6MetricBox(title: "账单支出", value: Money.symbol(r.summary.statementExpense), tint: XMColor.blue, caption: "收入 \(Money.symbol(r.summary.statementIncome))")
                }
                V6InfoBanner(icon: r.summary.missingCount == 0 ? "✅" : "🟠",
                             title: r.summary.missingCount == 0 ? "账单与账本一致" : "发现 \(r.summary.missingCount) 笔缺失流水",
                             message: r.summary.summaryText + (r.summary.missingAmount > 0 ? "，待补录金额 \(Money.symbol(r.summary.missingAmount))。" : "。"),
                             color: r.summary.missingCount == 0 ? XMColor.green : XMColor.orange)
                V7ShareButton(title: "分享对账摘要", emoji: "📤", text: r.summary.summaryText + "\n" + r.items.prefix(12).map { "\($0.status.emoji) \($0.dateKey) \($0.merchant) \(Money.symbol($0.amount))" }.joined(separator: "\n"))
            }
        }
    }

    private var filterCard: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                V6ChipButton(title: "全部", emoji: "🧾", isSelected: filter == nil, tint: XMColor.blue) { filter = nil }
                ForEach([ReconcileStatusV7.missing, .matched, .duplicate, .refund, .transfer], id: \.rawValue) { status in
                    V6ChipButton(title: status.title, emoji: status.emoji, isSelected: filter == status, tint: V7RiskColor.color(status)) { filter = status }
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private func itemsCard(_ r: ReconcileReportV7) -> some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "③ 差异清单", trailingText: filter == nil ? "全部 \(r.items.count) 笔" : "\(filter?.title ?? "") \(r.items.filter { $0.status == filter }.count) 笔")
                if filteredItems.isEmpty {
                    V7EmptyState(emoji: "🎉", title: "这一类没有记录", message: "切换上方筛选查看其他状态。")
                } else {
                    ForEach(filteredItems) { item in
                        HStack(alignment: .top, spacing: 10) {
                            Text(item.status.emoji).font(.system(size: 20))
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(item.merchant.isEmpty ? "未识别商户" : item.merchant)
                                        .font(XMFont.rounded(13.5, weight: .bold))
                                        .foregroundStyle(XMColor.textPrimary)
                                        .lineLimit(1)
                                    V6Tag(text: item.status.title, color: V7RiskColor.color(item.status))
                                }
                                Text("\(item.dateKey) · \(item.type == .expense ? "支出" : "收入") · \(Money.symbol(item.amount))")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(XMColor.textSecondary)
                                Text(item.detail)
                                    .font(.system(size: 11.2, weight: .medium))
                                    .foregroundStyle(XMColor.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.44), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.65), lineWidth: 0.7))
                    }
                    if (filter == nil ? r.items.count : r.items.filter { $0.status == filter }.count) > 80 {
                        Text("只展示前 80 笔，完整内容可筛选状态后查看。")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(XMColor.textTertiary)
                    }
                }
            }
        }
    }

    private func fillCard(_ r: ReconcileReportV7) -> some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "④ 一键补录", trailingText: "\(r.summary.missingCount) 笔")
                if let importedNote {
                    V6InfoBanner(icon: "✅", title: "已补录", message: importedNote, color: XMColor.green)
                } else {
                    Text("把缺失的 \(r.summary.missingCount) 笔流水（合计 \(Money.symbol(r.summary.missingAmount))）导入账本，分类按商户关键词自动猜测，可入账后再改。")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(XMColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    GlassPrimaryButton("一键补录 \(r.summary.missingCount) 笔缺失流水", systemImage: "square.and.arrow.down.fill", isEnabled: !accountId.isEmpty) {
                        let drafts = ReconcileV7.draftsForMissing(r, data: store.data, accountId: accountId)
                        guard !drafts.isEmpty else { return }
                        let res = store.importTransactions(drafts)
                        if res.added > 0 {
                            Haptics.success()
                            importedNote = "已入账 \(res.added) 笔，跳过 \(res.skipped) 笔（账户不可用或金额为 0）。"
                            store.showToast("已补录 \(res.added) 笔流水", style: .success)
                        } else {
                            importedNote = "没有新增流水，可能账户不可用。"
                        }
                    }
                }
            }
        }
    }

    private func warningCard(_ warnings: [String]) -> some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "解析提示")
                ForEach(Array(warnings.enumerated()), id: \.offset) { _, w in
                    V7TipRow(index: "!", text: w)
                }
            }
        }
    }

    private var tipCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "对账 2.0 是怎么工作的")
                V7TipRow(index: "1", text: "同一日期 ±1 天、同类型、同金额、商户相近即视为已匹配，同一账本流水只会匹配一次。")
                V7TipRow(index: "2", text: "账单内完全相同的行自动标记为重复；退款行不会生成新支出，并会尝试冲销对应原支出。")
                V7TipRow(index: "3", text: "提现、转账、还款、零钱通 / 余额宝等内部划转自动排除，不重复入账。")
                V7TipRow(index: "4", text: "解析全部在本机完成，账单原文与解析结果都不会上传服务器。")
            }
        }
    }

    private var accountLabel: String {
        guard let acc = store.spendableAccounts.first(where: { $0.id == accountId }) else { return "选择账户" }
        return "\(acc.icon) \(acc.name)"
    }
}

// MARK: - v7.0 本地 AI 财务助手 4.0

struct LocalAI4ViewV7: View {
    @Environment(LedgerStore.self) private var store
    @State private var question = ""
    @State private var answer: LocalAIAnswerV7?
    @State private var appleBrief: String?
    @State private var appleAnswer: String?
    @State private var isAppleBrief = false
    @State private var isAppleAsk = false
    @State private var voiceText = ""
    @State private var voiceResult: LocalVoiceResultV7?
    @State private var voiceNote: String?

    private var brief: LocalAIBriefV7 { LocalAIV7.brief(data: store.data) }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("本地 AI 4.0")
                    V7Intro(emoji: "🧠", title: "离线 AI 财务助手 4.0",
                            message: "\(LocalAIAppleV7.availabilityTitle) · 月报叙事、自然语言查账、语音 / 文本多笔记账，零 API Key、零上传。",
                            gradientIndex: 2)
                    briefCard
                    askCard
                    voiceCard
                    privacyCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var briefCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "本月财务速读", trailingText: "本地生成")
                HStack(spacing: 8) {
                    V6MetricBox(title: "财务状态分", value: "\(brief.score)", tint: brief.score >= 80 ? XMColor.green : (brief.score >= 60 ? XMColor.orange : XMColor.red), caption: brief.mood)
                    V6MetricBox(title: "本月支出", value: Money.symbol(LedgerMath.monthStats(DateKey.currentYM(), txs: store.data.transactions).expense), tint: XMColor.blue, caption: "实时计算")
                    V6MetricBox(title: "本月结余", value: Money.symbol(LedgerMath.monthStats(DateKey.currentYM(), txs: store.data.transactions).balance), tint: XMColor.teal, caption: "收入 − 支出")
                }
                ForEach(Array(brief.paragraphs.enumerated()), id: \.offset) { _, p in
                    Text(p)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(XMColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let appleBrief {
                    V6InfoBanner(icon: "🍎", title: "Apple 智能润色", message: appleBrief, color: XMColor.purple)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("行动建议")
                        .font(XMFont.rounded(13, weight: .bold))
                        .foregroundStyle(XMColor.textPrimary)
                    ForEach(Array(brief.suggestions.enumerated()), id: \.offset) { idx, s in
                        V7TipRow(index: "\(idx + 1)", text: s)
                    }
                }
                HStack(spacing: 8) {
                    V7ShareButton(title: "分享月报文案", emoji: "📤", text: brief.plainText)
                    if LocalAIAppleV7.isAvailable {
                        V7ActionChip(title: isAppleBrief ? "生成中…" : "Apple 智能润色", emoji: "🍎", tint: XMColor.purple) {
                            Task { await polishBrief() }
                        }
                        .disabled(isAppleBrief)
                    }
                }
                if !LocalAIAppleV7.isAvailable {
                    Text("当前系统未提供端侧 Apple 智能，已自动使用本地规则引擎，功能完整离线可用。")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(XMColor.textTertiary)
                }
            }
        }
    }

    private var askCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "问小账", trailingText: "自然语言查账")
                HStack(spacing: 8) {
                    TextField("比如：这个月还能花多少？", text: $question)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(XMColor.textPrimary)
                        .submitLabel(.send)
                        .onSubmit { ask() }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.72), lineWidth: 0.8))
                    Button("提问") { ask() }
                        .font(XMFont.rounded(13, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(XMColor.blue, in: Capsule())
                        .buttonStyle(.plain)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(LocalAIV7.quickQuestions, id: \.self) { q in
                            V6ChipButton(title: q, emoji: "💬", tint: XMColor.blue) {
                                question = q
                                ask()
                            }
                        }
                    }
                    .padding(.horizontal, 2)
                }
                if let answer {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Text(answer.title)
                                .font(XMFont.rounded(14, weight: .bold))
                                .foregroundStyle(XMColor.textPrimary)
                            V6Tag(text: answer.source, color: XMColor.teal, emoji: "🔒")
                        }
                        Text(answer.text)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(XMColor.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let appleAnswer {
                            V6InfoBanner(icon: "🍎", title: "Apple 智能回答", message: appleAnswer, color: XMColor.purple)
                        }
                        if LocalAIAppleV7.isAvailable {
                            V7ActionChip(title: isAppleAsk ? "生成中…" : "Apple 智能增强", emoji: "🍎", tint: XMColor.purple) {
                                Task { await enhanceAnswer(question: question, fallback: answer.text) }
                            }
                            .disabled(isAppleAsk)
                        }
                    }
                    .padding(12)
                    .background(Color.white.opacity(0.48), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
        }
    }

    private var voiceCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "语音 / 文本多笔记账", trailingText: "一次识别多笔")
                V7TextEditor(placeholder: "直接说或输入：25元午饭 12元奶茶 18元打车（用空格、逗号或分号分隔）", text: $voiceText, minHeight: 96)
                HStack(spacing: 8) {
                    V7ActionChip(title: "填入示例", emoji: "✨", tint: XMColor.orange) {
                        voiceText = "25元午饭 12元奶茶 18元打车"
                        voiceResult = nil
                        voiceNote = nil
                    }
                    V7ActionChip(title: "识别为流水", emoji: "🎙️", tint: XMColor.blue) {
                        let result = LocalAIV7.voiceResult(voiceText, data: store.data)
                        voiceResult = result
                        voiceNote = nil
                        if result.count > 0 { Haptics.soft() }
                    }
                    Spacer(minLength: 0)
                }
                if let result = voiceResult {
                    V6InfoBanner(icon: result.count > 0 ? "🎧" : "🤔",
                                 title: result.count > 0 ? "识别到 \(result.count) 笔" : "还没识别出金额",
                                 message: result.summary,
                                 color: result.count > 0 ? XMColor.blue : XMColor.orange)
                    if result.count > 0 {
                        ForEach(Array(result.drafts.enumerated()), id: \.offset) { _, d in
                            HStack(spacing: 8) {
                                Text(d.type == .income ? "📈" : "📉")
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(d.note.isEmpty ? "未命名流水" : d.note)
                                        .font(XMFont.rounded(13, weight: .semibold))
                                        .foregroundStyle(XMColor.textPrimary)
                                        .lineLimit(1)
                                    Text("\(store.data.categoryName(d.categoryId)) · \(accountName(d.accountId))")
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(XMColor.textTertiary)
                                }
                                Spacer()
                                Text((d.type == .income ? "+" : "−") + Money.symbol(d.amount))
                                    .font(XMFont.amount(13.5, weight: .bold))
                                    .foregroundStyle(d.type == .income ? XMColor.green : XMColor.textPrimary)
                            }
                            .padding(10)
                            .background(Color.white.opacity(0.44), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        if let voiceNote {
                            V6InfoBanner(icon: "✅", title: "已入账", message: voiceNote, color: XMColor.green)
                        } else {
                            GlassPrimaryButton("全部入账 \(result.count) 笔", systemImage: "checkmark.circle.fill") {
                                let res = store.importTransactions(result.drafts)
                                if res.added > 0 {
                                    Haptics.success()
                                    voiceNote = "已入账 \(res.added) 笔，跳过 \(res.skipped) 笔。"
                                    store.showToast("语音多笔已入账 \(res.added) 笔", style: .success)
                                } else {
                                    voiceNote = "没有新增流水，请检查草稿是否有效。"
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var privacyCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "本地优先")
                V7TipRow(index: "1", text: "所有计算基于本机账本，不上传流水，也不需要任何 API Key。")
                V7TipRow(index: "2", text: "iOS 26 及以上且设备支持时，可选择调用 Apple 智能润色文案；不可用时自动回退本地规则。")
                V7TipRow(index: "3", text: "语音输入走系统听写键盘，识别结果只在本机解析成流水草稿，确认后才会入账。")
            }
        }
    }

    private func accountName(_ id: String) -> String {
        store.data.accounts.first(where: { $0.id == id })?.name ?? "账户"
    }

    private func ask() {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else {
            store.showToast("先输入一个问题，或点下面的快捷问题", style: .info)
            return
        }
        answer = LocalAIV7.answer(q, data: store.data)
        appleAnswer = nil
        Haptics.soft()
    }

    private func prompt(for q: String, fallback: String) -> String {
        "问题：\(q)\n本地账本摘要：\(brief.plainText)\n规则引擎结论：\(fallback)\n请在此基础上用简洁中文直接回答，不超过 100 字。"
    }

    private func polishBrief() async {
        isAppleBrief = true
        let result = await LocalAIAppleV7.polish(prompt: "请把这段本地财务月报改写成更自然、口语化、有温度的中文，保留所有金额与建议，不超过 120 字：\n\(brief.plainText)",
                                                 fallback: brief.paragraphs.joined(separator: " "))
        await MainActor.run {
            if result.usedApple { appleBrief = result.text }
            else { appleBrief = "当前设备暂时无法调用 Apple 智能，已保留本地规则月报。" }
            isAppleBrief = false
        }
    }

    private func enhanceAnswer(question q: String, fallback: String) async {
        isAppleAsk = true
        let result = await LocalAIAppleV7.polish(prompt: prompt(for: q, fallback: fallback), fallback: fallback)
        await MainActor.run {
            appleAnswer = result.usedApple ? result.text : "当前设备暂时无法调用 Apple 智能，已显示本地规则回答。"
            isAppleAsk = false
        }
    }
}