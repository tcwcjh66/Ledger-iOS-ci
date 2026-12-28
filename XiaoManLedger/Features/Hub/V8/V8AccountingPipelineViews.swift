import SwiftUI
import UIKit

// MARK: - 1. 复式记账与多币种财务内核

struct V8AccountingView: View {
    @Environment(LedgerStore.self) private var store
    @State private var statementText: String = ""
    @State private var reconciliation: ReconciliationV8? = nil
    @State private var closedPeriods: [PeriodCloseV8] = []
    @State private var message = ""

    private var report: AccountingReportV8 { DoubleEntryV8.report(data: store.data) }
    private var fx: MultiCurrencyReportV8 { MultiCurrencyV8.report(data: store.data, rates: store.fxOverrides) }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("复式财务内核")
                    heroCard
                    if !message.isEmpty { statusCard }
                    trialCard
                    currencyCard
                    reconciliationCard
                    periodCloseCard
                    auditCard
                    migrationCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { closedPeriods = PeriodCloseBookV8.load() }
    }

    private var heroCard: some View {
        let r = report
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🧾", size: 46, gradientIndex: 0)
                VStack(alignment: .leading, spacing: 3) {
                    Text("借贷平衡 \(r.isBalanced ? "✓" : "✗")")
                        .font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(.white)
                    Text("\(r.entryCount) 条分录 · 方程差额 ¥\(Money.plain(abs(r.accountingEquationGap)))")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.88))
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                heroCell("总资产", Money.compact(r.totalAssets))
                heroCell("总负债", Money.compact(r.totalLiabilities))
                heroCell("本期利润", Money.compact(r.netProfit))
            }
            Text("总借方 ¥\(Money.plain(r.totalDebit)) · 总贷方 ¥\(Money.plain(r.totalCredit))")
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .heroBlue(radius: 28)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("v8.accounting.hero")
    }

    private func heroCell(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(XMFont.rounded(16, weight: .heavy)).foregroundStyle(.white)
            Text(title).font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white.opacity(0.82))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8).padding(.vertical, 7)
        .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if !message.isEmpty {
                Button {
                    self.message = ""
                } label: {
                    Text("知道了").font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.blue)
                }.buttonStyle(.plain)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 20)
        .accessibilityIdentifier("v8.accounting.status")
    }

    private var trialCard: some View {
        let r = report
        return VStack(alignment: .leading, spacing: 10) {
            V8SectionTitle(text: "试算平衡表（前 14 个科目）", icon: "⚖️")
            if r.trialBalance.isEmpty {
                Text("记一笔或添加账户后，这里会自动生成复式分录。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
            ForEach(r.trialBalance.prefix(14)) { row in
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.accountName).font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        Text("\(row.accountType.rawValue) · \(row.accountCode)").font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(Money.symbol(row.normalBalance)).font(XMFont.rounded(13, weight: .heavy)).foregroundStyle(XMColor.blue)
                        Text("借 \(Money.compact(row.debit)) / 贷 \(Money.compact(row.credit))")
                            .font(.system(size: 10, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    }
                }
                .padding(.vertical, 5)
                if row.id != r.trialBalance.prefix(14).last?.id { Divider().opacity(0.35) }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.accounting.trial")
    }

    private var currencyCard: some View {
        let f = fx
        return VStack(alignment: .leading, spacing: 10) {
            V8SectionTitle(text: "多币种敞口与汇兑损益", icon: "🌍")
            if f.positions.isEmpty {
                Text("暂无外币流水：在记一笔中选择外币并填写原币金额后，会自动折算人民币并计算重估差额。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                V8KeyValueRow(label: "外币流水", value: "\(f.foreignTxCount) 笔")
                V8KeyValueRow(label: "原币折算净额", value: Money.symbol(f.totalConvertedNet))
                V8KeyValueRow(label: "按最新汇率重估", value: Money.symbol(f.totalRevaluedNet))
                V8KeyValueRow(label: "汇兑重估差额", value: Money.symbol(f.totalRevaluationDifference, showsPlus: true),
                              tint: f.totalRevaluationDifference >= 0 ? XMColor.green : XMColor.orange)
                ForEach(f.positions) { p in
                    Divider().opacity(0.35)
                    HStack {
                        Text("\(p.currency) · \(p.txCount) 笔").font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        Text("原币 \(Money.plain(p.originalNet)) · 汇率 \(String(format: "%.4f", p.latestRate))")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    }
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.accounting.fx")
    }

    private var reconciliationCard: some View {
        let accounts = store.data.spendableAccounts
        return VStack(alignment: .leading, spacing: 10) {
            V8SectionTitle(text: "账户对账", icon: "🏦")
            if let acc = accounts.first {
                Text("对账账户：\(acc.name) · 账面余额 \(Money.symbol(LedgerMath.accountBalance(acc, in: store.data.transactions)))")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                HStack(spacing: 8) {
                    TextField("输入对账单余额", text: $statementText)
                        .keyboardType(.decimalPad)
                        .font(XMFont.rounded(14, weight: .bold))
                        .padding(.horizontal, 12).frame(height: 44)
                        .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .accessibilityIdentifier("v8.accounting.statementField")
                    V75ChipButton(title: "对账", systemImage: "checkmark.seal", accessibilityID: "v8.accounting.reconcile") {
                        guard let v = Double(statementText.replacingOccurrences(of: ",", with: "")) else {
                            message = "请输入有效的对账单余额"
                            return
                        }
                        reconciliation = AccountReconciliationV8.reconcile(account: acc, statementBalance: v, data: store.data)
                    }
                }
                if let rec = reconciliation {
                    V8KeyValueRow(label: "对账单余额", value: Money.symbol(rec.statementBalance))
                    V8KeyValueRow(label: "差额", value: Money.symbol(rec.difference, showsPlus: true),
                                  tint: rec.isMatched ? XMColor.green : XMColor.orange)
                    Text(rec.isMatched ? "账实一致，可以放心月结。" : "账实有差异，建议检查未入账流水或重复记账。")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(rec.isMatched ? XMColor.green : XMColor.orange)
                }
            } else {
                Text("添加一个可花账户后即可对账。").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.accounting.reconcileCard")
    }

    private var periodCloseCard: some View {
        let ym = DateKey.ym(from: Date())
        let current = PeriodCloseBookV8.summary(for: ym, data: store.data)
        let closed = closedPeriods.contains { $0.ym == ym }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                V8SectionTitle(text: "月结账本", icon: "🗓️")
                V8Pill(text: closed ? "本月已结账" : "本月未结账", tint: closed ? XMColor.green : XMColor.blue)
            }
            V8KeyValueRow(label: "账期 \(ym)", value: "收入 \(Money.compact(current.income)) · 支出 \(Money.compact(current.expense))")
            V8KeyValueRow(label: "本期利润", value: Money.symbol(current.netProfit),
                          tint: current.netProfit >= 0 ? XMColor.green : XMColor.orange)
            V75ChipButton(title: closed ? "重新月结" : "月结本月", systemImage: "lock.circle", accessibilityID: "v8.accounting.close") {
                let item = PeriodCloseBookV8.close(ym: ym, data: store.data)
                closedPeriods = PeriodCloseBookV8.load()
                message = "已月结 \(ym)：净利润 \(Money.symbol(item.netProfit))，共 \(item.txCount) 笔流水"
            }
            if !closedPeriods.isEmpty {
                Text("已月结账期：" + closedPeriods.prefix(4).map(\.ym).joined(separator: "、"))
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.accounting.periodClose")
    }

    private var auditCard: some View {
        let deletedAt = Dictionary(uniqueKeysWithValues: store.recycled.map { ($0.tx.id, $0.deletedAt) })
        let events = LedgerAuditLogV8.events(data: store.data, deletedAt: deletedAt)
        return VStack(alignment: .leading, spacing: 8) {
            V8SectionTitle(text: "操作审计日志", icon: "📜")
            Text(LedgerAuditLogV8.summary(events: events))
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            ForEach(events.prefix(8)) { event in
                HStack(alignment: .top, spacing: 8) {
                    Text(event.deleted ? "🗑️" : "✏️").font(.system(size: 12))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(event.date) · \(event.kind)\(event.amount > 0 ? " · \(Money.symbol(event.amount))" : "")")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                        Text(event.deleted ? "账单 ID：\(event.memo)" : "\(event.accountName) · \(event.memo.isEmpty ? "无备注" : event.memo)")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 3)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.accounting.audit")
    }

    private var migrationCard: some View {
        let report = LedgerMigrationV8.inspect(raw: (try? JSONEncoder().encode(store.data)) ?? Data())
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                V8SectionTitle(text: "旧数据迁移体检", icon: "🧪")
                V8Pill(text: report.isHealthy ? "健康" : "需检查", tint: report.isHealthy ? XMColor.green : XMColor.orange)
            }
            V8KeyValueRow(label: "结构版本", value: "v\(report.sourceSchema) → 保持兼容")
            V8KeyValueRow(label: "解码结果", value: report.decoded ? "成功" : "失败")
            V8KeyValueRow(label: "外币 / 旧数据", value: "\(report.foreignCurrencyCount) / \(report.legacyWithoutCurrency)")
            if !report.warnings.isEmpty {
                Text(report.warnings.joined(separator: "；"))
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.orange)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.accounting.migration")
    }
}

// MARK: - 2. 全渠道自动记账流水线 3.0

struct V8PipelineView: View {
    @Environment(LedgerStore.self) private var store
    @State private var channel: IngestChannelV8 = .clipboard
    @State private var text: String = ""
    @State private var outcome: IngestOutcomeV8? = nil
    @State private var message = ""
    @State private var templates: [MerchantTemplateV8] = []
    private let sampleText = "微信支付\n付款金额 ¥32.50\n商户: 瑞幸咖啡\n支付时间: 2027-01-05 09:30"

    private var defaultAccountId: String {
        store.data.spendableAccounts.first?.id ?? "wx"
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("全渠道自动记账")
                    heroCard
                    channelPicker
                    inputCard
                    if let outcome { resultCard(outcome) }
                    templateCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { templates = MerchantTemplateStoreV8.load() }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "⚡️", size: 46, gradientIndex: 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text("7 大渠道统一流水线")
                        .font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(.white)
                    Text("支付凭证优先 · 账单明细兜底 · 商户模板 + 双重去重")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.88))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                V8Pill(text: "\(IngestChannelV8.allCases.count) 渠道", tint: .white)
                V8Pill(text: "\(templates.count) 条商户模板", tint: .white)
            }
        }
        .padding(18).frame(maxWidth: .infinity, alignment: .leading).heroBlue(radius: 28)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("v8.pipeline.hero")
    }

    private var channelPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(IngestChannelV8.allCases) { c in
                    Button {
                        channel = c
                    } label: {
                        HStack(spacing: 5) {
                            Text(c.icon).font(.system(size: 13))
                            Text(c.rawValue).font(.system(size: 12, weight: .bold))
                        }
                        .foregroundStyle(channel == c ? .white : XMColor.blue)
                        .padding(.horizontal, 12).frame(height: 40)
                        .background(channel == c ? XMColor.blue : Color.white.opacity(0.55), in: Capsule())
                        .overlay(Capsule().strokeBorder(XMColor.blue.opacity(0.22), lineWidth: 0.8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("v8.pipeline.channel.\(c.rawValue)")
                }
            }
            .padding(.horizontal, 2)
        }
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            V8SectionTitle(text: "粘贴或输入账单文本", icon: "📥")
            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text(verbatim: "例如：\n" + sampleText)
                        .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary.opacity(0.75))
                        .padding(.top, 10).padding(.leading, 8)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $text)
                    .font(.system(size: 13, weight: .medium))
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 150)
                    .padding(4)
                    .accessibilityIdentifier("v8.pipeline.textEditor")
            }
            .padding(8)
            .background(Color.white.opacity(0.56), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.7), lineWidth: 1))
            HStack(spacing: 8) {
                V75ChipButton(title: "读剪贴板", systemImage: "doc.on.clipboard", accessibilityID: "v8.pipeline.paste") {
                    text = UIPasteboard.general.string ?? ""
                    channel = .clipboard
                    message = text.isEmpty ? "剪贴板里没有文本" : "已读取剪贴板文本"
                }
                V75ChipButton(title: "填入示例", systemImage: "sparkles", tint: XMColor.purple, accessibilityID: "v8.pipeline.sample") {
                    text = sampleText
                    channel = .clipboard
                }
                Spacer(minLength: 0)
            }
            V75ChipButton(title: "解析预览", systemImage: "magnifyingglass", accessibilityID: "v8.pipeline.preview") {
                parse()
            }
            if !message.isEmpty {
                Text(message).font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    .accessibilityIdentifier("v8.pipeline.message")
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.pipeline.inputCard")
    }

    private func resultCard(_ outcome: IngestOutcomeV8) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                V8SectionTitle(text: "解析结果", icon: "📋")
                V8Pill(text: outcome.parserLabel)
            }
            Text(outcome.summary).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            if outcome.drafts.isEmpty {
                Text(outcome.warnings.joined(separator: "；"))
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.orange)
            } else {
                ForEach(Array(outcome.drafts.prefix(8).enumerated()), id: \.offset) { idx, draft in
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(idx + 1)").font(.system(size: 11, weight: .heavy)).foregroundStyle(.white)
                            .frame(width: 22, height: 22).background(XMColor.blue, in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(draft.type.title) \(Money.symbol(draft.amount)) · \(draft.note)")
                                .font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Text("\(DateKey.key(from: draft.date)) · \(store.data.categoryName(draft.categoryId)) · \(store.data.accountName(draft.accountId))")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                }
                V75ChipButton(title: "导入账本", systemImage: "arrow.down.circle.fill", tint: XMColor.green,
                              accessibilityID: "v8.pipeline.import") {
                    let result = store.importTransactions(outcome.drafts)
                    message = "已导入 \(result.added) 笔，跳过 \(result.skipped) 笔"
                    store.showToast(message, style: .success)
                    self.outcome = nil
                    text = ""
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.pipeline.result")
    }

    private var templateCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            V8SectionTitle(text: "商户模板与别名", icon: "🏷️")
            Text("自动把「瑞幸咖啡」「美团外卖」等商户映射到固定分类与账户，收款方名称自动规整。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                V75ChipButton(title: "为最近支出建模板", systemImage: "plus.circle", accessibilityID: "v8.pipeline.addTemplate") {
                    addTemplateFromLatest()
                }
                Spacer(minLength: 0)
            }
            if templates.isEmpty {
                Text("还没有模板，点击上方按钮从最近一笔支出生成。")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(templates.prefix(8)) { t in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(t.keyword) → \(store.data.categoryName(t.categoryId))")
                                .font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Text("账户：\(store.data.accountName(t.accountId))\(t.merchantAlias.isEmpty ? "" : " · 别名：\(t.merchantAlias)")")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                        }
                        Spacer(minLength: 0)
                        Button {
                            templates.removeAll { $0.id == t.id }
                            MerchantTemplateStoreV8.save(templates)
                        } label: {
                            Image(systemName: "trash").font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.orange)
                                .frame(width: 44, height: 44)
                        }.buttonStyle(.plain)
                        .accessibilityLabel("删除商户模板")
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
        .accessibilityIdentifier("v8.pipeline.templates")
    }

    private func parse() {
        let input = IngestInputV8(channel: channel, text: text, defaultAccountId: defaultAccountId)
        outcome = IngestPipelineV8.ingest(input, existing: store.data.transactions, categories: store.data.categories,
                                          accounts: store.data.accounts, templates: templates)
        message = outcome?.summary ?? ""
    }

    private func addTemplateFromLatest() {
        guard let tx = store.sortedTransactions.first(where: { $0.type == .expense && !$0.note.isEmpty }) else {
            message = "还没有带备注的支出可以生成模板"
            return
        }
        let keyword = MerchantAliasV8.normalize(tx.note)
        let categoryId = tx.categoryId ?? store.data.categories.first(where: { $0.type == .expense })?.id ?? ""
        guard !categoryId.isEmpty else { message = "还没有支出分类"; return }
        if let item = MerchantTemplateStoreV8.add(keyword: keyword, categoryId: categoryId,
                                                  accountId: tx.accountId, merchantAlias: keyword) {
            templates = MerchantTemplateStoreV8.load()
            message = "已创建模板：\(item.keyword) → \(store.data.categoryName(item.categoryId))"
        }
    }
}