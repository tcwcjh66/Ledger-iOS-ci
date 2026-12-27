import SwiftUI
import UIKit

// MARK: - v3.8 生态工程页面：自然语言记账 2.0 / 提醒中心 / 报告 3.0 / 备份体检 2.0

/// 通用小标题卡片
private struct V38CardHeader: View {
    let emoji: String
    let title: String
    let subtitle: String
    var body: some View {
        HStack(spacing: 11) {
            Text(emoji).font(.system(size: 22))
                .frame(width: 42, height: 42)
                .background(XMColor.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Text(subtitle).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - 5. 自然语言记账 2.0

struct SmartEntryV38View: View {
    @Environment(LedgerStore.self) private var store
    @AppStorage("xm.language") private var langRaw: String = AppLanguage.zh.rawValue
    @State private var text = ""
    @State private var drafts: [SmartEntryDraft] = []
    @State private var lastMessage: String?

    private var lang: String { langRaw }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("一句话记账 2.0") {
                        Button("撤销") {
                            if let err = store.undoLastSmartEntry() { lastMessage = err }
                            lastMessage = lastMessage ?? "已撤销上一批智能记账"
                        }
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(store.canUndoSmartEntry ? XMColor.blue : XMColor.textTertiary)
                        .disabled(!store.canUndoSmartEntry)
                    }
                    heroCard
                    inputCard
                    if !drafts.isEmpty { previewCard }
                    examplesCard
                    Text("解析全部在本机离线完成：支持中文数字（「三十五块五」）、多句用分号/换行分隔、N 天前、显式分类与账户；入账后点右上角「撤销」可整批撤回。")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2).padding(.horizontal, 4)
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if let pending = UserDefaults.standard.string(forKey: "xm.pendingSmartEntry"), !pending.isEmpty {
                UserDefaults.standard.removeObject(forKey: "xm.pendingSmartEntry")
                text = pending
                drafts = store.smartEntryPreview(pending)
            }
        }
    }

    private var heroCard: some View {
        HStack(spacing: 12) {
            MascotOrb(emoji: "🪄", size: 52, gradientIndex: 4)
            VStack(alignment: .leading, spacing: 3) {
                Text("说人话，就能记账").font(XMFont.rounded(16, weight: .heavy)).foregroundStyle(.white)
                Text("一次说多笔也行：午饭 32 微信 餐饮；打车 18 支付宝 交通；三天前 发工资 3500 招行")
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.92)).lineSpacing(2)
            }
            Spacer(minLength: 0)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 1))
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            V38CardHeader(emoji: "💬", title: "输入一句话或一段话", subtitle: "支持收入 / 支出、账户、分类、日期与备注")
            TextField("例：昨天 午饭 32 微信", text: $text, axis: .vertical)
                .lineLimit(3...6)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(XMColor.textPrimary)
                .padding(12)
                .background(Color.white.opacity(0.62), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.8), lineWidth: 1))
            HStack(spacing: 8) {
                CandyButton(title: "解析预览", emoji: "✨", index: 0) {
                    drafts = store.smartEntryPreview(text)
                    lastMessage = drafts.isEmpty ? "没有识别到内容，换个说法试试" : nil
                }
                if !text.isEmpty {
                    CandyButton(title: "清空", emoji: "🧹", index: 5) { text = ""; drafts = [] }
                }
                Spacer()
            }
            if let lastMessage {
                Text(lastMessage).font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.orange)
            }
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var previewCard: some View {
        let valid = drafts.filter(\.isValid)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("识别结果").font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "可入账 \(valid.count) / \(drafts.count)", emoji: "🧾", index: 1)
            }
            VStack(spacing: 0) {
                ForEach(Array(drafts.enumerated()), id: \.offset) { pair in
                    let d = pair.element
                    HStack(spacing: 10) {
                        Text(d.draft.type == .income ? "💰" : (store.category(d.draft.categoryId)?.icon ?? "🏷️"))
                            .font(.system(size: 20))
                            .frame(width: 40, height: 40)
                            .background((d.isValid ? XMColor.mint : XMColor.orange).opacity(0.18), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(d.draft.note.isEmpty ? (store.category(d.draft.categoryId)?.name ?? d.raw) : d.draft.note)
                                .font(XMFont.rounded(14.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                            Text("\(d.draft.dateKey) · \(store.account(d.draft.accountId)?.name ?? d.draft.accountId) · \(d.explanation)")
                                .font(.system(size: 11.2, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
                        }
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 2) {
                            Text((d.draft.type == .income ? "+" : "−") + Money.symbol(d.draft.amount))
                                .font(XMFont.amount(14.5, weight: .bold))
                                .foregroundStyle(d.draft.type == .income ? XMColor.green : XMColor.textPrimary)
                            Text(d.isValid ? "待入账" : "信息不全")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundStyle(d.isValid ? XMColor.green : XMColor.orange)
                        }
                    }
                    .padding(.vertical, 8)
                    if pair.offset < drafts.count - 1 { Divider().overlay(XMColor.separator) }
                }
            }
            GlassPrimaryButton("确认入账 \(valid.count) 笔", systemImage: "checkmark.circle.fill", isEnabled: !valid.isEmpty) {
                let n = store.commitSmartEntries(drafts)
                if n > 0 {
                    lastMessage = "已入账 \(n) 笔，可点右上角撤销"
                    text = ""; drafts = []
                }
            }
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var examplesCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("试试这些说法").font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            ForEach(Array(SmartEntryEngine.examples.enumerated()), id: \.offset) { pair in
                Button {
                    text = pair.element
                    drafts = store.smartEntryPreview(text)
                } label: {
                    HStack(spacing: 8) {
                        Text("💡").font(.system(size: 13))
                        Text(pair.element).font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textPrimary)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "arrow.up.left.circle.fill").foregroundStyle(XMColor.blue.opacity(0.7))
                    }
                    .padding(10)
                    .background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }.buttonStyle(.plain)
            }
            Button {
                text = SmartEntryEngine.batchExample
                drafts = store.smartEntryPreview(text)
            } label: {
                Text("🎯 来一段多笔批量示例").font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.blue)
            }.buttonStyle(.plain).padding(.top, 2)
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }
}

// MARK: - 6. 周期账单与提醒中心

struct ReminderCenterV38View: View {
    @Environment(LedgerStore.self) private var store
    @AppStorage("xm.language") private var langRaw: String = AppLanguage.zh.rawValue
    @State private var tick = Date()

    private var lang: String { langRaw }
    private var items: [ReminderItem] { store.reminderItems(now: tick) }
    private var bills: [DetectedBill] { store.detectedBills(now: tick) }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("提醒中心") {
                        GlassIconButton(systemImage: "arrow.clockwise", size: 38, tint: XMColor.blue) { tick = Date() }
                    }
                    heroCard
                    reminderSection
                    radarSection
                    Text("提醒涵盖：借还款到期、周期记账、预算风险、存钱目标、涨价提醒与账单雷达；全部在本机计算，不联网。")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2).padding(.horizontal, 4)
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { tick = Date() }
    }

    private var heroCard: some View {
        let urgent = items.filter { $0.severity >= .warning }.count
        return HStack(spacing: 12) {
            MascotOrb(emoji: "🔔", size: 52, gradientIndex: 3)
            VStack(alignment: .leading, spacing: 3) {
                Text("未来 7 天有 \(items.count) 件事").font(XMFont.rounded(16, weight: .heavy)).foregroundStyle(.white)
                Text(urgent > 0 ? "其中 \(urgent) 件比较紧急，先处理它们吧" : "暂时没有紧急事项，账单雷达还发现了 \(bills.count) 个疑似周期账单")
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.92)).lineSpacing(2)
            }
            Spacer(minLength: 0)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 1))
    }

    private var reminderSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "待办提醒", trailingText: items.isEmpty ? "清空啦" : "\(items.count) 条")
            if items.isEmpty {
                EmptyStateView(icon: "🎉", title: "最近没有到期或预警", message: "保持记录，周期账单与预算风险会自动出现在这里。")
            } else {
                ForEach(items) { item in
                    HStack(spacing: 11) {
                        Text(item.kind.emoji).font(.system(size: 20))
                            .frame(width: 42, height: 42)
                            .background(severityColor(item.severity).opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                            Text(item.detail).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
                        }
                        Spacer(minLength: 4)
                        VStack(alignment: .trailing, spacing: 3) {
                            if let days = item.daysUntil {
                                Text(days <= 0 ? "就是今天" : "\(days) 天后")
                                    .font(.system(size: 11.5, weight: .heavy)).foregroundStyle(severityColor(item.severity))
                            }
                            if let amount = item.amount {
                                Text(Money.symbol(amount)).font(XMFont.amount(13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            }
                        }
                    }
                    .padding(12).glassCard(radius: 22)
                }
            }
        }
    }

    private var radarSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            SectionHeader(title: "账单雷达", trailingText: bills.isEmpty ? "没有新发现" : "\(bills.count) 个疑似周期")
            if bills.isEmpty {
                Text("记满 2–3 次同一商户/同金额的支出后，账单雷达会自动识别月付、周付、季付与年付账单。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
            } else {
                ForEach(bills) { bill in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Text("📡").font(.system(size: 19)).frame(width: 40, height: 40)
                                .background(XMColor.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(bill.name).font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                                Text("\(BillRadarEngine.cadenceTitle(bill, lang: lang)) · 约 \(Money.symbol(bill.averageAmount)) · 已出现 \(bill.occurrences) 次 · 下次 \(bill.nextDateKey)")
                                    .font(.system(size: 11.3, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
                            }
                            Spacer(minLength: 0)
                        }
                        HStack(spacing: 8) {
                            FunPill(text: "置信度 \(Int(bill.confidence * 100))%", emoji: "🎯", index: 2)
                            if bill.alreadyTracked {
                                FunPill(text: "已加入周期记账", emoji: "✅", index: 3)
                            } else {
                                CandyButton(title: "加入周期记账", emoji: "➕", index: 1) {
                                    if let err = store.adoptDetectedBill(bill) { store.showToast(err, style: .warning) }
                                    else { store.showToast("已加入周期记账，之后会自动提醒", style: .success) }
                                    tick = Date()
                                }
                            }
                            Spacer()
                        }
                    }
                    .padding(12).glassCard(radius: 22)
                }
            }
        }
    }

    private func severityColor(_ s: ReminderSeverity) -> Color {
        switch s {
        case .critical: return XMColor.red
        case .warning: return XMColor.orange
        case .info: return XMColor.blue
        }
    }
}

// MARK: - 9. 报告 3.0

struct ReportV38View: View {
    @Environment(LedgerStore.self) private var store
    @AppStorage("xm.language") private var langRaw: String = AppLanguage.zh.rawValue
    @State private var copied = false

    private var lang: String { langRaw }
    private var ym: String { DateKey.currentYM() }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("报告 3.0")
                    heroCard
                    comparisonCard
                    merchantsCard
                    highlightsCard
                    Text("报告 3.0 全部基于本机流水实时计算：环比 / 同比 / 商户榜 / 年度亮点，不读取任何外部数据。")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2).padding(.horizontal, 4)
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var heroCard: some View {
        let h = store.annualHighlights()
        return HStack(spacing: 12) {
            MascotOrb(emoji: "📊", size: 52, gradientIndex: 1)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(h.year) 年账单洞察").font(XMFont.rounded(16, weight: .heavy)).foregroundStyle(.white)
                Text("已记 \(h.transactionCount) 笔 · 无消费日 \(h.noSpendDays) 天 · 储蓄率 \(Int(h.savingsRate * 100))%")
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.92)).lineSpacing(2)
            }
            Spacer(minLength: 0)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 1))
    }

    private var comparisonCard: some View {
        let m = store.monthComparisonV3(ym: ym)
        let y = store.yearOverYearV3(ym: ym)
        return VStack(alignment: .leading, spacing: 10) {
            V38CardHeader(emoji: "⚖️", title: "环比与同比", subtitle: "\(ym) 对比上月与去年同月")
            HStack(spacing: 10) {
                metricBox(title: "本月支出", value: Money.symbol(m.currentExpense),
                          sub: deltaText(m.expenseDelta, m.expensePercent, upIsBad: true), color: XMColor.blue)
                metricBox(title: "上月支出", value: Money.symbol(m.previousExpense),
                          sub: "上月共 \(m.previousCount) 笔", color: XMColor.lilac)
            }
            HStack(spacing: 10) {
                metricBox(title: "本月收入", value: Money.symbol(m.currentIncome),
                          sub: deltaText(m.incomeDelta, m.incomePercent, upIsBad: false), color: XMColor.green)
                metricBox(title: "去年同月支出", value: Money.symbol(y.lastYearExpense),
                          sub: deltaText(y.delta, y.percent, upIsBad: true), color: XMColor.orange)
            }
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func metricBox(title: String, value: String, sub: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            Text(value).font(XMFont.amount(18, weight: .heavy)).foregroundStyle(XMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.7)
            Text(sub).font(.system(size: 11, weight: .bold)).foregroundStyle(color).lineLimit(2)
        }
        .padding(11).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.48), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func deltaText(_ delta: Double, _ percent: Double?, upIsBad: Bool) -> String {
        let arrow = delta >= 0 ? "▲" : "▼"
        let pct = percent.map { String(format: " %.1f%%", abs($0) * 100) } ?? ""
        let word = delta >= 0 ? "多" : "少"
        return "\(arrow) 比对比期\(word) \(Money.symbol(abs(delta)))\(pct)"
    }

    private var merchantsCard: some View {
        let list = store.merchantRanking(ym: ym)
        return VStack(alignment: .leading, spacing: 10) {
            V38CardHeader(emoji: "🏪", title: "本月商户榜", subtitle: "按备注里的商户名自动归并，看看钱都花给了谁")
            if list.isEmpty {
                Text("本月还没有带商户备注的支出。").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(Array(list.enumerated()), id: \.offset) { pair in
                    let m = pair.element
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text("\(pair.offset + 1). \(m.name)").font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                            Spacer()
                            Text(Money.symbol(m.total)).font(XMFont.amount(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(XMColor.blue.opacity(0.1))
                                Capsule().fill(XMColor.funGradients[pair.offset % XMColor.funGradients.count])
                                    .frame(width: max(8, geo.size.width * min(1, m.share)))
                            }
                        }.frame(height: 7)
                        Text("\(m.count) 笔 · 均 \(Money.symbol(m.average)) · 占 \(Int(m.share * 100))% · 主要在 \(m.topCategoryName)")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var highlightsCard: some View {
        let h = store.annualHighlights()
        return VStack(alignment: .leading, spacing: 10) {
            V38CardHeader(emoji: "🏆", title: "年度亮点", subtitle: "\(h.year) 年的消费画像与分享文案")
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                highlightTile("💸", "年度支出", Money.symbol(h.totalExpense))
                highlightTile("💰", "年度收入", Money.symbol(h.totalIncome))
                highlightTile("🏷️", "最大分类", h.topCategoryName.isEmpty ? "—" : "\(h.topCategoryName) \(Money.symbol(h.topCategoryAmount))")
                highlightTile("🏪", "最常去的店", h.topMerchantName.isEmpty ? "—" : "\(h.topMerchantName) · \(h.topMerchantCount) 次")
                highlightTile("📅", "花钱最多的月份", h.busiestMonth.isEmpty ? "—" : "\(h.busiestMonth) · \(Money.symbol(h.busiestMonthExpense))")
                highlightTile("🌤️", "无消费日", "\(h.noSpendDays) 天 · 月均 \(Money.symbol(h.monthlyAverage))")
            }
            HStack(spacing: 8) {
                CandyButton(title: copied ? "已复制分享文案" : "复制年度分享文案", emoji: "📋", index: 2) {
                    UIPasteboard.general.string = store.annualShareText()
                    copied = true
                    store.showToast("年度分享文案已复制", style: .success)
                }
                Spacer()
            }
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func highlightTile(_ emoji: String, _ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(emoji) \(title)").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            Text(value).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(2).minimumScaleFactor(0.8)
        }
        .padding(10).frame(maxWidth: .infinity, minHeight: 66, alignment: .topLeading)
        .background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
    }
}

// MARK: - 2/4/11. 备份体检 2.0 & 数据恢复演练

struct BackupCenterV38View: View {
    @Environment(LedgerStore.self) private var store
    @State private var audit: DataAudit?
    @State private var message: String?
    @State private var password = ""
    @State private var showImporter = false

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("备份体检 2.0")
                    heroCard
                    auditCard
                    actionsCard
                    drillCard
                    Text("完整归档含版本号、创建时间、设备名与 FNV-1a 校验和；可选 AES-256-GCM 口令加密成 .lgb。恢复前会先校验完整性再覆盖当前账本。")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary).lineSpacing(2).padding(.horizontal, 4)
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }.scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { audit = store.backupAudit() }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.data, .json, .plainText], allowsMultipleSelection: false) { result in
            handleImport(result)
        }
    }

    private var heroCard: some View {
        HStack(spacing: 12) {
            MascotOrb(emoji: "🛡️", size: 52, gradientIndex: 0)
            VStack(alignment: .leading, spacing: 3) {
                Text("给账本做一次全面体检").font(XMFont.rounded(16, weight: .heavy)).foregroundStyle(.white)
                Text("检查金额、日期、分类、账户、重复 ID 与关联数据，支持一键修复、归档恢复与恢复演练。")
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(.white.opacity(0.92)).lineSpacing(2)
            }
            Spacer(minLength: 0)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 1))
    }

    private var auditCard: some View {
        let a = audit ?? store.backupAudit()
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                V38CardHeader(emoji: a.isHealthy ? "💚" : "⚠️", title: a.isHealthy ? "体检通过 · 健康分 \(a.score)" : "发现 \(a.issues.count) 个问题 · 健康分 \(a.score)",
                              subtitle: "共 \(a.transactionCount) 笔流水 · 非法金额/日期 \(a.invalidTransactionCount) · 缺分类 \(a.missingCategoryCount) · 缺账户 \(a.missingAccountCount) · 重复 ID \(a.duplicateTransactionIDs)")
                Spacer(minLength: 0)
            }
            if !a.issues.isEmpty {
                ForEach(Array(a.issues.prefix(6).enumerated()), id: \.offset) { pair in
                    Text("• \(pair.element)").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.red).lineLimit(2)
                }
            }
            CandyButton(title: "重新体检", emoji: "🩺", index: 0) { audit = store.backupAudit(); message = "体检完成" }
            if let message {
                Text(message).font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.blue)
            }
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var actionsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            V38CardHeader(emoji: "🧰", title: "修复与恢复", subtitle: "修复只处理能确定的问题，移除的损坏流水会在结果里说明")
            HStack(spacing: 8) {
                CandyButton(title: "一键修复问题", emoji: "🔧", index: 1) {
                    message = store.repairCurrentData()
                    audit = store.backupAudit()
                }
                CandyButton(title: "恢复最近健康备份", emoji: "↩️", index: 2) {
                    message = store.restoreLatestValidAutoBackup()
                    audit = store.backupAudit()
                }
            }
            Divider().overlay(XMColor.separator)
            Text("从文件恢复（JSON / 归档 / 加密 .lgb）").font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            SecureField("加密备份口令（明文归档可不填）", text: $password)
                .font(.system(size: 14, weight: .medium))
                .padding(11)
                .background(Color.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            CandyButton(title: "选择备份文件并校验恢复", emoji: "📂", index: 0) { showImporter = true }
            Divider().overlay(XMColor.separator)
            HStack(spacing: 8) {
                CandyButton(title: "复制 CSV 2.0（多币种/周期）", emoji: "📋", index: 4) {
                    UIPasteboard.general.string = store.exportCSV2()
                    store.showToast("CSV 2.0 已复制，可直接粘贴到表格 App", style: .success)
                }
                Spacer()
            }
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var drillCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            V38CardHeader(emoji: "🧪", title: "数据迁移与恢复演练", subtitle: "构造旧版 schema 1 备份并验证可升级到 schema 3，不修改当前账本")
            CandyButton(title: "运行迁移演练", emoji: "▶️", index: 3) {
                let ok = store.runMigrationDrill()
                message = ok ? "迁移演练通过：schema 1 → schema \(SyncBundle.currentSchemaVersion)" : "迁移演练失败，请导出备份后反馈"
                store.showToast(message ?? "", style: ok ? .success : .warning)
            }
            Divider().overlay(XMColor.separator)
            Text("同步覆盖：\(store.syncCoverageSummary())")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let secured = url.startAccessingSecurityScopedResource()
            defer { if secured { url.stopAccessingSecurityScopedResource() } }
            guard let raw = try? Data(contentsOf: url) else {
                message = "无法读取所选文件"; return
            }
            let pwd = password.isEmpty ? nil : password
            let info = store.inspectBackup(raw, password: pwd)
            if let err = store.restoreFullBackup(raw, password: pwd) {
                message = "恢复失败：\(err)（识别为 \(info.kind.title)，问题 \(info.issueCount) 项）"
                store.showToast(message ?? "", style: .warning)
            } else {
                message = "恢复成功：\(info.kind.title) · Schema \(info.schemaVersion) · \(info.transactionCount) 笔流水 · 校验\(info.checksumOK == true ? "通过" : "完成")"
            }
            audit = store.backupAudit()
        case .failure(let error):
            message = "选择文件失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 7. 预算 4.0 卡片（嵌入预算 3.0 页）

struct BudgetV38Card: View {
    @Environment(LedgerStore.self) private var store
    @State private var tick = Date()

    var body: some View {
        let r = store.budgetReportV4(now: tick)
        let f = r.forecast
        return VStack(alignment: .leading, spacing: 12) {
            V38CardHeader(emoji: "🔮", title: "预算 4.0 · 支出预测", subtitle: "按当前节奏预测月底花费，并给出每天还能放心花多少")
            HStack(spacing: 10) {
                stat("已花", Money.symbol(f.spent), XMColor.textPrimary)
                stat("月底预测", Money.symbol(f.projectedSpend), f.risk == .over ? XMColor.red : XMColor.blue)
                stat("每天可花", Money.symbol(f.safeDaily), XMColor.green)
            }
            HStack(spacing: 8) {
                FunPill(text: "\(f.risk.emoji) \(f.risk.title("zh"))", emoji: "⚠️", index: f.risk.sortOrder)
                FunPill(text: "\(f.daysLeft) 天剩余", emoji: "⏳", index: 2)
                if f.upcomingFixed > 0 { FunPill(text: "固定支出 \(Money.symbol(f.upcomingFixed))", emoji: "📌", index: 4) }
                Spacer()
            }
            if f.hasBudget {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(XMColor.blue.opacity(0.1))
                        Capsule().fill(f.risk == .over ? AnyShapeStyle(XMColor.red) : AnyShapeStyle(XMColor.heroGradient))
                            .frame(width: max(8, geo.size.width * min(1, f.spentRatio)))
                    }
                }.frame(height: 10)
            }
            if !r.categories.isEmpty {
                ForEach(r.categories.prefix(4)) { c in
                    HStack(spacing: 8) {
                        Text(c.icon).font(.system(size: 16))
                        Text(c.name).font(XMFont.rounded(13, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                        Spacer()
                        Text("\(c.risk.emoji)  · \(Money.symbol(c.projected)) / \(Money.symbol(c.budget))")
                            .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(c.risk == .over ? XMColor.red : XMColor.textSecondary)
                    }
                }
            }
            if !r.savings.isEmpty {
                Divider().overlay(XMColor.separator)
                Text("存钱目标节奏").font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                ForEach(r.savings.prefix(3)) { s in
                    HStack(spacing: 8) {
                        Text(s.icon).font(.system(size: 16))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(s.name).font(XMFont.rounded(13, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                            Text(s.requiredPerDay.map { "还差 \(Money.symbol(s.remaining)) · 每天存 \(Money.symbol($0)) 可达成" } ?? "还差 \(Money.symbol(s.remaining))")
                                .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                        }
                        Spacer()
                        Text(s.onTrack ? "✅ 在轨" : "⏰ 需加速").font(.system(size: 11, weight: .bold)).foregroundStyle(s.onTrack ? XMColor.green : XMColor.orange)
                    }
                }
            }
            if !r.tips.isEmpty {
                ForEach(Array(r.tips.enumerated()), id: \.offset) { pair in
                    Text("💡 \(pair.element)").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
                }
            }
            if r.debtMonthlyCommitment > 0 || r.debtRemaining > 0 {
                Text("债务：每月需还 \(Money.symbol(r.debtMonthlyCommitment)) · 剩余 \(Money.symbol(r.debtRemaining))")
                    .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.orange)
            }
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
        .onAppear { tick = Date() }
    }

    private func stat(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            Text(value).font(XMFont.amount(16, weight: .heavy)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.65)
        }
        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - 8. 自动规则 3.0 沙盒卡片（嵌入规则中心）

struct RuleSandboxV38Card: View {
    @Environment(LedgerStore.self) private var store
    @State private var tick = Date()

    var body: some View {
        let report = store.ruleSandbox()
        return VStack(alignment: .leading, spacing: 10) {
            V38CardHeader(emoji: "🧪", title: "规则 3.0 · 沙盒试运行", subtitle: "只读预演，不会改动任何流水；确认后再批量应用到历史")
            HStack(spacing: 8) {
                FunPill(text: "扫描 \(report.scanned) 笔", emoji: "🔍", index: 0)
                FunPill(text: "会改动 \(report.affected) 笔", emoji: "✏️", index: 1)
                FunPill(text: "不变 \(report.unchanged) 笔", emoji: "🧊", index: 2)
                Spacer()
            }
            if report.items.isEmpty {
                Text("暂无命中规则的流水。").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(report.items.prefix(6)) { item in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(item.note.isEmpty ? "（无备注）" : item.note).font(XMFont.rounded(13.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                            Spacer()
                            Text(Money.symbol(item.amount)).font(XMFont.amount(13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        }
                        Text("\(item.dateKey) · \(item.explanation)").font(.system(size: 11.2, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
                    }
                    .padding(9).background(Color.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                }
                if report.items.count > 6 {
                    Text("还有 \(report.items.count - 6) 笔命中，应用时会全部处理。").font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                }
            }
            HStack(spacing: 8) {
                CandyButton(title: "批量应用到历史", emoji: "⚡️", index: 1, enabled: report.affected > 0) {
                    _ = store.applyRuleSandboxToHistory()
                    tick = Date()
                }
                if store.canUndoRuleApply {
                    CandyButton(title: "撤销上次应用", emoji: "↩️", index: 2) {
                        _ = store.undoRuleApply()
                        tick = Date()
                    }
                }
                CandyButton(title: "刷新试运行", emoji: "🔄", index: 0) { tick = Date() }
                Spacer()
            }
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
        .onAppear { tick = Date() }
    }
}

// MARK: - 12. 多场景账本卡片（嵌入账本架）

struct SceneBookV38Card: View {
    @Environment(LedgerStore.self) private var store
    @State private var pendingScene: BookScene?
    @State private var errorText: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            V38CardHeader(emoji: "🎬", title: "场景账本模板", subtitle: "旅行 / 装修 / 项目 / 报销，一键生成带专属分类、预算与提示的新账本")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(BookScene.allCases) { scene in
                    Button {
                        let name = newBookName(scene)
                        if let err = store.addBook(name: name, icon: scene.emoji, colorHex: scene.colorHex, scene: scene) {
                            errorText = err
                        } else {
                            errorText = nil
                            store.showToast("已创建「\(name)」场景账本，月预算 \(Money.symbol(scene.defaultMonthlyBudget))", style: .success)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                Text(scene.emoji).font(.system(size: 22))
                                Spacer()
                                Text("＋").font(.system(size: 15, weight: .heavy)).foregroundStyle(XMColor.blue)
                            }
                            Text(scene.title).font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                            Text(scene.hint).font(.system(size: 10.8, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2).multilineTextAlignment(.leading)
                            Text("建议月预算 \(Money.symbol(scene.defaultMonthlyBudget))").font(.system(size: 10.5, weight: .bold)).foregroundStyle(XMColor.blue)
                        }
                        .padding(11).frame(maxWidth: .infinity, minHeight: 114, alignment: .topLeading)
                        .background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.7), lineWidth: 0.8))
                    }.buttonStyle(.plain)
                }
            }
            if let errorText {
                Text(errorText).font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.red)
            }
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func newBookName(_ scene: BookScene) -> String {
        let base = scene.defaultName
        let existing = Set(store.liveBooks.map(\.name))
        if !existing.contains(base) { return base }
        var i = 2
        while existing.contains("\(base) \(i)") { i += 1 }
        return "\(base) \(i)"
    }
}