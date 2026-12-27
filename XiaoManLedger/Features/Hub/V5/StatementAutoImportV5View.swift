import SwiftUI
import UIKit

// MARK: - v5.0 自动记账 3.0：微信 / 支付宝 / 银行流水智能解析 + 订阅识别

struct StatementAutoImportV5View: View {
    @Environment(LedgerStore.self) private var store
    @State private var rawText = ""
    @State private var result: StatementParseResult?
    @State private var selectedAccountId = ""
    @State private var excluded: Set<String> = []
    @State private var subscribed: Set<String> = []
    @State private var message: String?

    private var activeRows: [StatementImportRow] {
        (result?.rows ?? []).filter { !excluded.contains($0.id) }
    }
    private var candidates: [SubscriptionCandidate] {
        StatementAutoImportV5.subscriptionCandidates(rows: result?.rows ?? [])
    }
    private var categoryMap: [String: LedgerCategory] {
        Dictionary(uniqueKeysWithValues: store.data.categories.map { ($0.id, $0) })
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("账单导入 3.0")
                    inputCard
                    if let r = result {
                        resultCard(r)
                        if !candidates.isEmpty { subscriptionCard }
                        previewCard
                    }
                    helpCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if selectedAccountId.isEmpty { selectedAccountId = store.data.accounts.first?.id ?? "" }
        }
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "粘贴账单文本", trailingText: result?.formatLabel ?? "支持 CSV / TSV")
            TextEditor(text: $rawText)
                .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                .foregroundStyle(XMColor.textPrimary)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 130, maxHeight: 180)
                .padding(8)
                .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(alignment: .topLeading) {
                    if rawText.isEmpty {
                        Text("把微信 / 支付宝 / 银行导出的账单 CSV 内容粘贴到这里…")
                            .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                            .padding(.horizontal, 13).padding(.vertical, 16).allowsHitTesting(false)
                    }
                }
            HStack(spacing: 8) {
                Button {
                    if let s = UIPasteboard.general.string { rawText = s }
                } label: {
                    Label("读取剪贴板", systemImage: "doc.on.clipboard")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                        .padding(.horizontal, 12).padding(.vertical, 9).frame(maxWidth: .infinity)
                        .background(Color.white.opacity(0.65), in: Capsule())
                }
                .buttonStyle(.plain)
                Button {
                    rawText = sampleWeChat
                    runParse()
                } label: {
                    Label("填入示例体验", systemImage: "sparkles")
                        .font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                        .padding(.horizontal, 12).padding(.vertical, 9).frame(maxWidth: .infinity)
                        .background(Color.white.opacity(0.65), in: Capsule())
                }
                .buttonStyle(.plain)
            }
            GlassPrimaryButton("智能解析账单", systemImage: "magnifyingglass", isEnabled: !rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                runParse()
            }
            if store.data.accounts.count > 1 {
                Picker("入账账户", selection: $selectedAccountId) {
                    ForEach(store.data.accounts) { a in Text("\(a.icon) \(a.name)").tag(a.id) }
                }
                .pickerStyle(.menu)
                .tint(XMColor.blue)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func resultCard(_ r: StatementParseResult) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(r.formatLabel).font(XMFont.rounded(17, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("识别 \(r.rows.count) 笔 · 跳过 \(r.skipped) 笔（退款/重复/不计收支）")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
                Spacer()
                FunPill(text: "已解析", emoji: "✅", index: 1)
            }
            HStack(spacing: 8) {
                miniStat("支出合计", Money.symbol(r.totalExpense), XMColor.red)
                miniStat("收入合计", Money.symbol(r.totalIncome), XMColor.green)
                miniStat("待入账", "\(activeRows.count) 笔", XMColor.blue)
            }
            ForEach(r.warnings, id: \.self) { w in
                Label(w, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.orange)
            }
            if !activeRows.isEmpty {
                GlassPrimaryButton("导入 \(activeRows.count) 笔到账本", systemImage: "tray.and.arrow.down.fill", isEnabled: !selectedAccountId.isEmpty) {
                    let drafts = StatementAutoImportV5.makeDrafts(rows: activeRows, accountId: selectedAccountId)
                    let outcome = store.importTransactions(drafts)
                    message = "✅ 成功导入 \(outcome.added) 笔，跳过重复 \(outcome.skipped) 笔"
                    store.showToast(message ?? "", style: .success)
                    Haptics.success()
                    result = nil
                    rawText = ""
                    excluded = []
                }
                if let message {
                    Text(message).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.green)
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var subscriptionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "发现疑似周期订阅", trailingText: "\(candidates.count) 个")
            Text("同商户、跨月、金额稳定的支出会被识别为订阅。点「设为周期」自动加入每月固定账单。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            ForEach(candidates) { c in
                HStack(spacing: 10) {
                    Text("🔁").font(.system(size: 18))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.name).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        Text("\(c.count) 个月 · 月均 \(Money.symbol(c.averageAmount)) · 每月 \(c.suggestedDay) 日")
                            .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    }
                    Spacer()
                    Button {
                        guard !selectedAccountId.isEmpty, !subscribed.contains(c.id) else { return }
                        _ = store.saveRecurring(id: nil, type: .expense, amount: c.averageAmount, categoryId: c.categoryId,
                                                accountId: selectedAccountId, day: c.suggestedDay, note: c.name, enabled: true)
                        subscribed.insert(c.id)
                        store.showToast("已设为每月周期账单", style: .success)
                        Haptics.success()
                    } label: {
                        Text(subscribed.contains(c.id) ? "已添加" : "设为周期")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(subscribed.contains(c.id) ? XMColor.textSecondary : .white)
                            .padding(.horizontal, 11).padding(.vertical, 6)
                            .background(subscribed.contains(c.id) ? AnyShapeStyle(Color.white.opacity(0.6)) : AnyShapeStyle(XMColor.heroGradient), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "解析预览", trailingText: "点 × 可排除")
            if (result?.rows ?? []).isEmpty {
                Text("没有可预览的交易。").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach((result?.rows ?? []).prefix(60)) { row in
                    let isExcluded = excluded.contains(row.id)
                    HStack(spacing: 9) {
                        Text(categoryIcon(row.categoryId)).font(.system(size: 17))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.merchant).font(XMFont.rounded(13, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                            Text("\(row.dateKey) · \(categoryName(row.categoryId))").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                        }
                        Spacer()
                        Text("\(row.type == .expense ? "-" : "+")\(Money.symbol(row.amount))")
                            .font(XMFont.amount(13, weight: .bold))
                            .foregroundStyle(row.type == .expense ? XMColor.red : XMColor.green)
                        Button {
                            if isExcluded { excluded.remove(row.id) } else { excluded.insert(row.id) }
                        } label: {
                            Image(systemName: isExcluded ? "arrow.uturn.left.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(isExcluded ? XMColor.blue : XMColor.textTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                    .opacity(isExcluded ? 0.45 : 1)
                    Divider().opacity(0.3)
                }
                if (result?.rows.count ?? 0) > 60 {
                    Text("仅预览前 60 笔，导入时会处理全部 \(result?.rows.count ?? 0) 笔。")
                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var helpCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title: "怎么导出账单？", trailingText: "官方路径")
            Label("微信：我 → 服务 → 钱包 → 账单 → 常见问题 → 下载账单 → 用于个人对账，解压后用 CSV 打开复制。", systemImage: "message.fill")
            Label("支付宝：我的 → 账单 → 右上角 … → 开具交易流水证明 → 用于个人对账，下载后复制 CSV。", systemImage: "a.circle.fill")
            Label("银行：手机银行搜索「交易明细 / 流水导出」，选择 CSV 或 Excel 另存为 CSV 后复制。", systemImage: "building.columns.fill")
            Text(StatementAutoImportV5.supportedHint)
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(XMColor.textSecondary)
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func miniStat(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            Text(value).font(XMFont.amount(14, weight: .bold)).foregroundStyle(color).minimumScaleFactor(0.6).lineLimit(1)
        }
        .padding(9).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func categoryName(_ id: String) -> String { categoryMap[id]?.name ?? "未分类" }
    private func categoryIcon(_ id: String) -> String { categoryMap[id]?.icon ?? "✨" }

    private func runParse() {
        let parsed = StatementAutoImportV5.parse(text: rawText, categories: store.data.categories)
        result = parsed
        excluded = []
        message = nil
        Haptics.tap()
    }

    private var sampleWeChat: String {
        """
        微信支付账单明细,,,,,,,,
        微信昵称：[Ledger],,,,,,,,
        起始时间：[2026-09-01 00:00:00] 终止时间：[2026-12-01 00:00:00],,,,,,,,
        ,,,,,,,,
        交易时间,交易类型,交易对方,商品,收/支,金额(元),支付方式,当前状态,交易单号,商户单号,备注
        2026-11-28 08:12:00,商户消费,瑞幸咖啡,生椰拿铁,支出,¥19.90,零钱,支付成功,4200001,10001,
        2026-11-27 12:30:00,商户消费,美团外卖,午餐,支出,¥32.50,零钱,支付成功,4200002,10002,
        2026-11-26 21:05:00,商户消费,滴滴出行,快车,支出,¥26.80,零钱,支付成功,4200003,10003,
        2026-11-26 09:00:00,转账,妈妈,生活费,收入,¥1500.00,零钱,已收钱,4200004,10004,
        2026-11-25 19:20:00,商户消费,瑞幸咖啡,生椰拿铁,支出,¥19.90,零钱,支付成功,4200005,10005,
        2026-11-25 10:00:00,商户消费,瑞幸咖啡,生椰拿铁,支出,¥19.90,零钱,已全额退款,4200006,10006,
        2026-10-28 08:15:00,商户消费,瑞幸咖啡,生椰拿铁,支出,¥19.90,零钱,支付成功,4200007,10007,
        2026-09-28 08:10:00,商户消费,瑞幸咖啡,生椰拿铁,支出,¥19.90,零钱,支付成功,4200008,10008,
        2026-11-24 20:00:00,商户消费,爱奇艺,黄金会员,支出,¥25.00,零钱,支付成功,4200009,10009,
        2026-10-24 20:00:00,商户消费,爱奇艺,黄金会员,支出,¥25.00,零钱,支付成功,4200010,10010,
        """
    }
}