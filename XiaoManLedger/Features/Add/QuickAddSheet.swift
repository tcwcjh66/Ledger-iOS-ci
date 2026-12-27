import SwiftUI

/// 一句话记账：本地规则解析（不联网），实时预览拆出的金额 / 分类 / 账户 / 日期 / 备注，确认即入账
struct QuickAddSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var focused: Bool
    @StateObject private var voice = VoiceEntryManager()

    private let examples = ["午饭 25 微信", "昨天 瑞幸 9.9 支付宝", "兼职 300 微信", "超市 68.5 淘宝", "12月20日 打车 18 现金"]

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var parsed: QuickDraft {
        QuickParser.parse(text, categories: store.categories, accounts: store.accounts, lastAccountId: store.settings.lastAccountId)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    tip
                    inputField
                    voiceBar
                    examplesRow
                    if !trimmed.isEmpty { previewCard }
                    GlassPrimaryButton("确认记账", systemImage: "checkmark", isEnabled: parsed.isValid, accessibilityID: "quick.confirm") {
                        confirm()
                    }
                    .padding(.top, 2)
                    if !trimmed.isEmpty && parsed.amount <= 0 {
                        Text("没听出金额，补一个数字试试，比如「午饭 25 微信」")
                            .font(.system(size: 12.5))
                            .foregroundStyle(XMColor.orange)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear {
            focused = true
            voice.onTranscript = { t in text = t }
        }
        .onDisappear { voice.stop() }
    }

    private var voiceBar: some View {
        HStack(spacing: 12) {
            Button {
                focused = false
                Task { await voice.toggle() }
            } label: {
                Image(systemName: voice.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(voice.isRecording ? XMColor.red : XMColor.blue)
                    .symbolEffect(.pulse, isActive: voice.isRecording)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(voice.isRecording ? "停止语音输入" : "开始语音记账")
            VStack(alignment: .leading, spacing: 2) {
                Text(voice.isRecording ? "正在听你说话…说完再点一次停止" : "🎙️ 语音记账 · 本地离线识别")
                    .font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Text(voice.errorText ?? voice.statusText)
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(voice.errorText != nil ? XMColor.orange : XMColor.textSecondary)
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
    }

    private var header: some View {
        HStack {
            HStack(spacing: 8) {
                Text("✨").font(.system(size: 20))
                Text("一句话记账")
                    .font(XMFont.rounded(20, weight: .heavy))
                    .foregroundStyle(XMColor.textPrimary)
            }
            Spacer()
            GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
        }
    }

    private var tip: some View {
        Text("像聊天一样说一句，Ledger 自动拆出金额、分类、账户和日期，确认一下就记好了。全部在本机解析，不联网。")
            .font(.system(size: 13.5))
            .foregroundStyle(XMColor.textSecondary)
            .lineSpacing(3)
    }

    private var inputField: some View {
        TextField("比如：午饭 25 微信", text: $text, axis: .vertical)
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(XMColor.textPrimary)
            .lineLimit(2...4)
            .focused($focused)
            .padding(16)
            .glassCard(radius: 22)
            .accessibilityIdentifier("quick.field")
            .onSubmit(confirm)
    }

    private var examplesRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(Array(examples.enumerated()), id: \.offset) { pair in
                    Button {
                        text = pair.element
                    } label: {
                        Text(pair.element)
                            .font(XMFont.rounded(13, weight: .medium))
                            .foregroundStyle(XMColor.blue)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .glassCard(radius: 16, interactive: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("quick.example.\(pair.offset)")
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    private var previewCard: some View {
        let q = parsed
        let cat = store.category(q.categoryId)
        let acc = store.account(q.accountId)
        let dateText = "\(DateKey.dayLabel(q.dateKey)) \(DateKey.weekdayShort(q.dateKey))"
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("解析结果")
                    .font(XMFont.rounded(14, weight: .bold))
                    .foregroundStyle(XMColor.blue)
                Spacer()
                Text(q.type.title)
                    .font(XMFont.rounded(12, weight: .bold))
                    .foregroundStyle(q.type == .income ? XMColor.green : XMColor.blue)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill((q.type == .income ? XMColor.green : XMColor.blue).opacity(0.12)))
            }
            HStack(alignment: .firstTextBaseline) {
                Text((q.type == .income ? "+" : "−") + Money.symbol(q.amount))
                    .font(XMFont.amount(32, weight: .heavy))
                    .foregroundStyle(q.amount > 0 ? XMColor.textPrimary : XMColor.textTertiary)
                Spacer()
                if let cat {
                    HStack(spacing: 5) {
                        Text(cat.icon)
                        Text(cat.name).font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                    }
                }
            }
            Divider().overlay(XMColor.separator)
            previewRow("账户", value: acc.map { "\($0.icon) \($0.name)" } ?? "—")
            previewRow("日期", value: dateText)
            previewRow("备注", value: q.note.isEmpty ? "（无）" : q.note)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private func previewRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
            Spacer()
            Text(value)
                .font(XMFont.rounded(14, weight: .semibold))
                .foregroundStyle(XMColor.textPrimary)
        }
    }

    private func confirm() {
        focused = false
        voice.stop()
        let q = parsed
        guard q.amount > 0 else { return }
        let draft = TxDraft(
            id: nil,
            type: q.type,
            amountText: TxDraft.text(from: q.amount),
            categoryId: q.categoryId,
            accountId: q.accountId,
            toAccountId: "",
            date: DateKey.date(from: q.dateKey),
            note: q.note
        )
        if let error = store.saveTransaction(draft) {
            store.showToast(error, style: .warning)
        } else {
            dismiss()
        }
    }
}